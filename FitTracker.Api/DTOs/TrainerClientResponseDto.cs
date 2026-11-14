namespace FitTracker.Api.DTOs;

public class TrainerClientResponseDto
{
    public Guid Id { get; set; }
    public Guid TrainerId { get; set; }
    public string TrainerName { get; set; } = string.Empty;
    public Guid ClientId { get; set; }
    public string ClientName { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public string InviteCode { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    public DateTime? AcceptedAt { get; set; }
}

public class TrainerClientStatusDto
{
    public bool IsTrainerClient { get; set; }

    /// <summary>Whether this user holds a trainer licence. Note this is no longer
    /// "has at least one client" — a trainer with an empty roster is still a
    /// trainer, and needs the console in order to stop being one.</summary>
    public bool IsTrainer { get; set; }

    public string? TrainerName { get; set; }
    public Guid? TrainerId { get; set; }

    /// <summary>The caller's own Active relationship as a client, which the app needs to
    /// leave their trainer (<c>DELETE api/TrainerClient/{relationshipId}</c>). Null when
    /// they have none.</summary>
    public Guid? RelationshipId { get; set; }

    /// <summary>True until this user has recorded explicit consent to the processing of
    /// their health data. Carried here, not on the login response: the app restores a
    /// cached session without signing in again, and this is the one answer it asks the
    /// server for on every start. Set by the controller, which reads the user.</summary>
    public bool HealthConsentRequired { get; set; }

    /// <summary>True while this user's address has not been confirmed (issue #200). Nothing is
    /// refused meanwhile; the app shows a banner with a resend action. Here, not on the login
    /// response, for the reason <see cref="HealthConsentRequired"/> gives. Set by the controller.</summary>
    public bool EmailUnconfirmed { get; set; }

    /// <summary>Whether this user gets Pro from a licence: either their trainer's
    /// paid, current one, or their own.
    ///
    /// Computed entirely server-side. The client must not try to derive premium
    /// from the mere existence of a trainer relationship — doing so is what made
    /// any invite code a free Pro dispenser.</summary>
    public bool ProFromLicence { get; set; }

    /// <summary>Whether this user holds the app-store Pro entitlement, as RevenueCat's
    /// webhook last reported it.
    ///
    /// The device asks RevenueCat itself, but the web build can't (its SDK script is
    /// blocked, see docs/legal-compliance-eu-de.md §17.1), so without this a user who
    /// bought Pro on their phone had none in the browser. Kept apart from
    /// <see cref="ProFromLicence"/>: the two are sibling sources, never merged
    /// (docs/revenuecat-self-managed-pins.md).</summary>
    public bool ProFromStore { get; set; }

    /// <summary>For a trainee whose trainer's licence has lapsed: when their
    /// derived Pro stops. Null when nothing is expiring.</summary>
    public DateTime? ProEndsAt { get; set; }

    /// <summary>The caller's own plan. Null for users who aren't trainers.</summary>
    public TrainerLicenceDto? Licence { get; set; }
}
