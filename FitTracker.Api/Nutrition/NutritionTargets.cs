using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Nutrition;

/// <summary>
/// The one place that reads, writes and resolves nutrition targets: a trainer's, and the
/// user's own goals they replace while set.
/// </summary>
/// <remarks>
/// The targets are stored as nine flat columns on <see cref="UserSettings"/>; everything
/// else in the API sees them as a <see cref="NutritionTargetsDto"/>. Which target applies on
/// a given day is <see cref="EffectiveFor"/>'s to say, and nobody else's: the console's ring,
/// its seven-day bars and the client's own app (lib/core/nutrition/nutrition_targets.dart)
/// must all agree, and two copies of a rule are how they stop agreeing. See
/// docs/trainer-nutrition-targets.md.
/// </remarks>
public static class NutritionTargets
{
    /// <summary>The trainer's targets stored on a settings row, or null when none are set.</summary>
    public static NutritionTargetsDto? Read(UserSettings settings)
    {
        if (settings.TrainerCalorieTarget is not { } calories) return null;
        return new NutritionTargetsDto
        {
            TrainingDay = new DayTargetsDto
            {
                Calories = calories,
                ProteinG = settings.TrainerProteinTargetG,
                CarbsG = settings.TrainerCarbsTargetG,
                FatG = settings.TrainerFatTargetG,
            },
            RestDay = settings.TrainerRestCalorieTarget is { } restCalories
                ? new DayTargetsDto
                {
                    Calories = restCalories,
                    ProteinG = settings.TrainerRestProteinTargetG,
                    CarbsG = settings.TrainerRestCarbsTargetG,
                    FatG = settings.TrainerRestFatTargetG,
                }
                : null,
        };
    }

    /// <summary>Stores <paramref name="targets"/> on the row, replacing whatever was there —
    /// a rest day included: a body without one makes every day the same again.</summary>
    public static void Write(UserSettings settings, Guid trainerId, NutritionTargetsDto targets)
    {
        settings.TrainerTargetsSetById = trainerId;
        settings.TrainerCalorieTarget = targets.TrainingDay.Calories;
        settings.TrainerProteinTargetG = targets.TrainingDay.ProteinG;
        settings.TrainerCarbsTargetG = targets.TrainingDay.CarbsG;
        settings.TrainerFatTargetG = targets.TrainingDay.FatG;
        settings.TrainerRestCalorieTarget = targets.RestDay?.Calories;
        settings.TrainerRestProteinTargetG = targets.RestDay?.ProteinG;
        settings.TrainerRestCarbsTargetG = targets.RestDay?.CarbsG;
        settings.TrainerRestFatTargetG = targets.RestDay?.FatG;
    }

    /// <summary>Removes the trainer's targets, handing the user back their own goal.</summary>
    public static void Clear(UserSettings settings)
    {
        settings.TrainerTargetsSetById = null;
        settings.TrainerCalorieTarget = null;
        settings.TrainerProteinTargetG = null;
        settings.TrainerCarbsTargetG = null;
        settings.TrainerFatTargetG = null;
        settings.TrainerRestCalorieTarget = null;
        settings.TrainerRestProteinTargetG = null;
        settings.TrainerRestCarbsTargetG = null;
        settings.TrainerRestFatTargetG = null;
    }

    /// <summary>Clears, as part of the caller's next save, the targets on the settings rows
    /// <paramref name="setBy"/> selects — for when the trainer who set them stops being the
    /// user's trainer.</summary>
    /// <remarks>Loaded and changed through the change tracker rather than with
    /// <c>ExecuteUpdate</c>: the interceptor then stamps each row, so the client's devices see
    /// the change in the feed and are asked to pull, in the same transaction as the
    /// relationship change itself. The caller saves.</remarks>
    public static async Task ClearWhereAsync(AppDbContext context, System.Linq.Expressions.Expression<Func<UserSettings, bool>> setBy)
    {
        var rows = await context.UserSettings
            .Where(s => s.TrainerTargetsSetById != null)
            .Where(setBy)
            .ToListAsync();
        foreach (var row in rows) Clear(row);
    }

    /// <summary>The user's own nutrition goals stored on a settings row. Never null: the
    /// training-day calories are <see cref="UserSettings.DailyCalorieGoal"/> itself.</summary>
    public static NutritionTargetsDto ReadGoals(UserSettings settings) => new()
    {
        TrainingDay = new DayTargetsDto
        {
            Calories = settings.DailyCalorieGoal,
            ProteinG = settings.ProteinGoalG,
            CarbsG = settings.CarbsGoalG,
            FatG = settings.FatGoalG,
        },
        RestDay = settings.RestDayCalorieGoal is { } restCalories
            ? new DayTargetsDto
            {
                Calories = restCalories,
                ProteinG = settings.RestDayProteinGoalG,
                CarbsG = settings.RestDayCarbsGoalG,
                FatG = settings.RestDayFatGoalG,
            }
            : null,
    };

    /// <summary>Stores the user's own <paramref name="goals"/> on the row, replacing all of
    /// them, the training-day calories (<see cref="UserSettings.DailyCalorieGoal"/>)
    /// included.</summary>
    public static void WriteGoals(UserSettings settings, NutritionTargetsDto goals)
    {
        settings.DailyCalorieGoal = goals.TrainingDay.Calories;
        settings.ProteinGoalG = goals.TrainingDay.ProteinG;
        settings.CarbsGoalG = goals.TrainingDay.CarbsG;
        settings.FatGoalG = goals.TrainingDay.FatG;
        settings.RestDayCalorieGoal = goals.RestDay?.Calories;
        settings.RestDayProteinGoalG = goals.RestDay?.ProteinG;
        settings.RestDayCarbsGoalG = goals.RestDay?.CarbsG;
        settings.RestDayFatGoalG = goals.RestDay?.FatG;
    }

    /// <summary>The set a user is held to: their trainer's targets when set, whole,
    /// otherwise their own goals. Null only for a user who has never saved settings.</summary>
    /// <remarks>Never a mix: a trainer's single set over the user's own rest-day goals is
    /// the trainer's on every day.</remarks>
    public static NutritionTargetsDto? InForce(UserSettingsResponseDto? settings) =>
        settings?.TrainerTargets ?? settings?.Goals;

    /// <summary>The targets a user is held to on a training day or a rest day (<see
    /// cref="InForce"/>), or, for a user who has never saved settings, the same default
    /// calorie goal their app shows.</summary>
    public static DayTargetsDto EffectiveFor(UserSettingsResponseDto? settings, bool trainingDay) =>
        InForce(settings)?.For(trainingDay)
        ?? new DayTargetsDto { Calories = UserSettings.DefaultDailyCalorieGoal };
}
