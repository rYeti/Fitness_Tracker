using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>How a client's logged meals become "what they ate": the meal read, the day
/// bucketing, and the fold that counts a meal pushed twice once. The Nutrition pane and a
/// weekly check-in both sum over this, never over the raw rows; see
/// docs/trainer-nutrition-duplicate-meals.md.</summary>
internal static class ClientIntakeFolds
{
    /// <summary>A client's meals on the days <paramref name="firstDay"/> to
    /// <paramref name="lastDay"/>, bucketed by day, and the food items they reference.</summary>
    /// <remarks>
    /// One meal read and one food read for the whole window. <c>MealFoodEntryResponseDto</c>
    /// only carries a FoodItemId, not the nutrition values themselves, so the entries have to
    /// be resolved against the catalogue — fetched by id: this used to pull the client's
    /// entire food library to resolve seven days of meals.
    /// </remarks>
    internal static async Task<(Dictionary<DateTime, List<MealResponseDto>> MealsByDay, Dictionary<Guid, FoodItemResponseDto> FoodsById)>
        LoadIntakeAsync(
            IMealService mealService, IFoodItemService foodItemService,
            Guid clientId, DateTime firstDay, DateTime lastDay)
    {
        var mealsByDay = (await mealService.GetMealsInRangeAsync(clientId, firstDay, lastDay))
            .GroupBy(meal => ClientDayWindow.DayOf(meal.Date))
            .ToDictionary(group => group.Key, group => group.ToList());

        var referencedFoodIds = mealsByDay.Values
            .SelectMany(meals => meals)
            .SelectMany(meal => meal.FoodEntries)
            .Select(entry => entry.FoodItemId)
            .Distinct()
            .ToList();
        var foodItemsById = (await foodItemService.GetFoodItemsByIdsAsync(clientId, referencedFoodIds))
            .ToDictionary(f => f.Id);

        return (mealsByDay, foodItemsById);
    }

    /// <summary>The foods a client ate across <paramref name="meals"/> (one day's), with
    /// meals pushed twice counted once.</summary>
    /// <remarks>Every day total the console shows — the nutrition trend and a check-in's
    /// averages — is a sum over this, never over the raw rows: a second traversal is how
    /// docs/trainer-nutrition-duplicate-meals.md happened.</remarks>
    internal static IEnumerable<FoodItemResponseDto> FoodsEaten(
        List<MealResponseDto> meals, Dictionary<Guid, FoodItemResponseDto> foodItemsById) =>
        meals
            .GroupBy(m => MealCategory.Key(m.Category))
            .SelectMany(sameCategory => FoodsInCategory(sameCategory, foodItemsById));

    /// <summary>The foods in one day's meals of one category, with meals pushed twice counted
    /// once.</summary>
    /// <remarks>The one fold under <see cref="FoodsEaten"/> and the Nutrition pane's
    /// per-meal list, so a meal's foods and the day's total can't be counted two ways.</remarks>
    internal static IEnumerable<FoodItemResponseDto> FoodsInCategory(
        IEnumerable<MealResponseDto> sameCategory, Dictionary<Guid, FoodItemResponseDto> foodItemsById) =>
        CollapseRepushedMeals([.. sameCategory.OrderBy(m => m.Date)])
            .SelectMany(m => m.FoodEntries)
            .Select(entry => foodItemsById.GetValueOrDefault(entry.FoodItemId))
            .Where(food => food is not null)
            .Select(food => food!);

    /// <summary>Drops the meal rows in one day-and-category group that are re-pushes of a
    /// row already in it, so folding the group does not report the client eating
    /// everything twice.</summary>
    /// <remarks>Grouping the day's rows by category stopped the console listing two
    /// breakfasts, but it concatenated their food entries, so a client whose lunch had been
    /// pushed twice went from two lunches of five foods to one lunch of ten — and the
    /// calorie and macro totals, which are summed from the entries, doubled with it. The
    /// row count was the visible half of that defect; this is the other half.
    ///
    /// <para>The rule is exact, not a heuristic: a row is dropped only when its food items
    /// are, as a multiset, identical to those of a row already kept. Two rows listing the
    /// same foods in the same quantities for one category on one day are one meal that was
    /// sent twice — by a reconcile pass that cleared a <c>serverId</c> whose server row was
    /// never gone, by a response lost after the write committed, or by a second device
    /// pushing its own unlinked copy. Rows that differ in any item are kept and
    /// concatenated as before, because there they hold different food and the client really
    /// did eat all of it.</para>
    ///
    /// <para>What this deliberately does not do is de-duplicate <em>within</em> a row.
    /// <c>LoggedMealDto.Foods</c> documents that repeats are real — a client eating two
    /// portions of the same food logs it twice — so a repeated entry inside one meal is
    /// indistinguishable from an accident, and collapsing it would silently under-report
    /// what somebody ate. The place to stop that one is the push (see the sync client's
    /// <c>_syncNewMeal</c>, which now links its entries to the ones the server already
    /// holds before creating any).</para></remarks>
    private static List<MealResponseDto> CollapseRepushedMeals(List<MealResponseDto> sameCategory)
    {
        if (sameCategory.Count < 2) return sameCategory;

        var kept = new List<MealResponseDto>();
        var keptContents = new HashSet<string>();
        foreach (var meal in sameCategory)
        {
            // Ordered so that two rows holding the same foods match whatever order their
            // entries were written in, and counted so that "two portions" stays distinct
            // from "one portion".
            var contents = string.Join(
                ",", meal.FoodEntries.Select(e => e.FoodItemId).OrderBy(id => id));
            // An empty row carries nothing to duplicate; it is folded away regardless.
            if (keptContents.Add(contents) && contents.Length > 0) kept.Add(meal);
        }

        // Every row was empty, or every row was a repeat of the first — either way the
        // group still has to yield something for the category to render.
        return kept.Count > 0 ? kept : [sameCategory[0]];
    }
}
