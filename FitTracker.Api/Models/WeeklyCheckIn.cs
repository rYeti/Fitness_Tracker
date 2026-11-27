namespace FitTracker.Api.Models;

/// <summary>A client's answer to one week's check-in, with the week as it stood when they
/// answered.</summary>
/// <remarks>
/// <para>Online-only: not an <see cref="ISyncRoot"/>, never on the device, never in the
/// changes feed. The client writes it once, from the check-in screen, and both sides read it
/// through their own endpoints. See docs/trainer-weekly-check-in.md.</para>
/// <para>Keyed by trainer as well as client, so a client's next trainer never sees the
/// check-ins they wrote for the last one.</para>
/// </remarks>
public class WeeklyCheckIn
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid TrainerId { get; set; }
    public User Trainer { get; set; } = null!;

    public Guid ClientId { get; set; }
    public User Client { get; set; } = null!;

    /// <summary>The check-in day the week ends on. A calendar day in the client's own
    /// calendar, stored as a <c>date</c> — not an instant, which is the whole of
    /// docs/trainer-console-session-dates.md.</summary>
    public DateOnly WeekEnding { get; set; }

    /// <summary>Every answer, frozen with its question as it was asked, as a list of
    /// <c>CheckInAnswerDto</c>. Null on a check-in stored before trainers wrote their own
    /// questions, which keeps its answers in the three columns below.</summary>
    public string? AnswersJson { get; set; }

    /// <summary>Before <see cref="AnswersJson"/>: how the client rated their energy, 1–5.</summary>
    public int? Energy { get; set; }

    /// <summary>Before <see cref="AnswersJson"/>: how the client rated their sleep, 1–5.</summary>
    public int? Sleep { get; set; }

    /// <summary>Before <see cref="AnswersJson"/>: "anything your coach should know?".</summary>
    public string? Note { get; set; }

    /// <summary>The week's figures as computed when the client submitted, as a
    /// <c>CheckInWeekStatsDto</c>. Stored and read back whole; the server never queries
    /// into it.</summary>
    public string StatsJson { get; set; } = "{}";

    public DateTime SubmittedAt { get; set; } = DateTime.UtcNow;

    /// <summary>When the trainer marked it reviewed; null until they do.</summary>
    public DateTime? ReviewedAt { get; set; }
}
