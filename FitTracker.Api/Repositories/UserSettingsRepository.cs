using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Nutrition;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IUserSettingsRepository"/>.</summary>
public class UserSettingsRepository(AppDbContext context) : IUserSettingsRepository
{
    /// <inheritdoc/>
    public Task<UserSettings?> GetByUserIdAsync(Guid userId, DateTime? changedSince = null) =>
        context.UserSettings.AsNoTracking().Where(s => s.UserId == userId).ChangedSince(changedSince).FirstOrDefaultAsync();

    /// <inheritdoc/>
    public async Task<UserSettings> UpsertAsync(Guid userId, UserSettings settings)
    {
        var existing = await context.UserSettings.FirstOrDefaultAsync(s => s.UserId == userId);

        if (existing == null)
        {
            settings.Id = Guid.NewGuid();
            settings.UserId = userId;
            context.UserSettings.Add(settings);
        }
        else
        {
            // The user's own fields only. The trainer's targets (TrainerCalorieTarget and the
            // rest) are server-owned and stay as they are: this is a whole-row replace sent by
            // every device with an unsent edit, a theme switch included.
            existing.DailyCalorieGoal = settings.DailyCalorieGoal;
            existing.ThemeMode = settings.ThemeMode;
            existing.Name = settings.Name;
            existing.Age = settings.Age;
            existing.HeightCm = settings.HeightCm;
            existing.Sex = settings.Sex;
            existing.ActivityLevel = settings.ActivityLevel;
            existing.GoalType = settings.GoalType;
            existing.StartingWeight = settings.StartingWeight;
            existing.GoalWeight = settings.GoalWeight;
            settings = existing;
        }

        await context.SaveChangesAsync();
        return settings;
    }

    /// <inheritdoc/>
    public async Task<UserSettings?> SetTrainerTargetsAsync(Guid userId, Guid trainerId, NutritionTargetsDto? targets)
    {
        var retried = false;
        while (true)
        {
            // The Active check is asked here, in the write's own transaction, by the statement
            // that takes the relationship row, and not only by the caller's earlier read: the
            // relationship can end between the two, and its end clears only the targets it can
            // see. A transaction per attempt, because on Postgres a failed insert aborts the
            // transaction it ran in. See docs/security-nutrition-target-race.md.
            await using var transaction = await context.Database.BeginTransactionAsync();
            var active = await NutritionTargets.LockRelationshipsAsync(context, t =>
                t.TrainerId == trainerId && t.ClientId == userId && t.Status == TrainerClientStatus.Active);
            if (active == 0) return null;

            var settings = await context.UserSettings.FirstOrDefaultAsync(s => s.UserId == userId);
            if (settings == null)
            {
                // Nothing to clear on a row that doesn't exist.
                if (targets == null) return null;
                settings = new UserSettings { Id = Guid.NewGuid(), UserId = userId };
                context.UserSettings.Add(settings);
            }

            if (targets == null) NutritionTargets.Clear(settings);
            else NutritionTargets.Write(settings, trainerId, targets);

            try
            {
                await context.SaveNewAsync();
                await transaction.CommitAsync();
                return settings;
            }
            catch (DbUpdateException) when (!retried)
            {
                // The user's own first PUT inserted their row between our read and our
                // insert (one row per user, enforced by a unique index): read it and apply
                // the targets to that one instead.
                retried = true;
            }
        }
    }
}
