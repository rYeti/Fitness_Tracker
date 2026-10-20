using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for trainer-facing reads/writes on a client's data.
/// Every method must be gated on <see cref="ITrainerClientService.IsActiveTrainerOfAsync"/>
/// before touching the client's data — see CLAUDE.md.</summary>
public interface ITrainerClientProgressService
{
    Task<List<WeightTrackingResponseDto>?> GetClientWeightHistoryAsync(Guid trainerId, Guid clientId);

    /// <summary>The client's body measurements for the last year, oldest first — or, when the
    /// client is not entitled to the feature, only <c>Locked = true</c>, with the values absent.
    /// Null when <paramref name="trainerId"/> isn't an active trainer of the client.</summary>
    Task<ClientMeasurementsDto?> GetClientMeasurementsAsync(Guid trainerId, Guid clientId);

    Task<ClientWorkoutSummaryDto?> GetClientWorkoutSummaryAsync(Guid trainerId, Guid clientId);

    Task<ClientWorkoutHistoryDto?> GetClientWorkoutHistoryAsync(Guid trainerId, Guid clientId, DateTime date);

    /// <summary>Returns the client's most recent sessions, newest first, each with its
    /// prescribed-vs-logged detail — backs the Session Review screen.</summary>
    /// <param name="count">Maximum sessions to return.</param>
    /// <returns>The sessions, or <c>null</c> if <paramref name="trainerId"/> isn't an
    /// active trainer of <paramref name="clientId"/>.</returns>
    Task<List<ClientSessionSummaryDto>?> GetClientSessionHistoryAsync(Guid trainerId, Guid clientId, int count);
}
