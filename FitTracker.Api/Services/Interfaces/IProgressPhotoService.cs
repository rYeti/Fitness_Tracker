using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>What a progress photo call came to, for the controller to map to a status.</summary>
public enum ProgressPhotoOutcome
{
    Ok,
    /// <summary>No attachment store is configured on this deployment (503).</summary>
    Disabled,
    /// <summary>The id names a photo of someone else's (409).</summary>
    IdBelongsElsewhere,
    /// <summary>One of the two objects is not in the store (400).</summary>
    NotUploaded,
    /// <summary>An uploaded object is over the image cap; it has been deleted (400).</summary>
    TooLarge,
    /// <summary><c>takenAt</c> is in the far future or before 2000 (400).</summary>
    InvalidTakenAt,
    /// <summary>No such photo of the caller's (404).</summary>
    NotFound,
    /// <summary>The id names a photo the caller has already recorded: its objects were checked at
    /// the create and get no new upload URL (409). The app goes straight to the create.</summary>
    AlreadyRecorded,
}

/// <summary>An outcome and, when it is <see cref="ProgressPhotoOutcome.Ok"/>, the answer.</summary>
public record ProgressPhotoResult<T>(ProgressPhotoOutcome Outcome, T? Value = default);

/// <summary>Business-logic contract for progress photos. Docs: docs/trainer-progress-photos.md.</summary>
public interface IProgressPhotoService
{
    /// <summary>Presigned PUT URLs for a photo id the caller minted.</summary>
    Task<ProgressPhotoResult<ProgressPhotoUploadUrlsDto>> MintUploadAsync(Guid userId, Guid photoId);

    /// <summary>Records a photo once both its objects are in the store and within the cap. A repeat
    /// of the request's id answers with the row it made.</summary>
    Task<ProgressPhotoResult<ProgressPhotoDto>> CreateAsync(Guid userId, ProgressPhotoCreateRequestDto request);

    /// <summary>The user's newest photos with download URLs.</summary>
    Task<ProgressPhotosDto> ListAsync(Guid userId);

    /// <summary>The client's photos for their Active trainer; null when the caller is not that.</summary>
    Task<ProgressPhotosDto?> ListForTrainerAsync(Guid trainerId, Guid clientId);

    /// <summary>Deletes both objects, then the row.</summary>
    Task<ProgressPhotoOutcome> DeleteAsync(Guid userId, Guid photoId);

    /// <summary>Deletes every object under the user's prefix. Never throws: see the remarks on the
    /// implementation.</summary>
    Task DeleteAllAsync(Guid userId);
}
