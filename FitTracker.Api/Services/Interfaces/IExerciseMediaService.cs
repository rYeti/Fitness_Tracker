using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Every way a demo-video call can end. Each failure that is not "the caller did something
/// wrong" is an ordinary, expected outcome, so none of them is an exception.</summary>
public enum ExerciseMediaOutcome
{
    Ok,

    /// <summary>No blob store is configured; the feature is simply off.</summary>
    Disabled,

    /// <summary>The caller holds no licence, so they are not a trainer.</summary>
    NotATrainer,

    /// <summary>A Free licence. Demo videos come with the paid tiers.</summary>
    PaidPlanRequired,

    /// <summary>A paid licence that has lapsed past its grace period: read-only.</summary>
    Lapsed,

    /// <summary>The id does not exist <em>or is not the caller's to see</em> — the same answer for both,
    /// on purpose, so a guessed id says nothing.</summary>
    NotFound,

    UnsupportedType,
    TooLarge,
    TooLong,
    InvalidRequest,
    InvalidCues,

    IdInUse,
    AlreadyConfirmed,

    /// <summary>Confirm found no object, or fewer bytes than declared. The client uploads again.</summary>
    UploadMissing,

    /// <summary>The stored object was larger than declared. It has been deleted.</summary>
    UploadRejected,

    /// <summary>Two confirms for one trainer and exercise raced and the database refused the second.</summary>
    Conflict,
}

public record ExerciseMediaResult<T>(ExerciseMediaOutcome Outcome, T? Value = default)
{
    public static ExerciseMediaResult<T> Ok(T value) => new(ExerciseMediaOutcome.Ok, value);
    public static ExerciseMediaResult<T> Fail(ExerciseMediaOutcome outcome) => new(outcome);
}

public interface IExerciseMediaService
{
    ExerciseMediaCapabilitiesDto GetCapabilities();

    Task<ExerciseMediaResult<MintExerciseMediaResponseDto>> MintAsync(Guid trainerId, MintExerciseMediaRequestDto request);

    /// <summary>Verifies the uploaded object and makes it the live video, replacing any other.</summary>
    Task<ExerciseMediaResult<ExerciseMediaDto>> ConfirmAsync(Guid trainerId, Guid id);

    Task<ExerciseMediaResult<ExerciseMediaDto>> SetCuesAsync(Guid trainerId, Guid id, string? cues);

    Task<ExerciseMediaResult<bool>> DeleteAsync(Guid trainerId, Guid id);

    /// <summary>The caller's own confirmed videos. Open to a lapsed trainer: reads stay open.</summary>
    Task<IReadOnlyList<ExerciseMediaDto>> GetMineAsync(Guid trainerId);

    /// <summary>A short-lived download URL, for the owner or for a client of the owner's whose
    /// relationship is Active. Everyone else is told <see cref="ExerciseMediaOutcome.NotFound"/>.</summary>
    Task<ExerciseMediaResult<ExerciseMediaUrlDto>> GetUrlAsync(Guid callerId, Guid id);

    /// <summary>The videos of the caller's one Active trainer, filed under the caller's own
    /// exercise ids. Empty when they have no trainer.</summary>
    Task<IReadOnlyList<ClientExerciseMediaDto>> GetForClientAsync(Guid clientId);

    /// <summary>Removes a trainer's videos for an exercise that is being deleted, blobs included.</summary>
    Task DeleteForExerciseAsync(Guid trainerId, Guid exerciseId);
}
