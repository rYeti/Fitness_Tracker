using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>The figures for one weekly check-in (docs/trainer-weekly-check-in.md). The one
/// computation behind the client's preview, the frozen copy and the trainer's live view.</summary>
public interface ICheckInWeekCalculator
{
    /// <summary>The figures for the check-in week ending on <paramref name="weekEnding"/>,
    /// counting days on target for <paramref name="macro"/>. No access check: for callers
    /// that have already made one (<see cref="ICheckInService"/>).</summary>
    Task<CheckInWeekStatsDto> ComputeAsync(Guid clientId, DateOnly weekEnding, string macro);
}
