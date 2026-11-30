using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for exercise management.</summary>
public interface IExerciseService
{
    /// <summary>Creates a new exercise for the specified user.</summary>
    /// <param name="exercise">The exercise data to create.</param>
    /// <param name="userId">The ID of the user creating the exercise.</param>
    /// <returns>The newly created exercise.</returns>
    Task<ExerciseResponseDto> CreateExercise(ExerciseRequestDto  exercise, Guid userId);

    /// <summary>Returns all exercises — both system-provided and user-created — visible to the specified user.</summary>
    /// <param name="userId">The ID of the requesting user.</param>
    Task<List<ExerciseResponseDto>> GetAllExercisesAsync(Guid userId);

    /// <summary>Which of <paramref name="ids"/> <paramref name="userId"/> can see: system exercises and their own.</summary>
    Task<HashSet<Guid>> GetVisibleIdsAsync(Guid userId, IReadOnlyCollection<Guid> ids);

    /// <summary>The names of the given exercises, keyed by exercise id.</summary>
    Task<Dictionary<Guid, ExerciseNames>> GetNamesByIdsAsync(IReadOnlyCollection<Guid> exerciseIds);

    /// <summary>The exercise name behind each of the given <c>WorkoutExercise</c> ids.</summary>
    Task<Dictionary<Guid, ExerciseNames>> GetNamesByWorkoutExerciseIdsAsync(IReadOnlyCollection<Guid> workoutExerciseIds);

    /// <summary>Updates an existing exercise owned by the specified user.</summary>
    /// <param name="id">The ID of the exercise to update.</param>
    /// <param name="userId">The ID of the user who owns the exercise.</param>
    /// <param name="exercise">The updated exercise data.</param>
    /// <returns>The updated exercise.</returns>
    Task<ExerciseResponseDto?> UpdateExercise(Guid id, Guid userId, ExerciseRequestDto  exercise);

    /// <summary>Deletes an exercise owned by the specified user.</summary>
    /// <param name="id">The ID of the exercise to delete.</param>
    /// <param name="userId">The ID of the user who owns the exercise.</param>
    /// <returns><c>true</c> if deleted; <c>false</c> if not found.</returns>
    Task<bool> DeleteExercise(Guid id, Guid userId);

    /// <summary>Returns exercises created by the specified user.</summary>
    /// <param name="id">The user's ID.</param>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the sync
    /// changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<List<ExerciseResponseDto>> GetUserExercisesAsync(Guid id, DateTime? changedSince = null);

    /// <summary>Gives <paramref name="targetUserId"/> their own copy of
    /// <paramref name="sourceExerciseId"/>, or returns their existing one if this pair has
    /// already been copied. Used to give a client a trainer's custom exercise when it's
    /// prescribed, so the client's app — which can only ever see its own exercises plus the
    /// system catalogue — has something to resolve the prescription against.</summary>
    /// <returns>The copy, or <c>null</c> if <paramref name="sourceExerciseId"/> doesn't exist.</returns>
    Task<ExerciseResponseDto?> CopyExerciseAsync(Guid sourceExerciseId, Guid targetUserId);

    /// <summary>Resolves each exercise a trainer prescribes to one the client will own: passed
    /// through unchanged if the client can already see it, copied in if it is the trainer's
    /// own (see <see cref="CopyExerciseAsync"/>), and reported back as unknown for anything
    /// else — a third party's private exercise, or an id that doesn't exist.</summary>
    /// <remarks>With <paramref name="unsavedCopies"/>, new copies are only built and added to it, for
    /// the caller to store in its own save (an assign stores them with the plan). Every id is classified before anything is copied, so a prescription that names
    /// an unknown exercise copies nothing — the caller refuses it and the client's library is
    /// exactly as it was. Ownership is checked against the trainer's own library
    /// <em>before</em> copying, so a stranger's private exercise can't be smuggled onto the
    /// client through this path.</remarks>
    Task<(List<Guid> UnknownIds, Dictionary<Guid, Guid> Resolved)> ResolvePrescriptionAsync(
        Guid trainerId, Guid clientId, IEnumerable<Guid> exerciseIds, List<Exercise>? unsavedCopies = null);

    /// <summary>For each of these exercises that is a copy, the exercise it was copied from.
    /// Lets the Trainer Console tell which of a client's exercises is the trainer's own.</summary>
    Task<Dictionary<Guid, Guid>> GetSourceExerciseIdsAsync(IReadOnlyCollection<Guid> exerciseIds);

}