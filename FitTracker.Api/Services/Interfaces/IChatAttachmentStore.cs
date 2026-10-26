namespace FitTracker.Api.Services.Interfaces;

/// <summary>
/// The attachment blob store, kept behind an interface for the same reason
/// <see cref="IPushSender"/> is (docs/chat-architecture.md §8): this is the
/// boundary where an external service enters the system, and everything unsafe
/// or unreliable about it stays on this side of it.
/// </summary>
/// <remarks>
/// Every object this store ever holds is ciphertext — a per-attachment key that
/// never reaches this server. See docs/chat-encryption.md and
/// docs/chat-attachments.md.
/// </remarks>
public interface IChatAttachmentStore
{
    /// <summary>Whether a real store is actually configured. False makes the
    /// attachment feature invisible rather than broken — the same posture
    /// <see cref="IPushSender.IsConfigured"/> already established for push.</summary>
    bool IsConfigured { get; }

    /// <summary>
    /// A presigned URL the caller may PUT the ciphertext to, directly, with no
    /// further involvement from this API.
    /// </summary>
    /// <remarks>
    /// **Synchronous, deliberately.** Presigning is an offline SigV4
    /// computation — no request leaves this process to produce one. A
    /// <c>Task</c>-returning signature here would invite exactly the mistake
    /// docs/chat-architecture.md §18 already paid for once: something slow or
    /// third-party sitting in front of a path that has to stay fast. If this
    /// method is ever made <c>async</c>, that is a sign the implementation
    /// underneath it has stopped being a local computation.
    /// </remarks>
    /// <param name="contentType">
    /// When given, bound into the signature: the caller must PUT with exactly this
    /// <c>Content-Type</c> and the stored object carries it. Chat passes null, because
    /// its objects are ciphertext and every one is <c>application/octet-stream</c>; trainer demo
    /// videos pass the real type so a browser will play what it downloads
    /// (docs/exercise-demo-videos.md).
    /// </param>
    Uri CreateUploadUrl(string objectKey, TimeSpan ttl, string? contentType = null);

    /// <summary>A presigned URL the caller may GET the ciphertext from. Synchronous for the same reason as <see cref="CreateUploadUrl"/>.</summary>
    Uri CreateDownloadUrl(string objectKey, TimeSpan ttl);

    /// <summary>The object's real length, or null if it does not exist. Used
    /// to catch an upload that exceeded what was declared at mint time — a
    /// presigned PUT cannot enforce a byte cap itself, only a POST policy can,
    /// and this store never issues one. See docs/chat-attachments.md.</summary>
    Task<long?> GetObjectLengthAsync(string objectKey, CancellationToken cancellationToken = default);

    /// <summary>Deletes objects. A no-op for any key that does not exist —
    /// callers (the reaper, retention sweeps) delete opportunistically and
    /// should never have to check existence first.</summary>
    Task DeleteManyAsync(IReadOnlyList<string> objectKeys, CancellationToken cancellationToken = default);

    /// <summary>Every object under a prefix, with its real length and when it was last written.
    /// Used by the weekly bucket reconciliation (the one thing that catches an object orphaned by a
    /// cascade delete, or overwritten past its cap through a still-valid PUT URL) and by account
    /// deletion. Not a hot path. The listing carries length and age at no extra cost, which is what
    /// lets the reconciliation judge an object it has no row for (docs/security-upload-paths.md).</summary>
    Task<IReadOnlyList<StoredObject>> ListObjectsAsync(string prefix, CancellationToken cancellationToken = default);
}

/// <summary>One object as a bucket listing reports it. <paramref name="LastModified"/> is UTC.</summary>
public record StoredObject(string Key, long Length, DateTime LastModified);
