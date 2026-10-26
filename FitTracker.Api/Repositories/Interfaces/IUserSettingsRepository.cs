using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Data-access contract for user settings.</summary>
public interface IUserSettingsRepository
{
    /// <summary>Returns the settings record for the specified user, or null if none exist yet.</summary>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the sync
    /// changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<UserSettings?> GetByUserIdAsync(Guid userId, DateTime? changedSince = null);

    /// <summary>Creates or replaces the settings record for the specified user.</summary>
    /// <remarks>Copies only the user's own fields. The trainer-set targets are never
    /// touched here — see <see cref="SetTrainerTargetsAsync"/>.</remarks>
    Task<UserSettings> UpsertAsync(Guid userId, UserSettings settings);

    /// <summary>Stores a trainer's nutrition targets on the user's settings, or clears them
    /// when <paramref name="targets"/> is null (returning null if the user has no settings row), creating the row (with the defaults every reader
    /// already assumes for a missing one) if the user has never saved settings.</summary>
    /// <remarks>A tracked write, so the change interceptor stamps the row: the user's devices
    /// see it in the changes feed and are asked to pull, and their trainers' consoles refresh.
    /// Writes nothing and returns null unless <paramref name="trainerId"/> is the user's Active
    /// trainer, asked inside the write's transaction (docs/security-nutrition-target-race.md).</remarks>
    Task<UserSettings?> SetTrainerTargetsAsync(Guid userId, Guid trainerId, NutritionTargetsDto? targets);
}
