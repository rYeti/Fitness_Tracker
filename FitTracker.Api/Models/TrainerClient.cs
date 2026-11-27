using System.Linq.Expressions;

namespace FitTracker.Api.Models;

public enum TrainerClientStatus { Pending, Active, Revoked }

/// <summary>Relationship between a trainer and one of their clients.</summary>
public class TrainerClient
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid TrainerId { get; set; }
    public User Trainer { get; set; } = null!;

    /// <summary>Null until a client accepts the invite.</summary>
    public Guid? ClientId { get; set; }
    public User? Client { get; set; }

    public TrainerClientStatus Status { get; set; } = TrainerClientStatus.Pending;

    /// <summary>Short code the client uses to accept the invite.</summary>
    public string InviteCode { get; set; } = string.Empty;

    /// <summary>Invite codes are only valid until this time — unused pending invites expire.</summary>
    public DateTime ExpiresAt { get; set; }

    /// <summary>A pending invite that hasn't expired at <paramref name="now"/>: the one
    /// definition of a redeemable code, used by the seat count, the pending-invite list and
    /// redemption alike. Expiry is never stored, so a second copy of this comparison is a
    /// second answer to the same question. An expression so EF can translate it.</summary>
    public static Expression<Func<TrainerClient, bool>> LiveInviteAt(DateTime now) =>
        t => t.Status == TrainerClientStatus.Pending && t.ExpiresAt > now;

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? AcceptedAt { get; set; }

    /// <summary>Which wording of the sharing consent the client ticked when they
    /// redeemed the code (a <see cref="ConsentVersions"/> value); <see cref="AcceptedAt"/>
    /// is when. A redemption can't complete without it, so an Active row accepted
    /// since this column exists always has one. Null on older rows.</summary>
    public string? SharingConsentVersion { get; set; }

    /// <summary>When the trainer last opened this chat thread. Null until they do.</summary>
    /// <remarks>
    /// Read state is per-viewer but a pair shares one relationship row, so each
    /// side needs its own column — a single shared one would let whoever opened
    /// the thread last clear the other party's unread badge.
    /// </remarks>
    public DateTime? TrainerLastReadAt { get; set; }

    /// <summary>When the client last opened this chat thread. Null until they do.</summary>
    public DateTime? ClientLastReadAt { get; set; }

    /// <summary>The weekday the client's weekly check-in falls on, as an ISO weekday
    /// (1 = Monday … 7 = Sunday); null while the trainer hasn't asked for check-ins.</summary>
    /// <remarks>ISO rather than <see cref="DayOfWeek"/>, whose Sunday is 0, because the
    /// Flutter client's <c>DateTime.weekday</c> is ISO. The one conversion is in
    /// <see cref="CheckIns.CheckInWeeks"/>. See docs/trainer-weekly-check-in.md.</remarks>
    public int? CheckInDay { get; set; }

    /// <summary>Which macro the check-in counts "days on target" for: one of
    /// <see cref="CheckIns.CheckInMacros"/>.</summary>
    public string CheckInMacro { get; set; } = CheckIns.CheckInMacros.Protein;

    /// <summary>The questions this client's check-in asks, when the trainer gave them their
    /// own; null asks the trainer's standard set (<see cref="TrainerCheckInForm"/>). See
    /// <see cref="CheckIns.CheckInQuestions"/>.</summary>
    public string? CheckInQuestionsJson { get; set; }
}
