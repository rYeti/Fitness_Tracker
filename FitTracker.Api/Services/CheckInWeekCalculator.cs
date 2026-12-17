using FitTracker.Api.CheckIns;
using FitTracker.Api.DTOs;
using FitTracker.Api.Nutrition;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ICheckInWeekCalculator"/> and docs/trainer-weekly-check-in.md.</summary>
public class CheckInWeekCalculator(
    IWeightTrackingService weightTrackingService,
    IWorkoutPlanService workoutPlanService,
    IScheduledWorkoutService scheduledWorkoutService,
    IMealService mealService,
    IFoodItemService foodItemService,
    IUserSettingsService userSettingsService) : ICheckInWeekCalculator
{
    private readonly IWeightTrackingService _weightTrackingService = weightTrackingService;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;
    private readonly IMealService _mealService = mealService;
    private readonly IFoodItemService _foodItemService = foodItemService;
    private readonly IUserSettingsService _userSettingsService = userSettingsService;

    /// <inheritdoc/>
    public async Task<CheckInWeekStatsDto> ComputeAsync(Guid clientId, DateOnly weekEnding, string macro)
    {
        var lastDay = CheckInWeeks.MidnightOf(weekEnding);
        var firstDay = CheckInWeeks.MidnightOf(CheckInWeeks.FirstDay(weekEnding));
        var days = Enumerable.Range(0, 7).Select(i => firstDay.AddDays(i)).ToList();

        // Sessions: the attendance chart's count, for this one week.
        var plans = await _workoutPlanService.GetUserPlansAsync(clientId);
        var scheduled = ClientTrainingFolds.FilterToCurrentProgramme(
            await _scheduledWorkoutService.GetUserScheduledWorkoutsInRangeAsync(
                clientId, ClientDayWindow.StartOf(firstDay), ClientDayWindow.StartOf(lastDay.AddDays(1))),
            plans);
        var (planned, completed) = ClientTrainingFolds.SessionsBetween(scheduled, firstDay, lastDay.AddDays(1));

        // Nutrition: the same per-day fold and the same per-day targets as the Nutrition pane.
        var settings = await _userSettingsService.GetSettingsAsync(clientId);
        var trainingDays = NutritionTargets.InForce(settings)?.RestDay != null
            ? await _scheduledWorkoutService.GetTrainingDaysAsync(clientId, firstDay, lastDay)
            : null;
        DayTargetsDto TargetsOn(DateTime day) =>
            NutritionTargets.EffectiveFor(settings, trainingDays?.Contains(day) ?? true);
        int? MacroTarget(DayTargetsDto targets) => macro switch
        {
            CheckInMacros.Carbs => targets.CarbsG,
            CheckInMacros.Fat => targets.FatG,
            _ => targets.ProteinG,
        };
        double MacroOf(FoodItemResponseDto food) => macro switch
        {
            CheckInMacros.Carbs => food.Carbs,
            CheckInMacros.Fat => food.Fat,
            _ => food.Protein,
        };

        var (mealsByDay, foodItemsById) = await ClientIntakeFolds.LoadIntakeAsync(_mealService, _foodItemService, clientId, firstDay, lastDay);
        // A day is logged when something was eaten on it, not when it has a meal row: the app
        // keeps a meal's row after its last food is removed, and that day is missing data,
        // not a day of eating nothing.
        var logged = days
            .Where(mealsByDay.ContainsKey)
            .Select(day => (Day: day, Foods: ClientIntakeFolds.FoodsEaten(mealsByDay[day], foodItemsById).ToList()))
            .Where(d => d.Foods.Count > 0)
            .ToList();

        var macroTargets = days.Select(day => MacroTarget(TargetsOn(day))).ToList();
        var hasMacroTarget = macroTargets.Any(t => t is not null);
        int? macroDaysHit = hasMacroTarget
            ? logged.Count(d => MacroTarget(TargetsOn(d.Day)) is int target
                && CheckInWeeks.Hits(macro, d.Foods.Sum(MacroOf), target))
            : null;

        // Weight: a weigh-in's Date is the device's wall-clock time sent without an offset and
        // stored as UTC as it stands (body_sync.dart), so its own calendar fields are the
        // client's day. Not ClientDayWindow, which is for local midnights converted to UTC and
        // would move an evening weigh-in to the next day.
        var previousFirst = firstDay.AddDays(-7);
        var weights = (await _weightTrackingService.GetWeightLogsSince(clientId, previousFirst) ?? [])
            .Where(w => w.Date < lastDay.AddDays(1))
            .ToList();
        var thisWeek = weights.Where(w => w.Date >= firstDay).OrderBy(w => w.Date).ToList();
        var lastWeek = weights.Where(w => w.Date < firstDay).ToList();
        double? weekAverage = thisWeek.Count > 0 ? Math.Round(thisWeek.Average(w => w.Weight), 2) : null;
        double? previousAverage = lastWeek.Count > 0 ? Math.Round(lastWeek.Average(w => w.Weight), 2) : null;

        return new CheckInWeekStatsDto
        {
            FirstDay = CheckInWeeks.FirstDay(weekEnding),
            LastDay = weekEnding,
            SessionsPlanned = planned,
            SessionsCompleted = completed,
            DaysLogged = logged.Count,
            AverageCalories = logged.Count > 0
                ? (int)Math.Round(logged.Average(d => d.Foods.Sum(f => f.Calories)))
                : null,
            AverageCalorieTarget = (int)Math.Round(days.Average(day => TargetsOn(day).Calories)),
            Macro = macro,
            MacroDaysHit = macroDaysHit,
            AverageMacroTarget = hasMacroTarget
                ? (int)Math.Round(macroTargets.Where(t => t is not null).Average(t => t!.Value))
                : null,
            WeighIns = thisWeek.Count,
            LatestWeightKg = thisWeek.Count > 0 ? thisWeek[^1].Weight : null,
            WeekAverageWeightKg = weekAverage,
            PreviousWeekAverageWeightKg = previousAverage,
            WeightChangeKg = weekAverage is double a && previousAverage is double b ? Math.Round(a - b, 2) : null,
        };
    }
}
