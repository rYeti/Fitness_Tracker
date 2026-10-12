using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Data-access contract for body measurement entries.</summary>
public interface IBodyMeasurementRepository
{
    /// <summary>The user's entries, newest first.</summary>
    /// <param name="userId">The user's ID.</param>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the
    /// sync changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<List<BodyMeasurement>> GetAsync(Guid userId, DateTime? changedSince = null);

    /// <summary>The user's entries dated on or after <paramref name="from"/>, oldest first.</summary>
    /// <remarks>Trainer-facing charts want a window and a defined order.</remarks>
    Task<List<BodyMeasurement>> GetSinceAsync(Guid userId, DateTime from);

    /// <summary>Persists a new entry under <paramref name="id"/>, with every field of the request.</summary>
    Task<BodyMeasurement> CreateAsync(Guid id, Guid userId, BodyMeasurementRequestDto dto);

    /// <summary>Who owns the entry stored under <paramref name="id"/>, or null when there is
    /// none. Lets a create tell a repeat of its own id from someone else's (see
    /// <c>ClientIds</c>).</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    /// <summary>Replaces every field of an entry the user owns; null when there is none.</summary>
    Task<BodyMeasurement?> UpdateAsync(Guid id, Guid userId, BodyMeasurementRequestDto dto);

    /// <summary>Deletes an entry the user owns; false when there is none.</summary>
    Task<bool> DeleteAsync(Guid id, Guid userId);
}
