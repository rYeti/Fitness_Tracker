using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Data-access contract for exercise records.</summary>
public interface IExerciseRepository
{
    /// <summary>Who owns the row stored under <paramref name="id"/>: null when there is none,
    /// <see cref="Guid.Empty"/> when it belongs to no user. Lets a create tell a repeat of
    /// its own id from someone else's (see <c>ClientIds</c>).</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    /// <summary>Returns all exercises belonging to the specified user.</summary>
    /// <param name="id">The user's ID.</param>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the sync
    /// changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<List<Exercise>> GetUserExercisesAsync(Guid id, DateTime? changedSince = null);

    /// <summary>The names of the given exercises, keyed by exercise id. Ids that don't resolve
    /// are simply absent.</summary>
    /// <remarks>The Trainer Console needs nothing but names, and used to get them by loading the
    /// entire global exercise catalogue as full entities — descriptions, image URLs, muscle
    /// groups — mapping every row to a DTO and keeping one string per row.
    ///
    /// Missing ids are expected, not an error: exercises may be seeded on the device, so a
    /// <c>WorkoutExercise.ExerciseId</c> is an opaque reference with no foreign key behind it.</remarks>
    Task<Dictionary<Guid, ExerciseNames>> GetNamesByIdsAsync(IReadOnlyCollection<Guid> exerciseIds);

    /// <summary>The exercise name behind each of the given <c>WorkoutExercise</c> ids.</summary>
    /// <remarks>Saves callers holding a scheduled session — which references the workout-exercise
    /// entry, not the exercise definition — from loading the user's whole workout library just to
    /// walk one id to the next.</remarks>
    Task<Dictionary<Guid, ExerciseNames>> GetNamesByWorkoutExerciseIdsAsync(IReadOnlyCollection<Guid> workoutExerciseIds);

    /// <summary>Updates an existing exercise owned by the specified user.</summary>
    /// <param name="exercise">The updated exercise data.</param>
    /// <param name="userId">The ID of the user who owns the exercise.</param>
    /// <param name="id">The ID of the exercise to update.</param>
    /// <returns>The updated exercise, or <c>null</c> if not found.</returns>
    Task<Exercise?> UpdateExerciseAsync(ExerciseRequestDto exercise, Guid userId, Guid id);

    /// <summary>Deletes an exercise owned by the specified user.</summary>
    /// <param name="id">The ID of the exercise to delete.</param>
    /// <param name="userId">The ID of the user who owns the exercise.</param>
    /// <returns><c>true</c> if deleted; <c>false</c> if not found.</returns>
    Task<bool> DeleteExerciseAsync(Guid id, Guid userId);

    /// <summary>Creates a new exercise.</summary>
    /// <param name="exercise">The exercise to create.</param>
    /// <returns>The newly created exercise.</returns>
    Task<Exercise> CreateExercisesAsync(Exercise exercise);

    /// <summary>Returns all exercises visible to the given user — system-provided exercises plus that user's own custom ones.</summary>
    /// <param name="userId">The ID of the requesting user.</param>
    Task<List<Exercise>> GetAllExercisesAsync(Guid userId);

    /// <summary>Which of <paramref name="ids"/> are system exercises or <paramref name="userId"/>'s own.</summary>
    Task<HashSet<Guid>> GetVisibleIdsAsync(Guid userId, IReadOnlyCollection<Guid> ids);

    /// <summary>Returns a single exercise by id, regardless of owner.</summary>
    /// <remarks>Every other read here is scoped to a caller's own visibility; this one isn't,
    /// because copying an exercise from a trainer to their client is exactly the one place
    /// the API has to read across that boundary — see <c>ExerciseService.CopyExerciseAsync</c>.
    /// </remarks>
    Task<Exercise?> GetByIdAsync(Guid id);

    /// <summary>The exercise <paramref name="ownerId"/> already owns whose
    /// <see cref="Exercise.SourceExerciseId"/> is <paramref name="sourceExerciseId"/>, if one
    /// exists. Backs the idempotency of <c>ExerciseService.CopyExerciseAsync</c>.</summary>
    Task<Exercise?> GetCopyAsync(Guid sourceExerciseId, Guid ownerId);

    /// <summary>For each of these exercises that is a copy, the exercise it was copied from. An
    /// id that is not a copy is simply absent.</summary>
    Task<Dictionary<Guid, Guid>> GetSourceExerciseIdsAsync(IReadOnlyCollection<Guid> exerciseIds);
}