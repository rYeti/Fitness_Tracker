namespace FitTracker.Api.Repositories;

/// <summary>
/// Translates between a calendar day and the instants the app stores a day as —
/// <see cref="Models.Meal.Date"/> and <see cref="Models.ScheduledWorkout.ScheduledDate"/>
/// are both written this way, and anything else the app logs against a day should be read
/// through here too.
///
/// <para>
/// A meal's or a session's date is a <em>day marker</em>, not a moment: the app logs against
/// local midnight and uploads it converted to UTC, so "21 Aug" for a client in UTC+2 lands
/// in the column as <c>2026-08-20T22:00:00Z</c>. Selecting
/// <c>[day 00:00Z, day+1 00:00Z)</c> therefore misses that meal and picks up the
/// following day's instead — wrong by a full day for anyone not sitting on UTC.
/// </para>
///
/// <para>
/// Since the stored value is always some zone's midnight, centring the window on the
/// day — <c>[day 00:00Z − 12h, day 00:00Z + 12h)</c> — is equivalent to rounding the
/// stored instant to the nearest UTC midnight, and recovers the intended day for every
/// UTC offset from −11:59 through +12:00. It attributes UTC+13/+14 (New Zealand during
/// DST, Samoa, Kiribati) to the previous day; removing that last gap means storing the
/// date as a real <c>date</c> column rather than a timestamp.
/// </para>
///
/// <para>
/// Both bounds are returned with <see cref="DateTimeKind.Utc"/> deliberately. Npgsql
/// refuses to write a <see cref="DateTimeKind.Unspecified"/> value to a
/// <c>timestamp with time zone</c> column, so a query built from a raw
/// <c>[FromQuery] DateTime</c> throws at execution time.
/// </para>
/// </summary>
public static class ClientDayWindow
{
    /// <summary>Half-width of the window: the largest UTC offset it can recover.</summary>
    private const int OffsetToleranceHours = 12;

    /// <summary>
    /// Normalises a requested day — a bound <c>[FromQuery] DateTime</c>, say — to the
    /// UTC midnight the buckets from <see cref="DayOf"/> are keyed on.
    /// </summary>
    public static DateTime DayFor(DateTime day) => MidnightUtc(day);

    /// <summary>
    /// The half-open instant range holding the meals logged between
    /// <paramref name="firstDay"/> and <paramref name="lastDay"/>, both inclusive.
    /// </summary>
    public static (DateTime Start, DateTime End) ForRange(DateTime firstDay, DateTime lastDay) =>
        (StartOf(firstDay), StartOf(lastDay.AddDays(1)));

    /// <summary>
    /// Whether <paramref name="day"/> is over for a client anywhere: the server doesn't know
    /// their zone, so it waits for the last one (UTC-12) to reach the next midnight. Until
    /// then a day with nothing logged may still be trained.
    /// </summary>
    public static bool HasEnded(DateTime day, DateTime now) =>
        now >= MidnightUtc(day).AddDays(1).AddHours(OffsetToleranceHours);

    /// <summary>
    /// The first stored instant that belongs to <paramref name="day"/>. Because the windows
    /// tile, <c>[StartOf(a), StartOf(b))</c> holds exactly the days <c>a … b−1</c> — which
    /// is how to turn a half-open range of calendar days into a query bound, instead of
    /// comparing a stored instant to a UTC midnight.
    /// </summary>
    public static DateTime StartOf(DateTime day)
    {
        var midnight = MidnightUtc(day);
        // An unset date (0001-01-01) is the earliest instant there is; shifting it back
        // would throw rather than read as "from the beginning".
        return midnight <= DateTime.MinValue.AddHours(OffsetToleranceHours)
            ? DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc)
            : midnight.AddHours(-OffsetToleranceHours);
    }

    /// <summary>
    /// The window holding every meal logged on the same calendar day as
    /// <paramref name="storedDate"/> — which is an instant as stored, not a
    /// calendar day, so it is resolved through <see cref="DayOf"/> first.
    /// Passing the raw instant to <see cref="ForRange"/> instead would build the
    /// window around the wrong day and, for anything east of UTC, one that does
    /// not even contain the meal it came from.
    /// </summary>
    public static (DateTime Start, DateTime End) ForDayOf(DateTime storedDate)
    {
        var day = DayOf(storedDate);
        return ForRange(day, day);
    }

    /// <summary>
    /// The calendar day a stored meal instant belongs to — the inverse of
    /// <see cref="ForRange"/>, for bucketing a range query back into days.
    /// </summary>
    public static DateTime DayOf(DateTime storedDate) =>
        MidnightUtc(storedDate.AddHours(OffsetToleranceHours));

    /// <summary>
    /// The calendar day a plan's <see cref="Models.WorkoutPlan.StartDate"/> stands for, as a
    /// UTC midnight. Unlike a meal's date, that column holds two kinds of value: a day marker
    /// (a start the client picked, sent as their local midnight, or a trainer's Cycle, laid on
    /// a UTC midnight), which <see cref="DayOf"/> recovers; and a moment (a plan made
    /// "now" on the phone, a programme assigned without a Cycle), which <see cref="DayOf"/>
    /// would round forward a day whenever it fell after noon UTC. A zone's midnight is a whole
    /// second; a clock reading almost never is, so that is what tells them apart.
    /// </summary>
    public static DateTime StartDayOf(DateTime startDate) =>
        startDate.Ticks % TimeSpan.TicksPerSecond == 0 ? DayOf(startDate) : MidnightUtc(startDate);

    // Takes the calendar fields rather than DateTime.Date so the result doesn't depend
    // on the caller's Kind: .Date on a Local value truncates in local time, which would
    // shift the window by the server's own offset.
    private static DateTime MidnightUtc(DateTime value) =>
        new(value.Year, value.Month, value.Day, 0, 0, 0, DateTimeKind.Utc);
}
