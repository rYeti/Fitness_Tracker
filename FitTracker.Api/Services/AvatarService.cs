using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Services.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="IAvatarService"/>.</summary>
/// <remarks>
/// Uses <see cref="IChatAttachmentStore"/> under an <c>avatar/</c> prefix of its own. Never
/// <c>chat/</c>: the bucket's lifecycle rule and the weekly reaper both work on that prefix
/// (docs/trainer-progress-photos.md §3). The list is the whole access rule: a download URL is
/// minted only for the caller and for the other side of an Active relationship.
/// </remarks>
public class AvatarService(
    IChatAttachmentStore store,
    AppDbContext db,
    IConfiguration configuration,
    ILogger<AvatarService> logger) : IAvatarService
{
    private readonly IChatAttachmentStore _store = store;
    private readonly AppDbContext _db = db;
    private readonly IConfiguration _configuration = configuration;
    private readonly ILogger<AvatarService> _logger = logger;

    // A 256 px JPEG is tens of KB, and a roster loads one per client: the thumbnail cap, not the image cap.
    private long MaxBytes => _configuration.GetValue("Attachments:MaxThumbnailBytes", 256L * 1024);
    private int UploadUrlSeconds => _configuration.GetValue("Attachments:UploadUrlSeconds", 600);
    private int DownloadUrlSeconds => _configuration.GetValue("Attachments:DownloadUrlSeconds", 900);

    /// <summary>Every picture of one user's lives under this prefix; account deletion lists it.</summary>
    public static string UserPrefix(Guid userId) => $"avatar/{userId:N}/";

    /// <summary>A picture's key. Built from the caller's id, never from anything in a request.</summary>
    public static string Key(Guid userId, Guid avatarId) => $"{UserPrefix(userId)}{avatarId:N}";

    /// <inheritdoc/>
    public AvatarUploadUrlDto? MintUpload(Guid userId, Guid avatarId)
    {
        if (!_store.IsConfigured) return null;
        var ttl = TimeSpan.FromSeconds(UploadUrlSeconds);
        return new(_store.CreateUploadUrl(Key(userId, avatarId), ttl), DateTime.UtcNow.Add(ttl));
    }

    /// <inheritdoc/>
    public async Task<AvatarOutcome> SetAsync(Guid userId, Guid avatarId)
    {
        if (!_store.IsConfigured) return AvatarOutcome.Disabled;

        // A presigned PUT cannot enforce a size, so the cap is checked on the object as it is,
        // before anything points at it. docs/trainer-progress-photos.md §4.
        var key = Key(userId, avatarId);
        var length = await _store.GetObjectLengthAsync(key);
        if (length == null) return AvatarOutcome.NotUploaded;
        if (length > MaxBytes)
        {
            _logger.LogWarning("Profile picture {AvatarId} is over the cap ({Length} bytes); deleting.", avatarId, length);
            await _store.DeleteManyAsync([key]);
            return AvatarOutcome.TooLarge;
        }

        await _db.Users.Where(u => u.Id == userId)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.AvatarId, avatarId));

        // The picture this one replaces, and any upload that was never made current. After the
        // save, so a failure here leaves a stale object and never a user pointing at nothing.
        await DeleteAllAsync(_store, userId, _logger, keep: key);
        return AvatarOutcome.Ok;
    }

    /// <inheritdoc/>
    public async Task<AvatarOutcome> RemoveAsync(Guid userId)
    {
        if (!_store.IsConfigured) return AvatarOutcome.Disabled;
        await _db.Users.Where(u => u.Id == userId)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.AvatarId, (Guid?)null));
        await DeleteAllAsync(_store, userId, _logger);
        return AvatarOutcome.Ok;
    }

    /// <inheritdoc/>
    public async Task<AvatarsDto> ListAsync(Guid userId)
    {
        // Presigning is offline, so a disabled store is answered before anything asks it to.
        if (!_store.IsConfigured) return new(false, MaxBytes, userId, []);

        var others = _db.TrainerClients
            .Where(t => t.Status == TrainerClientStatus.Active && (t.TrainerId == userId || t.ClientId == userId))
            .Select(t => t.TrainerId == userId ? t.ClientId : t.TrainerId);
        var people = await _db.Users.AsNoTracking()
            .Where(u => u.AvatarId != null && (u.Id == userId || others.Contains(u.Id)))
            .Select(u => new { u.Id, AvatarId = u.AvatarId!.Value })
            .ToListAsync();

        var ttl = TimeSpan.FromSeconds(DownloadUrlSeconds);
        return new(true, MaxBytes, userId,
            [.. people.Select(p => new AvatarDto(p.Id, p.AvatarId, _store.CreateDownloadUrl(Key(p.Id, p.AvatarId), ttl)))]);
    }

    /// <summary>Deletes every object under the user's prefix but <paramref name="keep"/>. Never throws.</summary>
    /// <remarks>
    /// shortcut: a store that is down when a picture is replaced or an account is deleted is logged
    /// and skipped, so the objects stay under the prefix until the user's next change of picture (or,
    /// for a deleted account, for good); upgrade to a prefix sweep if the log line is ever seen.
    /// Blocking instead would let a bucket outage keep an account alive against its owner's wish.
    /// </remarks>
    public static async Task DeleteAllAsync(IChatAttachmentStore store, Guid userId, ILogger logger, string? keep = null)
    {
        if (!store.IsConfigured) return;
        try
        {
            var keys = (await store.ListKeysAsync(UserPrefix(userId))).Where(k => k != keep).ToList();
            if (keys.Count > 0) await store.DeleteManyAsync(keys);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Could not delete profile pictures under {Prefix}; they remain there.", UserPrefix(userId));
        }
    }
}
