using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>What a profile picture call came to, for the controller to map to a status.</summary>
public enum AvatarOutcome
{
    Ok,
    /// <summary>No attachment store is configured on this deployment (503).</summary>
    Disabled,
    /// <summary>The picture is not in the store (400).</summary>
    NotUploaded,
    /// <summary>The uploaded picture is over the cap; it has been deleted (400).</summary>
    TooLarge,
}

/// <summary>Profile pictures. Docs: docs/profile-pictures.md.</summary>
public interface IAvatarService
{
    /// <summary>A presigned PUT URL for a picture id the caller minted; null when there is no store.</summary>
    AvatarUploadUrlDto? MintUpload(Guid userId, Guid avatarId);

    /// <summary>Makes an uploaded picture the caller's current one, once it is in the store and
    /// within the cap, and deletes whatever else is under their prefix.</summary>
    Task<AvatarOutcome> SetAsync(Guid userId, Guid avatarId);

    /// <summary>Removes the caller's picture: the column first, then the objects.</summary>
    Task<AvatarOutcome> RemoveAsync(Guid userId);

    /// <summary>The caller's own picture and those of the other side of each Active relationship.</summary>
    Task<AvatarsDto> ListAsync(Guid userId);
}
