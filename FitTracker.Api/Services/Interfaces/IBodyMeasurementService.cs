using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for body measurements.</summary>
/// <remarks>Never refused for want of premium: see docs/trainer-body-measurements.md.</remarks>
public interface IBodyMeasurementService
{
    /// <summary>Records an entry, under the id the request carries when it has one (a repeat of
    /// an id updates the row it made; an id that is someone else's throws
    /// <see cref="ClientIdConflictException"/>; one the caller deleted throws
    /// <see cref="ClientIdGoneException"/>).</summary>
    Task<BodyMeasurementResponseDto> LogAsync(BodyMeasurementRequestDto request, Guid userId);

    /// <summary>The user's entries, newest first — only those changed since
    /// <paramref name="changedSince"/> when it is given, for the changes feed.</summary>
    Task<List<BodyMeasurementResponseDto>> GetAsync(Guid userId, DateTime? changedSince = null);

    /// <summary>The user's entries dated on or after <paramref name="from"/>, oldest first.</summary>
    Task<List<BodyMeasurementResponseDto>> GetSinceAsync(Guid userId, DateTime from);

    /// <summary>Replaces an entry the user owns; null when there is none.</summary>
    Task<BodyMeasurementResponseDto?> UpdateAsync(Guid id, Guid userId, BodyMeasurementRequestDto request);

    /// <summary>Deletes an entry the user owns; false when there is none.</summary>
    Task<bool> DeleteAsync(Guid id, Guid userId);
}
