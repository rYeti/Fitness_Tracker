namespace FitTracker.Api.Models;

/// <summary>
/// One trainer's demonstration video for one exercise — metadata only; the bytes live in the
/// attachment bucket under <see cref="ObjectKey"/>. See docs/exercise-demo-videos.md.
/// </summary>
/// <remarks>
/// <para>
/// Scoped to the trainer, never stored on <see cref="Exercise"/>: a built-in exercise is one
/// shared row, so a column there would be every trainer's video at once. The pair
/// (<see cref="TrainerId"/>, <see cref="ExerciseId"/>) is the identity, and at most one
/// <em>confirmed</em> row exists per pair (the filtered unique index in
/// <c>AppDbContext</c>). A replacement is a second row that stays unconfirmed until its bytes
/// are verified, and only then takes the first one's place — so a client never sees a gap and
/// a half-finished upload never replaces a good video.
/// </para>
/// <para>
/// A client reads this through their trainer, never by id alone: whoever asks must be the
/// owner or the owner's Active client, and every other case is answered "not found".
/// </para>
/// </remarks>
public class TrainerExerciseMedia
{
    /// <summary>Client-minted, for the reason <see cref="ChatAttachment.Id"/> is: a retried mint
    /// whose first answer was lost must land on the same row, not leave an orphaned blob.</summary>
    public Guid Id { get; set; }

    /// <summary>The owning trainer. Deleting the account deletes the rows by cascade; the blobs
    /// are deleted by the code that reads their keys first (a cascade can't reach a bucket).</summary>
    public Guid TrainerId { get; set; }
    public User Trainer { get; set; } = null!;

    /// <summary>A built-in exercise, or one of this trainer's own. <b>No foreign key</b>, like
    /// <c>WorkoutExercise.ExerciseId</c> and <see cref="Exercise.SourceExerciseId"/>: exercises can
    /// be seeded outside EF, and a trainer's own exercise being deleted is handled by the code
    /// that deletes it, not by the schema.</summary>
    public Guid ExerciseId { get; set; }

    /// <summary>Server-derived — <c>exercise-media/{trainerId:N}/{id:N}</c> — and never taken from
    /// a request. A client-chosen key is a path traversal and a cross-tenant overwrite in one field.</summary>
    public string ObjectKey { get; set; } = string.Empty;

    /// <summary><c>video/mp4</c> or <c>video/quicktime</c>. Bound into the presigned upload so the
    /// stored object carries it and a browser will play what it downloads.</summary>
    public string ContentType { get; set; } = string.Empty;

    /// <summary>The length the client declared at mint time. Verified against the stored object
    /// when the upload is confirmed — a presigned PUT cannot enforce a cap itself
    /// (docs/chat-attachments.md §9).</summary>
    public long ByteLength { get; set; }

    /// <summary>Declared by the client from its own preview player; the server does not open the
    /// file. Enforced by the client, and stated as a gap in the doc, not hidden.</summary>
    public int DurationMs { get; set; }

    public int Width { get; set; }

    public int Height { get; set; }

    /// <summary>Short coaching cues shown under the video, at most 500 characters.</summary>
    public string? Cues { get; set; }

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>Null while the upload is pending. Only a confirmed row is ever served to anyone
    /// but its owner, and only a confirmed row can be the one live video for its pair.</summary>
    public DateTime? ConfirmedAt { get; set; }
}
