using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

public interface ITrainerClientRepository
{
    /// <summary>Counts the seats this trainer occupies: active clients plus
    /// invites that are still redeemable.</summary>
    Task<int> CountSeatsUsedAsync(Guid trainerId);

    /// <summary>Creates a pending relationship row with a fresh invite code for the
    /// trainer, if their plan has a free seat.</summary>
    Task<CreateInviteResult> CreateInviteAsync(Guid trainerId);

    /// <summary>Looks up the pending relationship by invite code and activates it
    /// for the accepting client. The seat limit is re-checked here, not trusted
    /// from when the code was minted.</summary>
    Task<AcceptInviteResult> AcceptInviteAsync(string inviteCode, Guid clientId, string? sharingConsentVersion);

    /// <summary>Withdraws an unredeemed invite, freeing its seat.</summary>
    Task<bool> RevokeInviteAsync(Guid inviteId, Guid trainerId);

    /// <summary>Returns the trainer's outstanding, still-redeemable invites.</summary>
    Task<List<TrainerClient>> GetPendingInvitesAsync(Guid trainerId);

    /// <summary>Returns all relationships (any status) for the given trainer.</summary>
    Task<List<TrainerClient>> GetClientsAsync(Guid trainerId);

    /// <summary>Returns the client's current Active relationship, if any.</summary>
    Task<TrainerClient?> GetActiveRelationshipForClientAsync(Guid clientId);

    /// <summary>Ends a relationship. Requires the requesting user to be a party to it.
    /// Returns the ended relationship, or null when there was none the user is a party to.</summary>
    Task<TrainerClient?> RemoveRelationshipAsync(Guid relationshipId, Guid requestingUserId);

    /// <summary>Checks whether an Active relationship exists between this trainer and client.</summary>
    Task<bool> IsActiveTrainerOfAsync(Guid trainerId, Guid clientId);

    /// <summary>The Active relationships between <paramref name="userId"/> and any of
    /// <paramref name="otherPartyIds"/>, with the user on either side, as (trainer, client)
    /// pairs, in one query.</summary>
    Task<List<(Guid TrainerId, Guid ClientId)>> GetActivePairsAsync(Guid userId, IReadOnlyCollection<Guid> otherPartyIds);

    Task<TrainerClient?> GetActiveRelationshipAsync(Guid treinerId, Guid clientId);

    /// <summary>Replaces the check-in day and macro on the pair's Active relationship.
    /// Null when there is none.</summary>
    Task<TrainerClient?> SetCheckInSettingsAsync(Guid trainerId, Guid clientId, int? day, string macro);

    /// <summary>Replaces the client's own check-in questions on the pair's Active
    /// relationship; null asks them the trainer's standard set. Null when there is no such
    /// relationship.</summary>
    Task<TrainerClient?> SetCheckInQuestionsAsync(Guid trainerId, Guid clientId, string? questionsJson);
}
