namespace FitTracker.Api.Models;

/// <summary>
/// A progress photo's row. The bytes are in the attachment store under
/// <c>progress/{UserId:N}/{Id:N}</c> and <c>…_t</c> (the thumbnail), never here.
/// Docs: docs/trainer-progress-photos.md.
/// </summary>
/// <remarks>
/// Deliberately <b>not</b> an <see cref="ISyncRoot"/>: the device does not keep a copy, so there is
/// no changes feed, tombstone or data area to maintain. Both clients read the list from the API.
/// The cascade on <see cref="User"/> removes this row when an account is deleted and knows nothing
/// of the blobs, which <c>ProgressPhotoService.DeleteAllAsync</c> removes by prefix first.
/// </remarks>
public class ProgressPhoto
{
    /// <summary>Minted by the app before it uploads, so a retried create finds its row.</summary>
    public Guid Id { get; set; }

    /// <summary>The user the photo belongs to.</summary>
    public Guid UserId { get; set; }

    /// <summary>When the photo was taken, an instant in UTC.</summary>
    public DateTime TakenAt { get; set; }

    /// <summary>When the row was created, in UTC.</summary>
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>The owning user.</summary>
    public User User { get; set; } = null!;
}
