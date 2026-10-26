using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="IProgressPhotoService"/>.</summary>
/// <remarks>
/// Uses <see cref="IChatAttachmentStore"/> as it is, under a <c>progress/</c> prefix of its own. Never
/// <c>chat/</c>: the bucket's lifecycle rule and the weekly reaper both work on that prefix, and a
/// photo under it would be deleted at 45 days or swept as an object with no chat row.
/// </remarks>
public class ProgressPhotoService(
    IChatAttachmentStore store,
    IProgressPhotoRepository repository,
    ITrainerClientService trainerClientService,
    IConfiguration configuration,
    ILogger<ProgressPhotoService> logger) : IProgressPhotoService
{
    private readonly IChatAttachmentStore _store = store;
    private readonly IProgressPhotoRepository _repository = repository;
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IConfiguration _configuration = configuration;
    private readonly ILogger<ProgressPhotoService> _logger = logger;

    /// <summary>The most photos one list answers with; a photo a week for four years.</summary>
    private const int MaxListed = 200;

    private static readonly DateTime EarliestTakenAt = new(2000, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    // The same settings the chat attachments use: one bucket, one set of caps and lifetimes.
    private long MaxImageBytes => _configuration.GetValue("Attachments:MaxImageBytes", 8L * 1024 * 1024);
    // A 480 px JPEG is tens of KB; the grid loads up to 200 of these, so a thumbnail is capped far below an image.
    private long MaxThumbnailBytes => _configuration.GetValue("Attachments:MaxThumbnailBytes", 256L * 1024);
    private int UploadUrlSeconds => _configuration.GetValue("Attachments:UploadUrlSeconds", 600);
    private int DownloadUrlSeconds => _configuration.GetValue("Attachments:DownloadUrlSeconds", 900);

    /// <summary>Every object of one user's lives under this prefix; account deletion lists it.</summary>
    public static string UserPrefix(Guid userId) => $"progress/{userId:N}/";

    /// <summary>The full image's key. Server-derived from the caller's id, never taken from a request.</summary>
    public static string FullKey(Guid userId, Guid photoId) => $"{UserPrefix(userId)}{photoId:N}";

    /// <summary>The thumbnail's key.</summary>
    public static string ThumbKey(Guid userId, Guid photoId) => FullKey(userId, photoId) + "_t";

    /// <inheritdoc/>
    public async Task<ProgressPhotoResult<ProgressPhotoUploadUrlsDto>> MintUploadAsync(Guid userId, Guid photoId)
    {
        if (!_store.IsConfigured) return new(ProgressPhotoOutcome.Disabled);

        // A recorded photo's objects were measured by its create, and that check is the cap. A
        // fresh PUT URL for them would let the owner replace either object afterwards with
        // anything at all, which their trainer's grid then loads (docs/security-upload-paths.md).
        if (await _repository.GetOwnerAsync(photoId) is { } owner)
            return new(owner == userId ? ProgressPhotoOutcome.AlreadyRecorded : ProgressPhotoOutcome.IdBelongsElsewhere);

        // An upload whose create never comes (the app is killed, a failed upload is removed, an
        // oversized one is refused) has no row; the reaper's weekly reconciliation deletes such
        // objects once they are a day old (ChatAttachmentReaper, docs/security-upload-paths.md).
        var ttl = TimeSpan.FromSeconds(UploadUrlSeconds);
        return new(ProgressPhotoOutcome.Ok, new ProgressPhotoUploadUrlsDto(
            _store.CreateUploadUrl(FullKey(userId, photoId), ttl),
            _store.CreateUploadUrl(ThumbKey(userId, photoId), ttl),
            DateTime.UtcNow.Add(ttl)));
    }

    /// <inheritdoc/>
    public async Task<ProgressPhotoResult<ProgressPhotoDto>> CreateAsync(Guid userId, ProgressPhotoCreateRequestDto request)
    {
        if (!_store.IsConfigured) return new(ProgressPhotoOutcome.Disabled);

        var takenAt = AsUtc(request.TakenAt);
        if (takenAt < EarliestTakenAt || takenAt > DateTime.UtcNow.AddDays(1))
            return new(ProgressPhotoOutcome.InvalidTakenAt);

        var photoId = ClientIds.Requested(request.Id) ?? Guid.NewGuid();

        // A presigned PUT cannot enforce a size cap, so the cap is checked here, on the objects as
        // they are, before a row exists to point at them. docs/chat-attachments.md §9.
        var fullKey = FullKey(userId, photoId);
        var thumbKey = ThumbKey(userId, photoId);
        var full = await _store.GetObjectLengthAsync(fullKey);
        var thumb = await _store.GetObjectLengthAsync(thumbKey);
        if (full == null || thumb == null) return new(ProgressPhotoOutcome.NotUploaded);
        if (full > MaxImageBytes || thumb > MaxThumbnailBytes)
        {
            _logger.LogWarning("Progress photo {PhotoId} is over the cap ({Full} and {Thumb} bytes); deleting.", photoId, full, thumb);
            await _store.DeleteManyAsync([fullKey, thumbKey]);
            return new(ProgressPhotoOutcome.TooLarge);
        }

        // An id the caller deleted is not "gone" here: deleting removed the objects, so a stale
        // retry never gets past the check above.
        var row = await ClientIds.CreateOrResolveAsync<ProgressPhoto>(
            photoId,
            userId,
            _repository.GetOwnerAsync,
            _ => Task.FromResult(false),
            id => _repository.FindAsync(id, userId),
            async id => await _repository.CreateAsync(id, userId, takenAt));
        return new(ProgressPhotoOutcome.Ok, ToDto(row!));
    }

    /// <inheritdoc/>
    public async Task<ProgressPhotosDto> ListAsync(Guid userId)
    {
        // Presigning is offline, so a disabled store is answered before anything asks it to.
        if (!_store.IsConfigured) return new ProgressPhotosDto(false, MaxImageBytes, []);

        var photos = (await _repository.GetNewestAsync(userId, MaxListed)).Select(ToDto).ToList();
        return new ProgressPhotosDto(true, MaxImageBytes, photos);
    }

    /// <inheritdoc/>
    public async Task<ProgressPhotosDto?> ListForTrainerAsync(Guid trainerId, Guid clientId) =>
        await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId) ? await ListAsync(clientId) : null;

    /// <inheritdoc/>
    public async Task<ProgressPhotoOutcome> DeleteAsync(Guid userId, Guid photoId)
    {
        if (!_store.IsConfigured) return ProgressPhotoOutcome.Disabled;

        var photo = await _repository.FindAsync(photoId, userId);
        if (photo == null) return ProgressPhotoOutcome.NotFound;

        // The blobs first: a failed delete here leaves the row, and the app can try again. Row
        // first would leave two private photos in the bucket that nothing points at any more.
        await _store.DeleteManyAsync([FullKey(userId, photoId), ThumbKey(userId, photoId)]);
        await _repository.DeleteAsync(photo);
        return ProgressPhotoOutcome.Ok;
    }

    /// <inheritdoc/>
    /// <remarks>
    /// A store that is down or unconfigured at the moment an account is deleted is logged and
    /// skipped: blocking the deletion would let a bucket outage keep someone's account alive against
    /// their wish. What it leaves is objects with no row, which the reaper's weekly reconciliation
    /// of <c>progress/</c> deletes (docs/security-upload-paths.md).
    /// </remarks>
    public async Task DeleteAllAsync(Guid userId)
    {
        if (!_store.IsConfigured) return;
        try
        {
            var objects = await _store.ListObjectsAsync(UserPrefix(userId));
            if (objects.Count > 0) await _store.DeleteManyAsync([.. objects.Select(o => o.Key)]);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Could not delete the progress photos of deleted account {UserId}; the weekly reconciliation will delete what remains under {Prefix}.", userId, UserPrefix(userId));
        }
    }

    /// <summary>The photo a key of <see cref="FullKey"/> or <see cref="ThumbKey"/>'s shape names,
    /// or false for any other key. The reaper's reconciliation reads the bucket's keys back with it.</summary>
    public static bool TryParseKey(string key, out Guid userId, out Guid photoId)
    {
        userId = photoId = Guid.Empty;
        var parts = key.Split('/');
        if (parts.Length != 3 || parts[0] != "progress") return false;
        var name = parts[2].EndsWith("_t", StringComparison.Ordinal) ? parts[2][..^2] : parts[2];
        return Guid.TryParseExact(parts[1], "N", out userId) && Guid.TryParseExact(name, "N", out photoId);
    }

    private ProgressPhotoDto ToDto(ProgressPhoto p)
    {
        var ttl = TimeSpan.FromSeconds(DownloadUrlSeconds);
        return new(p.Id, AsUtc(p.TakenAt),
            _store.CreateDownloadUrl(FullKey(p.UserId, p.Id), ttl),
            _store.CreateDownloadUrl(ThumbKey(p.UserId, p.Id), ttl));
    }

    /// <summary>An instant as UTC. A value with no zone is UTC as written, which is what the app sends
    /// (docs/chat-timestamps.md); one with an offset is converted.</summary>
    private static DateTime AsUtc(DateTime t) =>
        t.Kind == DateTimeKind.Unspecified ? DateTime.SpecifyKind(t, DateTimeKind.Utc) : t.ToUniversalTime();
}
