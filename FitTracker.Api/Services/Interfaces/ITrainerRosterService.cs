using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>The trainer's own roster and Dashboard totals. Unlike the other console
/// services nothing here is about one client, so there is no per-client gate: the roster is
/// built from the trainer's Active relationships.</summary>
public interface ITrainerRosterService
{
    Task<TrainerDashboardKpisDto> GetDashboardKpisAsync(Guid trainerId);

    /// <summary>The trainer's active clients with the training stats the Dashboard
    /// roster shows (program, adherence, last session).</summary>
    Task<List<TrainerRosterEntryDto>> GetRosterAsync(Guid trainerId);
}
