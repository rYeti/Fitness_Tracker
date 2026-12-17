using FitTracker.Api.DTOs;
using FitTracker.Api.Nutrition;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ITrainerClientNutritionService"/> and docs/trainer-nutrition-targets.md.</summary>
public class TrainerClientNutritionService(
    ITrainerClientService trainerClientService,
    IScheduledWorkoutService scheduledWorkoutService,
    IMealService mealService,
    IFoodItemService foodItemService,
    IUserSettingsService userSettingsService,
    ITrainerNutrientPinRepository nutrientPins,
    IMealTemplateService mealTemplateService) : ITrainerClientNutritionService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;
    private readonly IMealService _mealService = mealService;
    private readonly IFoodItemService _foodItemService = foodItemService;
    private readonly IUserSettingsService _userSettingsService = userSettingsService;
    private readonly ITrainerNutrientPinRepository _nutrientPins = nutrientPins;
    private readonly IMealTemplateService _mealTemplateService = mealTemplateService;

    /// <inheritdoc/>
    public async Task<ClientNutritionSummaryDto?> GetClientNutritionSummaryAsync(Guid trainerId, Guid clientId, DateTime date)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // Entitlement is checked for BOTH parties and enforced here, not by the
        // console hiding the card: CLAUDE.md's rule that the console gate is a
        // UX guard, never the security boundary, applies to premium data the
        // same as to relationship data. A client of a paying trainer already
        // derives Pro from that trainer's own licence (see DerivesProAsync), so
        // in practice this only locks once the trainer's licence has lapsed —
        // device-side IAP premium is invisible here either way, since it never
        // reaches the server. See docs/trainer-console-micronutrients.md.
        var micronutrientsLocked =
            !await _trainerClientService.DerivesProAsync(trainerId) ||
            !await _trainerClientService.DerivesProAsync(clientId);

        var pinnedNutrients = await _nutrientPins.GetPinsAsync(trainerId, clientId);
        if (pinnedNutrients.Count == 0) pinnedNutrients = [.. NutrientKeys.Defaults];

        var settings = await _userSettingsService.GetSettingsAsync(clientId);

        // One round trip for the whole trend window, bucketed by day here — the
        // seven days used to be seven sequential queries.
        var requestedDay = ClientDayWindow.DayFor(date);
        var trendDays = Enumerable.Range(0, 7).Select(i => requestedDay.AddDays(-i)).ToList();

        // Each day is measured against its own target: the trainer's for a training or a
        // rest day, or the client's own goals for one (which fall back to the same default
        // the model and the Flutter client use — `?? 0` once made the console report
        // "Target 0 kcal" for someone whose own app showed 2000). Which kind of day it was
        // is only looked up when the answer changes the target, and then once for the
        // whole window.
        var hasRestDayTargets = NutritionTargets.InForce(settings)?.RestDay != null;
        var trainingDays = hasRestDayTargets
            ? await _scheduledWorkoutService.GetTrainingDaysAsync(clientId, trendDays.Last(), requestedDay)
            : null;
        DayTargetsDto TargetsOn(DateTime day) =>
            NutritionTargets.EffectiveFor(settings, trainingDays?.Contains(day) ?? true);
        var dayTargets = TargetsOn(requestedDay);
        var (mealsByDay, foodItemsById) = await ClientIntakeFolds.LoadIntakeAsync(_mealService, _foodItemService, clientId, trendDays.Last(), requestedDay);

        // Folded by category on the way in, exactly as the day's own total is below. The
        // trend bar for the requested day sits next to the calorie ring, and a day whose
        // meals were pushed twice used to have the ring corrected and the bar not — two
        // numbers for the same day, on the same screen, disagreeing by a factor of two.
        int TotalCalories(List<MealResponseDto> meals) =>
            ClientIntakeFolds.FoodsEaten(meals, foodItemsById).Sum(food => food.Calories);

        var noMeals = new List<MealResponseDto>();
        var todaysMeals = mealsByDay.GetValueOrDefault(requestedDay, noMeals);

        // Resolve each meal against the catalogue here rather than shipping bare
        // food-item ids: the trainer has no route to the client's food catalogue,
        // so an unresolved id would be unrenderable on their side.
        //
        // Grouped by category, because a day can hold more than one row for the same
        // one and a client only ever ate one breakfast. The app writes at most one
        // row per day and category and reads the first of each, so a duplicate is
        // invisible there; this screen listed the rows raw and showed the trainer two
        // of every meal. Creating is idempotent now (see MealService.CreateMealAsync),
        // but rows written before that stay in the database, so the read folds them.
        // Micronutrients travel alongside each LoggedMealDto here as a parallel
        // `ExtendedNutrients?` — the *pre-DTO* value, kept null-preserving —
        // rather than being re-derived later. The day total below sums THESE
        // per-meal values, never a second pass over `todaysMeals`: that second
        // pass is exactly what re-introduced double-counting for calories once
        // (docs/trainer-nutrition-duplicate-meals.md), and a fresh traversal
        // here would risk the same drift for micronutrients — `foods` above is
        // already the CollapseRepushedMeals-cleaned list, so summing anything
        // else would silently disagree with it.
        (LoggedMealDto Dto, ExtendedNutrients? Nutrients) BuildLoggedMeal(
            IGrouping<string, MealResponseDto> sameCategory)
        {
            var meal = sameCategory.First();
            var foods = ClientIntakeFolds.FoodsInCategory(sameCategory, foodItemsById).ToList();

            // Never parsed when locked: the values must be absent from the
            // payload, not merely unrendered client-side.
            var foodNutrients = micronutrientsLocked
                ? new List<ExtendedNutrients?>()
                : foods.Select(f => ExtendedNutrients.TryParse(f.ExtendedNutrientsJson)).ToList();
            var mealNutrients = foodNutrients.Count == 0
                ? null
                : ExtendedNutrients.Sum(foodNutrients.Where(n => n is not null).Select(n => n!)) is { HasAnyData: true } sum
                    ? sum
                    : null;

            var dto = new LoggedMealDto
            {
                MealId = meal.Id,
                Category = meal.Category,
                FoodNames = foods.Select(f => f.Name).ToList(),
                Foods = foods.Select((f, i) => new LoggedFoodDto
                {
                    FoodItemId = f.Id,
                    Name = f.Name,
                    Grams = f.Gramm,
                    Calories = f.Calories,
                    Macros = new MacroTotalsDto
                    {
                        Protein = f.Protein,
                        Carbs = f.Carbs,
                        Fat = f.Fat,
                    },
                    Micronutrients = foodNutrients.Count == 0 || foodNutrients[i] is null
                        ? null
                        : MicronutrientTotalsDto.From(foodNutrients[i]!),
                }).ToList(),
                Calories = foods.Sum(f => f.Calories),
                Macros = new MacroTotalsDto
                {
                    Protein = foods.Sum(f => f.Protein),
                    Carbs = foods.Sum(f => f.Carbs),
                    Fat = foods.Sum(f => f.Fat),
                },
                Micronutrients = mealNutrients is null ? null : MicronutrientTotalsDto.From(mealNutrients),
            };
            return (dto, mealNutrients);
        }

        var loggedMealResults = todaysMeals
            .GroupBy(meal => MealCategory.Key(meal.Category))
            .Select(BuildLoggedMeal)
            .ToList();
        var loggedMeals = loggedMealResults.Select(r => r.Dto).ToList();

        // The day total, folded from the per-meal values above — see the
        // remark on BuildLoggedMeal for why this must not re-scan the meals.
        var dayNutrientsRaw = loggedMealResults
            .Select(r => r.Nutrients)
            .Where(n => n is not null)
            .Select(n => n!)
            .ToList();
        var dayNutrients = dayNutrientsRaw.Count == 0 ? null : ExtendedNutrients.Sum(dayNutrientsRaw);

        // Days with nothing logged still get an entry, so the chart keeps seven bars.
        var sevenDayTrend = trendDays.Select(day => new DailyCalorieTotalDto
        {
            Date = day,
            TotalCalories = TotalCalories(mealsByDay.GetValueOrDefault(day, noMeals)),
            Goal = TargetsOn(day).Calories,
        }).ToList();

        // Oldest-first reads naturally as a left-to-right bar chart; trendDays
        // walks backwards from `date`.
        sevenDayTrend.Reverse();

        return new ClientNutritionSummaryDto
        {
            Date = date,
            Meals = todaysMeals,
            LoggedMeals = loggedMeals,
            TotalCalories = loggedMeals.Sum(m => m.Calories),
            Macros = new MacroTotalsDto
            {
                Protein = loggedMeals.Sum(m => m.Macros.Protein),
                Carbs = loggedMeals.Sum(m => m.Macros.Carbs),
                Fat = loggedMeals.Sum(m => m.Macros.Fat),
            },
            CalorieGoal = dayTargets.Calories,
            DayTargets = dayTargets,
            Targets = settings?.TrainerTargets,
            Goals = settings?.Goals,
            IsTrainingDay = trainingDays?.Contains(requestedDay),
            SevenDayTrend = sevenDayTrend,
            Micronutrients = dayNutrients is null ? null : MicronutrientTotalsDto.From(dayNutrients),
            MicronutrientsLocked = micronutrientsLocked,
            PinnedNutrients = pinnedNutrients,
        };
    }

    /// <inheritdoc/>
    public async Task<SetNutrientPinsResult> SetClientNutrientPinsAsync(
        Guid trainerId, Guid clientId, List<string> nutrientKeys)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer)
        {
            return new SetNutrientPinsResult { Status = SetNutrientPinsStatus.NotAuthorized };
        }

        if (nutrientKeys.Any(key => !NutrientKeys.IsValid(key)))
        {
            return new SetNutrientPinsResult { Status = SetNutrientPinsStatus.InvalidNutrientKey };
        }

        // Replaces the whole set rather than adding/removing individual rows —
        // see the remarks on TrainerNutrientPin for why a partial write here
        // isn't safe.
        await _nutrientPins.ReplacePinsAsync(trainerId, clientId, nutrientKeys);

        return new SetNutrientPinsResult
        {
            Status = SetNutrientPinsStatus.Ok,
            PinnedNutrients = nutrientKeys,
        };
    }

    /// <inheritdoc/>
    public async Task<NutritionTargetsDto?> SetClientNutritionTargetsAsync(Guid trainerId, Guid clientId, NutritionTargetsDto targets)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _userSettingsService.SetTrainerTargetsAsync(clientId, trainerId, targets);
    }

    /// <inheritdoc/>
    public async Task<bool> ClearClientNutritionTargetsAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return false;
        await _userSettingsService.SetTrainerTargetsAsync(clientId, trainerId, null);
        return true;
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> SendMealTemplateAsync(Guid trainerId, Guid clientId, SendMealTemplateRequestDto request)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _mealTemplateService.SendCopyAsync(request.TemplateId, trainerId, clientId, request.Id);
    }
}
