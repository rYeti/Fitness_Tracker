using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Nutrition;

/// <summary>
/// The one place that reads, writes and resolves a trainer's nutrition targets.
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

    /// <summary>Takes the relationship rows <paramref name="which"/> selects for the rest of the
    /// caller's transaction, and answers how many there were.</summary>
    /// <remarks>
    /// The trainer's write and the end of a relationship each read what the other writes (the
    /// write reads the relationship, the end reads the targets it must clear), so on Postgres
    /// either can commit between the other's read and its write and leave targets on a client
    /// whose trainer is gone. Both take the relationship row first, with this no-op update:
    /// whichever comes second waits for the first to commit, then reads what it committed.
    /// Postgres re-evaluates an update's predicate on the row the first one left, so a
    /// condition in <paramref name="which"/> (<c>Status == Active</c>) is asked again after the
    /// wait, never answered from a read made before it. See
    /// docs/security-nutrition-target-race.md. <c>TrainerClient</c> is not a synced row, so
    /// this update needs no stamp.
    /// </remarks>
    public static Task<int> LockRelationshipsAsync(AppDbContext context, System.Linq.Expressions.Expression<Func<TrainerClient, bool>> which) =>
        context.TrainerClients.Where(which).ExecuteUpdateAsync(s => s.SetProperty(t => t.Status, t => t.Status));

    /// <summary>The targets a user is held to on a training day or a rest day: the
    /// trainer's when set, otherwise the user's own calorie goal with no macro targets.</summary>
    /// <param name="settings">The user's settings; null for a user who has never saved any,
    /// who gets the same default their app shows.</param>
    public static DayTargetsDto EffectiveFor(UserSettingsResponseDto? settings, bool trainingDay) =>
        settings?.TrainerTargets?.For(trainingDay)
        ?? new DayTargetsDto
        {
            Calories = settings?.DailyCalorieGoal ?? UserSettings.DefaultDailyCalorieGoal,
        };
}
