using System.Text.Json;

namespace FitTracker.Api.Repositories;

/// <summary>
/// A trainer plan's Cycle: a repeating list of slots, each one of the plan's workouts or a
/// rest day (null), laid across the calendar from the plan's <c>StartDate</c>. A day's slot is
/// its distance from that start, counted around the cycle — never "the slot after the last
/// session", so a postponed session moves one day and the pattern doesn't drift with it.
/// See <c>docs/trainer-plan-schedules.md</c>.
/// </summary>
public static class CycleCalendar
{
    /// <summary>The days in <c>[from, end)</c> that have a workout, and which one. All three
    /// are UTC midnights (<see cref="ClientDayWindow.DayOf"/>).</summary>
    public static IEnumerable<(DateTime Day, Guid WorkoutId)> Days(
        DateTime start, IReadOnlyList<Guid?> slots, DateTime from, DateTime end)
    {
        for (var day = from; day < end; day = day.AddDays(1))
        {
            var offset = (int)(day - start).TotalDays % slots.Count;
            if (slots[(offset + slots.Count) % slots.Count] is Guid workoutId) yield return (day, workoutId);
        }
    }

    /// <summary>How a trainer plan's slots are stored in <c>CyclePatternJson</c>: workout ids,
    /// null for rest. A trainee's own plan stores names there instead (the app's own format),
    /// which is why only trainer plans are ever read back with <see cref="Parse"/>.</summary>
    public static string Serialize(IReadOnlyList<Guid?> slots) => JsonSerializer.Serialize(slots);

    /// <summary>The slots stored on a trainer plan, or empty for anything that isn't a list of
    /// ids (a Free-choice plan's "", or a plan from before Cycles were laid by the server).</summary>
    public static List<Guid?> Parse(string json)
    {
        try
        {
            return JsonSerializer.Deserialize<List<Guid?>>(json) ?? [];
        }
        catch (JsonException)
        {
            return [];
        }
    }
}
