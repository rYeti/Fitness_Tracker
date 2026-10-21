using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ITrainerRosterService"/> and docs/trainer-console-loading.md.</summary>
public class TrainerRosterService(
    ITrainerClientService trainerClientService,
    IWorkoutPlanService workoutPlanService,
    IScheduledWorkoutService scheduledWorkoutService) : ITrainerRosterService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;

    /// <summary>Everything the Dashboard needs about a trainer's roster, gathered once.</summary>
    private sealed record RosterAggregate(
        List<TrainerRosterEntryDto> Roster,
        int CompletedThisWeek,
        double AvgAdherencePercent);

    /// <summary>Builds the roster rows and the KPI totals from one set of queries.</summary>
    /// <remarks>
    /// This used to be two <c>foreach</c> loops over the roster — one per endpoint — each doing
    /// two awaited round trips per client, each of which loaded every session that client had
    /// ever logged with every exercise and every set, so that a 28-day count and one MAX could be
    /// taken in memory. A dashboard paint cost 4N+2 queries and materialised the whole roster's
    /// training history twice. It is now four queries, whatever the roster's size, and the
    /// database does the counting.
    ///
    /// The two endpoints still exist separately (published clients call both, and the Dashboard
    /// wants them to resolve independently), but they are computed from one snapshot here so the
    /// two halves of one screen can never disagree about what "now" is.
    /// </remarks>
    private async Task<RosterAggregate> BuildRosterAggregateAsync(Guid trainerId)
    {
        var clients = await _trainerClientService.GetClientsAsync(trainerId);
        if (clients.Count == 0) return new RosterAggregate([], 0, 0);

        // Read the clock once. Two reads either side of midnight disagree, and the roster and
        // the KPIs beside it would then be measuring different weeks.
        var today = DateTime.UtcNow.Date;
        var weekStart = ClientTrainingFolds.WeekStartFor(today);
        var weekEnd = weekStart.AddDays(7);
        // Trailing 4 weeks rather than the current week alone: a Monday-morning roster would
        // otherwise show every client at 0%.
        var windowStart = today.AddDays(-28);
        // Exclusive, and a day past today, so a session logged this afternoon still counts.
        var windowEnd = today.AddDays(1);

        var clientIds = clients.Select(c => c.ClientId).ToList();

        // A session's date is the client's local midnight stored as an instant, so each of
        // these calendar days is compared at the first instant that belongs to it. Handing
        // the repository the UTC midnights counted a Monday session in the week before it
        // for anyone east of UTC. See docs/trainer-console-session-dates.md.
        var stats = (await _scheduledWorkoutService.GetClientTrainingStatsAsync(
                clientIds,
                ClientDayWindow.StartOf(windowStart),
                ClientDayWindow.StartOf(windowEnd),
                ClientDayWindow.StartOf(weekStart),
                ClientDayWindow.StartOf(weekEnd)))
            .ToDictionary(s => s.ClientId);
        var lastSessions = await _scheduledWorkoutService.GetLastCompletedSessionDatesAsync(clientIds);
        var activePlans = await _workoutPlanService.GetActivePlansAsync(clientIds);

        var roster = clients.Select(client =>
        {
            // A client with nothing scheduled in the window has no row in `stats` at all.
            // That is the point: no scheduled sessions means "no data", not "0% adherent".
            var hasStats = stats.TryGetValue(client.ClientId, out var s);

            return new TrainerRosterEntryDto
            {
                ClientId = client.ClientId,
                ClientName = client.ClientName,
                ProgramLabel = activePlans.GetValueOrDefault(client.ClientId)?.Name,
                PlanEndsOn = activePlans.GetValueOrDefault(client.ClientId)?.LastSessionDate is { } endsOn
                    ? ClientDayWindow.DayOf(endsOn)
                    : null,
                AdherencePercent = hasStats && s.PlannedInWindow > 0
                    ? (double)s.CompletedInWindow / s.PlannedInWindow * 100
                    : null,
                LastSessionDate = lastSessions.TryGetValue(client.ClientId, out var last)
                    ? ClientDayWindow.DayOf(last)
                    : null,
            };
        }).ToList();

        var completedThisWeek = stats.Values.Sum(s => s.CompletedThisWeek);
        // Averaged over the clients who actually had something scheduled, so a client with an
        // empty week doesn't drag the number down as if they had skipped it.
        var scheduledThisWeek = stats.Values.Where(s => s.PlannedThisWeek > 0).ToList();
        var avgAdherence = scheduledThisWeek.Count > 0
            ? scheduledThisWeek.Average(s => (double)s.CompletedThisWeek / s.PlannedThisWeek) * 100
            : 0;

        return new RosterAggregate(roster, completedThisWeek, avgAdherence);
    }

    /// <inheritdoc/>
    public async Task<TrainerDashboardKpisDto> GetDashboardKpisAsync(Guid trainerId)
    {
        var aggregate = await BuildRosterAggregateAsync(trainerId);

        return new TrainerDashboardKpisDto
        {
            ActiveClientCount = aggregate.Roster.Count,
            SessionsThisWeek = aggregate.CompletedThisWeek,
            AvgAdherencePercent = aggregate.AvgAdherencePercent,
        };
    }

    /// <inheritdoc/>
    public async Task<List<TrainerRosterEntryDto>> GetRosterAsync(Guid trainerId) =>
        (await BuildRosterAggregateAsync(trainerId)).Roster;
}
