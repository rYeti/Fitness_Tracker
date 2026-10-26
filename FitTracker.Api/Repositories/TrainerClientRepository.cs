using System.Security.Cryptography;
using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Nutrition;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>Data access for trainer-client invite/accept/removal and roster queries.</summary>
public class TrainerClientRepository(AppDbContext context) : ITrainerClientRepository
{
    private readonly AppDbContext _context = context;

    /// <summary>Counts the seats a trainer is currently occupying: active
    /// clients plus invites that are still redeemable.
    ///
    /// Outstanding invites count because otherwise a trainer could mint any
    /// number of codes while under the limit and blow straight past it when
    /// they were all redeemed.</summary>
    public async Task<int> CountSeatsUsedAsync(Guid trainerId) =>
        await _context.TrainerClients.CountAsync(t =>
            t.TrainerId == trainerId &&
            (t.Status == TrainerClientStatus.Active ||
             (t.Status == TrainerClientStatus.Pending && t.ExpiresAt > DateTime.UtcNow)));

    /// <summary>Creates a pending invite for the given trainer, valid for 7 days,
    /// provided they have a free seat.</summary>
    public async Task<CreateInviteResult> CreateInviteAsync(Guid trainerId)
    {
        var licence = await _context.TrainerLicences
            .FirstOrDefaultAsync(l => l.TrainerId == trainerId);
        if (licence == null)
        {
            return new CreateInviteResult(CreateInviteStatus.NoLicence, null, 0, 0);
        }

        if (!licence.IsEntitled)
        {
            return new CreateInviteResult(
                CreateInviteStatus.NotEntitled, null, 0, licence.SeatLimit);
        }

        var seatsUsed = await CountSeatsUsedAsync(trainerId);
        if (seatsUsed >= licence.SeatLimit)
        {
            return new CreateInviteResult(
                CreateInviteStatus.SeatLimitReached, null, seatsUsed, licence.SeatLimit);
        }

        var invite = new TrainerClient
        {
            TrainerId = trainerId,
            ClientId = null, // filled when accepted
            Status = TrainerClientStatus.Pending,
            InviteCode = GenerateCode(),
            ExpiresAt = DateTime.UtcNow.AddDays(7),
        };
        _context.TrainerClients.Add(invite);
        await _context.SaveChangesAsync();

        return new CreateInviteResult(
            CreateInviteStatus.Ok, invite, seatsUsed + 1, licence.SeatLimit);
    }

    /// <summary>Accepts a pending invite for the given client, revoking any existing
    /// active trainer relationship the client has.
    ///
    /// The seat check is repeated here rather than trusted from mint time: a code
    /// can be redeemed days later, by which point the trainer may have filled up
    /// or downgraded. Checking only when the code is issued makes the limit
    /// advisory.</summary>
    public async Task<AcceptInviteResult> AcceptInviteAsync(string inviteCode, Guid clientId, string? sharingConsentVersion)
    {
        // First, and before the invite is even looked up: a redemption shares the
        // client's health data with another person, which needs its own explicit
        // consent (Art. 9(2)(a) GDPR). Nothing below runs without it.
        if (sharingConsentVersion != ConsentVersions.TrainerSharing)
        {
            return new AcceptInviteResult(AcceptInviteStatus.ConsentRequired, null);
        }

        // Deliberately *not* filtering on expiry in the query — an expired code
        // and an unknown one need to produce different messages.
        var invite = await _context.TrainerClients
            .Include(t => t.Trainer)
            .FirstOrDefaultAsync(t =>
                t.InviteCode == inviteCode &&
                t.Status == TrainerClientStatus.Pending);

        if (invite == null)
        {
            return new AcceptInviteResult(AcceptInviteStatus.NotFound, null);
        }
        if (invite.ExpiresAt <= DateTime.UtcNow)
        {
            return new AcceptInviteResult(AcceptInviteStatus.Expired, null);
        }
        if (invite.TrainerId == clientId)
        {
            return new AcceptInviteResult(AcceptInviteStatus.SelfInvite, null);
        }

        var licence = await _context.TrainerLicences
            .FirstOrDefaultAsync(l => l.TrainerId == invite.TrainerId);
        if (licence == null || !licence.IsEntitled)
        {
            return new AcceptInviteResult(AcceptInviteStatus.TrainerNotEntitled, null);
        }

        // This invite already holds one of the seats it's being counted against,
        // so compare against the limit exclusive of itself.
        var seatsUsed = await CountSeatsUsedAsync(invite.TrainerId);
        if (seatsUsed - 1 >= licence.SeatLimit)
        {
            return new AcceptInviteResult(AcceptInviteStatus.TrainerAtSeatLimit, null);
        }

        // The relationship rows first, then the targets to clear: a trainer's targets write in
        // flight commits before this reads, or sees the relationship Revoked
        // (docs/security-nutrition-target-race.md).
        await using var transaction = await _context.Database.BeginTransactionAsync();
        await NutritionTargets.LockRelationshipsAsync(_context, t =>
            t.ClientId == clientId && t.Status == TrainerClientStatus.Active);

        // One active trainer per client — revoke any existing relationship.
        var existing = await _context.TrainerClients
            .Where(t => t.ClientId == clientId && t.Status == TrainerClientStatus.Active)
            .ToListAsync();
        existing.ForEach(t => t.Status = TrainerClientStatus.Revoked);
        // Targets the previous trainer set go with them: the client's goal is their own again
        // until the new trainer sets one. See docs/trainer-nutrition-targets.md.
        await NutritionTargets.ClearWhereAsync(_context, s =>
            s.UserId == clientId && s.TrainerTargetsSetById != invite.TrainerId);

        invite.ClientId = clientId;
        invite.Status = TrainerClientStatus.Active;
        invite.AcceptedAt = DateTime.UtcNow;
        invite.SharingConsentVersion = sharingConsentVersion;
        await _context.SaveChangesAsync();
        await transaction.CommitAsync();
        return new AcceptInviteResult(AcceptInviteStatus.Ok, invite);
    }

    /// <summary>Withdraws an unredeemed invite, freeing its seat. Only the trainer
    /// who issued it may do this.</summary>
    public async Task<bool> RevokeInviteAsync(Guid inviteId, Guid trainerId)
    {
        var invite = await _context.TrainerClients.FirstOrDefaultAsync(t =>
            t.Id == inviteId &&
            t.TrainerId == trainerId &&
            t.Status == TrainerClientStatus.Pending);
        if (invite == null) return false;

        invite.Status = TrainerClientStatus.Revoked;
        await _context.SaveChangesAsync();
        return true;
    }

    /// <summary>Returns the trainer's outstanding, still-redeemable invites.</summary>
    public async Task<List<TrainerClient>> GetPendingInvitesAsync(Guid trainerId) =>
        await _context.TrainerClients
            .Where(t =>
                t.TrainerId == trainerId &&
                t.Status == TrainerClientStatus.Pending &&
                t.ExpiresAt > DateTime.UtcNow)
            .OrderByDescending(t => t.CreatedAt)
            .ToListAsync();

    /// <summary>Returns the trainer's active clients.</summary>
    public async Task<List<TrainerClient>> GetClientsAsync(Guid trainerId) =>
        await _context.TrainerClients
            .AsNoTracking()
            .Include(t => t.Client)
            .Where(t => t.TrainerId == trainerId && t.Status == TrainerClientStatus.Active)
            .ToListAsync();

    /// <summary>Returns the client's active trainer relationship, if any.</summary>
    public async Task<TrainerClient?> GetActiveRelationshipForClientAsync(Guid clientId) =>
        await _context.TrainerClients
            .Include(t => t.Trainer)
            .FirstOrDefaultAsync(t => t.ClientId == clientId && t.Status == TrainerClientStatus.Active);

    /// <summary>Checks whether an active trainer-client relationship exists between the two.</summary>
    public async Task<bool> IsActiveTrainerOfAsync(Guid trainerId, Guid clientId)
    {
        return await _context.TrainerClients.AnyAsync(t => t.TrainerId == trainerId && t.ClientId == clientId && t.Status == TrainerClientStatus.Active);
    }

    /// <inheritdoc/>
    public async Task<List<(Guid TrainerId, Guid ClientId)>> GetActivePairsAsync(Guid userId, IReadOnlyCollection<Guid> otherPartyIds)
    {
        var others = otherPartyIds.ToList();
        var pairs = await _context.TrainerClients
            .Where(t => t.Status == TrainerClientStatus.Active && t.ClientId != null &&
                ((t.TrainerId == userId && others.Contains(t.ClientId.Value)) ||
                 (t.ClientId == userId && others.Contains(t.TrainerId))))
            .Select(t => new { t.TrainerId, ClientId = t.ClientId!.Value })
            .ToListAsync();
        return [.. pairs.Select(p => (p.TrainerId, p.ClientId))];
    }

    public async Task<TrainerClient?> GetActiveRelationshipAsync(Guid trainerId, Guid clientId)
    {
        return await _context.TrainerClients.FirstOrDefaultAsync(t => t.TrainerId == trainerId && t.ClientId == clientId && t.Status == TrainerClientStatus.Active);

    }

    /// <summary>Revokes a relationship. Only the trainer or client in that relationship
    /// may do this; returns null if the relationship doesn't exist or the requester
    /// isn't a party to it.</summary>
    public async Task<TrainerClient?> RemoveRelationshipAsync(Guid relationshipId, Guid requestingUserId)
    {
        // The row first, then the targets to clear: a trainer's targets write in flight
        // commits before this reads, or sees the relationship Revoked
        // (docs/security-nutrition-target-race.md).
        await using var transaction = await _context.Database.BeginTransactionAsync();
        await NutritionTargets.LockRelationshipsAsync(_context, t => t.Id == relationshipId);

        var rel = await _context.TrainerClients.FindAsync(relationshipId);
        if (rel == null) return null;
        if (rel.TrainerId != requestingUserId && rel.ClientId != requestingUserId) return null;

        if (rel.Status == TrainerClientStatus.Active && rel.ClientId is { } clientId)
        {
            // The trainer's targets stop applying the moment they stop being the trainer, in
            // the same save, so the client is never left locked to someone who can no longer
            // see them.
            await NutritionTargets.ClearWhereAsync(_context, s =>
                s.UserId == clientId && s.TrainerTargetsSetById == rel.TrainerId);
        }
        rel.Status = TrainerClientStatus.Revoked;
        await _context.SaveChangesAsync();
        await transaction.CommitAsync();
        return rel;
    }

    // 12 hex chars from a CSPRNG (48 bits of entropy) — long enough that
    // combined with rate limiting and the 7-day expiry, brute-forcing a
    // pending invite is infeasible. e.g. "A3F2B891C7E4"
    private static string GenerateCode() =>
        Convert.ToHexString(RandomNumberGenerator.GetBytes(6));

    /// <inheritdoc/>
    public async Task<TrainerClient?> SetCheckInSettingsAsync(Guid trainerId, Guid clientId, int? day, string macro)
    {
        var relationship = await GetActiveRelationshipAsync(trainerId, clientId);
        if (relationship is null) return null;
        relationship.CheckInDay = day;
        relationship.CheckInMacro = macro;
        await _context.SaveChangesAsync();
        return relationship;
    }
}
