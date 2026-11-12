using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>Names the picture an upload URL is asked for, or the uploaded picture to make current.</summary>
public class AvatarRequestDto
{
    /// <summary>The id the app minted for this picture.</summary>
    [Required]
    public Guid AvatarId { get; set; }
}

/// <summary>A presigned PUT URL for a profile picture.</summary>
public record AvatarUploadUrlDto(Uri UploadUrl, DateTime ExpiresAt);

/// <summary>One person's picture: whose it is, which picture (the id a device caches by), and a
/// short-lived download URL.</summary>
public record AvatarDto(Guid UserId, Guid AvatarId, Uri Url);

/// <summary>The pictures the caller may see: their own, and those of the other side of each Active
/// trainer relationship. <paramref name="Me"/> is the caller's id, because the app keeps none of
/// its own. <paramref name="Enabled"/> is false when this deployment has no store, which tells the
/// app not to offer setting one; <paramref name="MaxBytes"/> is the cap a picture is checked against.</summary>
public record AvatarsDto(bool Enabled, long MaxBytes, Guid Me, IReadOnlyList<AvatarDto> People);
