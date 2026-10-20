using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;

namespace FitTracker.Api.Services;

/// <summary>The rules every console read that counts a client's training shares: which
/// sessions are the current programme's, how many were planned and done on a stretch of
/// days, and where a week starts. One copy each, so the roster's adherence, the attendance
/// chart and a weekly check-in cannot disagree about what a session is. See
/// docs/trainer-console-loading.md and docs/trainer-session-review.md.</summary>
internal static class ClientTrainingFolds
{
    /// <summary>The Monday of the week containing <paramref name="today"/>.</summary>
    /// <remarks>The obvious spelling, <c>AddDays(-(int)DayOfWeek + 1)</c>, is wrong on Sunday:
    /// <see cref="DayOfWeek.Sunday"/> is 0, so it lands on tomorrow and the whole week reads as
    /// empty. Shifting by 6 first makes Monday the zero point.</remarks>
    internal static DateTime WeekStartFor(DateTime today) =>
        today.Date.AddDays(-(((int)today.DayOfWeek + 6) % 7));

    /// <summary>Drops the sessions a client is no longer on the hook for, so that every
    /// trainer-facing count and list is drawn from the same set of sessions.</summary>
    /// <remarks>Moving a client onto a new plan only clears <c>IsActive</c> on the old one:
    /// every date that plan ever generated stays in ScheduledWorkouts, unstarted, forever.
    /// Counted as planned-and-not-completed they hold adherence down for work that was never
    /// asked of the client, and listed in Session Review they read as a client who stopped
    /// turning up. A session from a dead plan is only real if the client engaged with it
    /// while the plan was live; sessions scheduled by hand carry no plan and are always the
    /// client's current business.</remarks>
    internal static List<ScheduledWorkoutResponseDto> FilterToCurrentProgramme(
        List<ScheduledWorkoutResponseDto> scheduled,
        List<WorkoutPlanResponseDto> plans)
    {
        var activePlanIds = plans.Where(p => p.IsActive).Select(p => p.Id).ToHashSet();

        return scheduled.Where(w =>
            w.WorkoutPlanId is not Guid planId
            || activePlanIds.Contains(planId)
            || w.IsCompleted
            || w.IsSkipped
            || w.Exercises.Any(e => e.Sets.Count > 0)).ToList();
    }

    /// <summary>Counts the sessions planned and completed on the days
    /// <c>[firstDay, endExclusive)</c>, bucketed by the day each is on.</summary>
    /// <remarks>The attendance chart and the weekly check-in both count with this, from a
    /// list already through <see cref="FilterToCurrentProgramme"/>, so the bar for a week and
    /// that week's check-in can't disagree.</remarks>
    internal static (int Planned, int Completed) SessionsBetween(
        List<ScheduledWorkoutResponseDto> scheduled, DateTime firstDay, DateTime endExclusive)
    {
        var inWindow = scheduled
            .Where(w => ClientDayWindow.DayOf(w.ScheduledDate) >= firstDay
                     && ClientDayWindow.DayOf(w.ScheduledDate) < endExclusive)
            .ToList();
        return (inWindow.Count, inWindow.Count(w => w.IsCompleted));
    }
}
