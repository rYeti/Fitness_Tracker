using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>Asks for the two upload URLs of a photo the app has minted an id for.</summary>
public class ProgressPhotoUploadRequestDto
{
    /// <summary>The id the app minted; the create that follows carries the same one.</summary>
    [Required]
    public Guid PhotoId { get; set; }
}

/// <summary>Presigned PUT URLs for the full image and its thumbnail.</summary>
public record ProgressPhotoUploadUrlsDto(Uri UploadUrl, Uri ThumbUploadUrl, DateTime ExpiresAt);

/// <summary>Records a photo whose two objects have been uploaded.</summary>
public class ProgressPhotoCreateRequestDto
{
    /// <summary>The id the app minted; absent only from a client that does not mint one.</summary>
    public Guid? Id { get; set; }

    /// <summary>When the photo was taken, an instant.</summary>
    [Required]
    public DateTime TakenAt { get; set; }
}

/// <summary>One photo with short-lived download URLs for both objects.</summary>
public record ProgressPhotoDto(Guid Id, DateTime TakenAt, Uri Url, Uri ThumbUrl);

/// <summary>A user's photos, newest first. <paramref name="Enabled"/> is false when this deployment
/// has no store, which tells the app not to offer adding one. <paramref name="MaxImageBytes"/> is the
/// cap a create is checked against, so the app does not keep a second copy of the number.</summary>
public record ProgressPhotosDto(bool Enabled, long MaxImageBytes, IReadOnlyList<ProgressPhotoDto> Photos);
