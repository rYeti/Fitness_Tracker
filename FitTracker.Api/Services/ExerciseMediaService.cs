using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Services;

/// <summary>
/// Trainer demonstration videos. The bytes are in the attachment bucket, in plaintext, under
/// <c>exercise-media/</c>; what protects them is the check this class makes before any URL is
/// minted. See docs/exercise-demo-videos.md for the rules each method here is held to.
/// </summary>
public class ExerciseMediaService(
    IChatAttachmentStore store,
    IExerciseMediaRepository repo,
    IExerciseRepository exercises,
    ITrainerLicenceRepository licences,
    ITrainerClientRepository trainerClients,
    IConfiguration configuration,
    ILogger<ExerciseMediaService> logger) : IExerciseMediaService
{
    /// <summary>The containers a demo may be. MOV is what an iPhone records; both are accepted.
    /// The codec is not checked by the server — the trainer's own preview is the check.</summary>
    public static readonly IReadOnlyList<string> AllowedContentTypes = ["video/mp4", "video/quicktime"];

    public const int MaxCuesLength = 500;

    /// A recorder stopped by the app's 30 s camera cap overshoots it by a few frames;
    /// the client allows the same (`durationLeewayMs`).
    public const int DurationLeewayMs = 500;

    private readonly IChatAttachmentStore _store = store;
    private readonly IExerciseMediaRepository _repo = repo;
    private readonly IExerciseRepository _exercises = exercises;
    private readonly ITrainerLicenceRepository _licences = licences;
    private readonly ITrainerClientRepository _trainerClients = trainerClients;
    private readonly IConfiguration _configuration = configuration;
    private readonly ILogger<ExerciseMediaService> _logger = logger;

    // 30 seconds and 40 MB: a demo is two or three reps, 1080p30 H.264 is about 30 MB per 30 s,
    // and a client downloads it, possibly on mobile data.
    private long MaxBytes => _configuration.GetValue("ExerciseMedia:MaxBytes", 40L * 1024 * 1024);
    private int MaxDurationSeconds => _configuration.GetValue("ExerciseMedia:MaxDurationSeconds", 30);
    private int UploadUrlSeconds => _configuration.GetValue("ExerciseMedia:UploadUrlSeconds", 600);
    private int DownloadUrlSeconds => _configuration.GetValue("ExerciseMedia:DownloadUrlSeconds", 900);

    /// <inheritdoc/>
    public ExerciseMediaCapabilitiesDto GetCapabilities() =>
        new(_store.IsConfigured, MaxBytes, MaxDurationSeconds, AllowedContentTypes);

    /// <summary>Null when the caller may write; otherwise the reason they may not. The same check
    /// guards every write, because "paid and current" has one definition:
    /// <see cref="TrainerLicence.GrantsPro"/>.</summary>
    private async Task<ExerciseMediaOutcome?> CheckMayWriteAsync(Guid trainerId)
    {
        var licence = await _licences.GetByTrainerAsync(trainerId);
        if (licence == null) return ExerciseMediaOutcome.NotATrainer;
        if (licence.GrantsPro) return null;
        // Not paid-and-current. Free is "this plan has no demo videos"; any other tier is
        // a paid plan that has lapsed, which is read-only rather than refused.
        return licence.Tier == LicenceTier.Free
            ? ExerciseMediaOutcome.PaidPlanRequired
            : ExerciseMediaOutcome.Lapsed;
    }

    /// <inheritdoc/>
    public async Task<ExerciseMediaResult<MintExerciseMediaResponseDto>> MintAsync(
        Guid trainerId, MintExerciseMediaRequestDto request)
    {
        // First, for the reason ChatAttachmentService.MintUploadAsync checks it first: the
        // disabled store throws from every method that makes a URL.
        if (!_store.IsConfigured) return Fail(ExerciseMediaOutcome.Disabled);

        if (await CheckMayWriteAsync(trainerId) is { } refused) return Fail(refused);

        if (request.Id == Guid.Empty || request.ExerciseId == Guid.Empty || request.Width <= 0 || request.Height <= 0)
            return Fail(ExerciseMediaOutcome.InvalidRequest);
        if (!AllowedContentTypes.Contains(request.ContentType))
            return Fail(ExerciseMediaOutcome.UnsupportedType);
        if (request.ByteLength <= 0 || request.ByteLength > MaxBytes)
            return Fail(ExerciseMediaOutcome.TooLarge);
        if (request.DurationMs <= 0 || request.DurationMs > MaxDurationSeconds * 1000L + DurationLeewayMs)
            return Fail(ExerciseMediaOutcome.TooLong);
        var cues = NormaliseCues(request.Cues, out var cuesOk);
        if (!cuesOk) return Fail(ExerciseMediaOutcome.InvalidCues);

        // The exercise must be a built-in or the caller's own. Anyone else's private exercise is
        // answered exactly as an id that does not exist.
        var owner = await _exercises.GetOwnerAsync(request.ExerciseId);
        if (owner == null || (owner != Guid.Empty && owner != trainerId))
            return Fail(ExerciseMediaOutcome.NotFound);

        var (row, state) = await _repo.MintOrGetAsync(new TrainerExerciseMedia
        {
            Id = request.Id,
            TrainerId = trainerId,
            ExerciseId = request.ExerciseId,
            // Server-derived. A client-chosen key is a path traversal and a cross-tenant
            // overwrite in one field.
            ObjectKey = $"exercise-media/{trainerId:N}/{request.Id:N}",
            ContentType = request.ContentType,
            ByteLength = request.ByteLength,
            DurationMs = request.DurationMs,
            Width = request.Width,
            Height = request.Height,
            Cues = cues,
        });

        switch (state)
        {
            case ExerciseMediaMintState.IdBelongsElsewhere: return Fail(ExerciseMediaOutcome.IdInUse);
            case ExerciseMediaMintState.AlreadyConfirmed: return Fail(ExerciseMediaOutcome.AlreadyConfirmed);
        }

        var ttl = TimeSpan.FromSeconds(UploadUrlSeconds);
        var url = _store.CreateUploadUrl(row!.ObjectKey, ttl, row.ContentType);
        return ExerciseMediaResult<MintExerciseMediaResponseDto>.Ok(
            new MintExerciseMediaResponseDto(url, DateTime.UtcNow.Add(ttl), row.ContentType));
    }

    /// <inheritdoc/>
    public async Task<ExerciseMediaResult<ExerciseMediaDto>> ConfirmAsync(Guid trainerId, Guid id)
    {
        if (!_store.IsConfigured) return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.Disabled);
        if (await CheckMayWriteAsync(trainerId) is { } refused) return Fail<ExerciseMediaDto>(refused);

        var row = await _repo.FindOwnedAsync(id, trainerId);
        if (row == null) return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.NotFound);

        // A confirm whose answer was lost is retried; it must not fail for having worked.
        if (row.ConfirmedAt != null) return ExerciseMediaResult<ExerciseMediaDto>.Ok(ToDto(row));

        var length = await _store.GetObjectLengthAsync(row.ObjectKey);
        if (length == null || length < row.ByteLength)
            return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.UploadMissing);

        if (length > row.ByteLength)
        {
            // A presigned PUT cannot enforce a size, so this is where an oversized upload is
            // caught (docs/chat-attachments.md §9). It never becomes the live video.
            _logger.LogWarning(
                "Exercise media {MediaId} real size {Real} exceeds its declared {Declared}; deleting.",
                id, length, row.ByteLength);
            await DeleteBlobsAsync([row.ObjectKey]);
            await _repo.DeleteAsync(row);
            return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.UploadRejected);
        }

        IReadOnlyList<string> replacedKeys;
        try
        {
            replacedKeys = await _repo.ConfirmAsync(row);
        }
        catch (DbUpdateException ex)
        {
            _logger.LogWarning(ex, "Confirming exercise media {MediaId} lost a race with another confirm.", id);
            return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.Conflict);
        }

        // After the commit: if this fails, the row is already gone, so the weekly reconciliation
        // finds the blob and the client never saw a gap.
        await DeleteBlobsAsync(replacedKeys);
        return ExerciseMediaResult<ExerciseMediaDto>.Ok(ToDto(row));
    }

    /// <inheritdoc/>
    public async Task<ExerciseMediaResult<ExerciseMediaDto>> SetCuesAsync(Guid trainerId, Guid id, string? cues)
    {
        if (await CheckMayWriteAsync(trainerId) is { } refused) return Fail<ExerciseMediaDto>(refused);

        var normalised = NormaliseCues(cues, out var ok);
        if (!ok) return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.InvalidCues);

        var row = await _repo.FindOwnedAsync(id, trainerId);
        if (row == null) return Fail<ExerciseMediaDto>(ExerciseMediaOutcome.NotFound);

        row.Cues = normalised;
        row.UpdatedAt = DateTime.UtcNow;
        await _repo.SaveAsync();
        return ExerciseMediaResult<ExerciseMediaDto>.Ok(ToDto(row));
    }

    /// <inheritdoc/>
    public async Task<ExerciseMediaResult<bool>> DeleteAsync(Guid trainerId, Guid id)
    {
        // A lapsed trainer is read-only, delete included: nothing is ever removed for them.
        if (await CheckMayWriteAsync(trainerId) is { } refused) return Fail<bool>(refused);

        var row = await _repo.FindOwnedAsync(id, trainerId);
        if (row == null) return Fail<bool>(ExerciseMediaOutcome.NotFound);

        await _repo.DeleteAsync(row);
        await DeleteBlobsAsync([row.ObjectKey]);
        return ExerciseMediaResult<bool>.Ok(true);
    }

    /// <inheritdoc/>
    public async Task<IReadOnlyList<ExerciseMediaDto>> GetMineAsync(Guid trainerId) =>
        [.. (await _repo.ListConfirmedAsync(trainerId)).Select(ToDto)];

    /// <inheritdoc/>
    public async Task<ExerciseMediaResult<ExerciseMediaUrlDto>> GetUrlAsync(Guid callerId, Guid id)
    {
        if (!_store.IsConfigured) return Fail<ExerciseMediaUrlDto>(ExerciseMediaOutcome.Disabled);

        var row = await _repo.FindAsync(id);
        if (row == null) return Fail<ExerciseMediaUrlDto>(ExerciseMediaOutcome.NotFound);

        // The owner may fetch their own, including an upload not yet confirmed (to preview it).
        // A client may fetch only a confirmed video, and only through a relationship that is
        // Active *now*: nothing is cached, so removing a client takes effect on their next ask.
        var allowed = row.TrainerId == callerId
            || (row.ConfirmedAt != null && await _trainerClients.IsActiveTrainerOfAsync(row.TrainerId, callerId));

        // Not 403. A 403 says "this exists, it just is not yours".
        if (!allowed) return Fail<ExerciseMediaUrlDto>(ExerciseMediaOutcome.NotFound);

        // The PUT URL minted for this key outlives the confirm by up to UploadUrlSeconds, and a
        // second PUT through it replaces the object confirm measured. So the length is read again
        // before every URL, as chat's download does (docs/security-upload-paths.md): an object past
        // what was declared is never served, and is deleted with its row, as confirm would have.
        if (await _store.GetObjectLengthAsync(row.ObjectKey) > row.ByteLength)
        {
            _logger.LogWarning(
                "Exercise media {MediaId} was overwritten past its declared {Declared} bytes; deleting.", id, row.ByteLength);
            await _repo.DeleteAsync(row);
            await DeleteBlobsAsync([row.ObjectKey]);
            return Fail<ExerciseMediaUrlDto>(ExerciseMediaOutcome.NotFound);
        }

        var ttl = TimeSpan.FromSeconds(DownloadUrlSeconds);
        var url = _store.CreateDownloadUrl(row.ObjectKey, ttl);
        return ExerciseMediaResult<ExerciseMediaUrlDto>.Ok(new ExerciseMediaUrlDto(url, DateTime.UtcNow.Add(ttl)));
    }

    /// <inheritdoc/>
    public async Task<IReadOnlyList<ClientExerciseMediaDto>> GetForClientAsync(Guid clientId)
    {
        // The relationship is read from the server, never named by the caller.
        var relationship = await _trainerClients.GetActiveRelationshipForClientAsync(clientId);
        if (relationship == null) return [];
        return await _repo.GetForClientAsync(relationship.TrainerId, clientId);
    }

    /// <inheritdoc/>
    public async Task DeleteForExerciseAsync(Guid trainerId, Guid exerciseId)
    {
        var keys = await _repo.DeleteForExerciseAsync(trainerId, exerciseId);
        await DeleteBlobsAsync(keys);
    }

    /// <summary>Best effort and never fatal: the rows are the source of truth and are already
    /// gone, so a blob that survives is only what the weekly reconciliation exists to collect.</summary>
    private async Task DeleteBlobsAsync(IReadOnlyList<string> keys)
    {
        if (keys.Count == 0 || !_store.IsConfigured) return;
        try
        {
            await _store.DeleteManyAsync(keys);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Could not delete {Count} exercise media object(s); reconciliation will collect them.", keys.Count);
        }
    }

    private static string? NormaliseCues(string? cues, out bool ok)
    {
        var trimmed = string.IsNullOrWhiteSpace(cues) ? null : cues.Trim();
        // Code points, as Postgres counts the varchar(500): an emoji is two UTF-16 units, one character.
        ok = trimmed == null || trimmed.EnumerateRunes().Count() <= MaxCuesLength;
        return trimmed;
    }

    private static ExerciseMediaDto ToDto(TrainerExerciseMedia m) =>
        new(m.Id, m.ExerciseId, m.ContentType, m.ByteLength, m.DurationMs, m.Width, m.Height, m.Cues, m.UpdatedAt);

    private static ExerciseMediaResult<MintExerciseMediaResponseDto> Fail(ExerciseMediaOutcome outcome) =>
        ExerciseMediaResult<MintExerciseMediaResponseDto>.Fail(outcome);

    private static ExerciseMediaResult<T> Fail<T>(ExerciseMediaOutcome outcome) =>
        ExerciseMediaResult<T>.Fail(outcome);
}
