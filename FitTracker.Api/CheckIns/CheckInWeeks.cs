namespace FitTracker.Api.CheckIns;

/// <summary>The macros a trainer can choose for a check-in's "days on target" figure.</summary>
public static class CheckInMacros
{
    public const string Protein = "protein";
    public const string Carbs = "carbs";
    public const string Fat = "fat";

    public static readonly IReadOnlyList<string> All = [Protein, Carbs, Fat];

    public static bool IsValid(string? macro) => macro is not null && All.Contains(macro);
}

/// <summary>Where a client's check-in week stands.</summary>
public static class CheckInStatuses
{
    /// <summary>The trainer hasn't chosen a check-in day.</summary>
    public const string NotScheduled = "notScheduled";

    /// <summary>The first check-in day since the relationship began hasn't come yet.</summary>
    public const string Upcoming = "upcoming";

    /// <summary>The week is open and the client hasn't answered.</summary>
    public const string Due = "due";

    /// <summary>A past week the client never answered. Only the console sees this.</summary>
    public const string Missed = "missed";

    /// <summary>Answered, waiting for the trainer.</summary>
    public const string Submitted = "submitted";

    /// <summary>Answered and marked reviewed.</summary>
    public const string Reviewed = "reviewed";
}

/// <summary>
/// The rules of a check-in week, in one place: which day a week ends on, which week is open,
/// whether a day counts as on target. See docs/trainer-weekly-check-in.md.
/// </summary>
public static class CheckInWeeks
{
    public const int NoteMaxLength = 1000;
    public const int MinRating = 1;
    public const int MaxRating = 5;

    /// <summary>How far a client's "today" may be from the server's UTC date. Every UTC
    /// offset in use is within a day of UTC, so a client's local date is the server's date,
    /// the day before or the day after; anything further is a wrong clock or a forged
    /// request.</summary>
    public const int TodayToleranceDays = 1;

    /// <summary>How far either side of a carbs or fat target still counts as on target.</summary>
    public const double RangeTolerance = 0.10;

    /// <summary>The ISO weekday (1 = Monday … 7 = Sunday) of <paramref name="day"/>.</summary>
    /// <remarks>The only conversion between ISO numbering and <see cref="DayOfWeek"/>, whose
    /// Sunday is 0. Spelled <c>(int)day.DayOfWeek</c> anywhere else, Sunday stops matching a
    /// check-in day of 7 and every Sunday client's week reads as never due.</remarks>
    public static int IsoWeekday(DateOnly day) =>
        day.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)day.DayOfWeek;

    public static bool IsValidDay(int? isoDay) => isoDay is >= 1 and <= 7;

    public static bool IsValidRating(int rating) => rating is >= MinRating and <= MaxRating;

    /// <summary>The latest day on or before <paramref name="today"/> that falls on
    /// <paramref name="isoDay"/>: the end of the week that is open on
    /// <paramref name="today"/>.</summary>
    public static DateOnly WeekEndingOnOrBefore(DateOnly today, int isoDay) =>
        today.AddDays(-((IsoWeekday(today) - isoDay + 7) % 7));

    /// <summary>The end of the latest week open for any client on
    /// <paramref name="serverToday"/>: a client <see cref="TodayToleranceDays"/> ahead of UTC
    /// is already in it. The console's own "current week" is the server's date's; this is
    /// the furthest a client's answer can be ahead of that.</summary>
    public static DateOnly LatestOpenWeekEnding(DateOnly serverToday, int isoDay) =>
        WeekEndingOnOrBefore(serverToday.AddDays(TodayToleranceDays), isoDay);

    /// <summary>The first day of the week that ends on <paramref name="weekEnding"/>.</summary>
    public static DateOnly FirstDay(DateOnly weekEnding) => weekEnding.AddDays(-6);

    /// <summary>The calendar date of a UTC instant, by its own fields.</summary>
    public static DateOnly DateOf(DateTime utc) => DateOnly.FromDateTime(utc);

    /// <summary>A day as the UTC midnight <c>ClientDayWindow</c> keys its buckets on.</summary>
    public static DateTime MidnightOf(DateOnly day) => day.ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);

    /// <summary>Whether a check-in day was a day the relationship existed on. A week whose
    /// check-in day came before the client joined was never theirs to answer.</summary>
    public static bool IsOffered(DateOnly weekEnding, DateTime? acceptedAt) =>
        acceptedAt is null || weekEnding >= DateOf(acceptedAt.Value);

    /// <summary>Whether <paramref name="clientToday"/> is a date some client could be on
    /// right now.</summary>
    public static bool IsPlausibleToday(DateOnly clientToday, DateOnly serverToday) =>
        Math.Abs(clientToday.DayNumber - serverToday.DayNumber) <= TodayToleranceDays;

    /// <summary>Whether a day with <paramref name="actual"/> grams of
    /// <paramref name="macro"/> was on a <paramref name="target"/> of that macro.</summary>
    /// <remarks>Protein is a floor: a coach sets a minimum, and eating more than it is not a
    /// miss. Carbs and fat are amounts to land near, so a day within
    /// <see cref="RangeTolerance"/> of the target either way counts, and overshooting it
    /// does not.</remarks>
    public static bool Hits(string macro, double actual, int target) =>
        macro == CheckInMacros.Protein
            ? actual >= target
            : Math.Abs(actual - target) <= target * RangeTolerance;
}
