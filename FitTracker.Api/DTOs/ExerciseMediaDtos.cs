namespace FitTracker.Api.DTOs;

/// <summary>What a client checks before offering the feature at all, and what a trainer's
/// editor enforces before it uploads anything. See docs/exercise-demo-videos.md.</summary>
public record ExerciseMediaCapabilitiesDto(
    bool Enabled,
    long MaxBytes,
    int MaxDurationSeconds,
    IReadOnlyList<string> ContentTypes);

/// <param name="Id">Client-minted, so a retried mint lands on the same row.</param>
/// <param name="ExerciseId">A built-in exercise, or one of the caller's own.</param>
/// <param name="ByteLength">The length of the file about to be PUT.</param>
/// <param name="DurationMs">Declared from the client's own preview; the server never opens the file.</param>
public record MintExerciseMediaRequestDto(
    Guid Id,
    Guid ExerciseId,
    long ByteLength,
    string ContentType,
    int DurationMs,
    int Width,
    int Height,
    string? Cues);

/// <param name="ContentType">What the upload must be sent with: the URL's signature binds it.</param>
public record MintExerciseMediaResponseDto(Uri UploadUrl, DateTime ExpiresAt, string ContentType);

public record SetExerciseMediaCuesRequestDto(string? Cues);

/// <summary>A trainer's own video, as the trainer sees it.</summary>
public record ExerciseMediaDto(
    Guid Id,
    Guid ExerciseId,
    string ContentType,
    long ByteLength,
    int DurationMs,
    int Width,
    int Height,
    string? Cues,
    DateTime UpdatedAt);

/// <summary>A video as a client sees it: filed under <em>the client's</em> exercise id, which is
/// not necessarily the id the trainer attached it to (a client holds a copy of a trainer's own
/// exercise).</summary>
public record ClientExerciseMediaDto(
    Guid ExerciseId,
    Guid MediaId,
    string ContentType,
    long ByteLength,
    int DurationMs,
    int Width,
    int Height,
    string? Cues,
    DateTime UpdatedAt);

public record ExerciseMediaUrlDto(Uri Url, DateTime ExpiresAt);
