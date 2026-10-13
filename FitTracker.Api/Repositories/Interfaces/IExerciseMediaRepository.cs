using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

public enum ExerciseMediaMintState
{
    /// <summary>A new row was written.</summary>
    Created,

    /// <summary>The same trainer asked again with the same id and exercise; the row is back,
    /// its declared metadata refreshed.</summary>
    Existing,

    /// <summary>The id is held by another trainer, or by this trainer for another exercise.</summary>
    IdBelongsElsewhere,

    /// <summary>The id is already the live video. Its bytes are not to be overwritten in place.</summary>
    AlreadyConfirmed,
}

public interface IExerciseMediaRepository
{
    /// <summary>Writes the row, or returns the one a lost-answer retry already wrote. Idempotent
    /// on <see cref="TrainerExerciseMedia.Id"/> for the same trainer and exercise.</summary>
    Task<(TrainerExerciseMedia? Row, ExerciseMediaMintState State)> MintOrGetAsync(TrainerExerciseMedia candidate);

    /// <summary>The row, but only if it is this trainer's. Another trainer's id is simply absent.</summary>
    Task<TrainerExerciseMedia?> FindOwnedAsync(Guid id, Guid trainerId);

    Task<TrainerExerciseMedia?> FindAsync(Guid id);

    Task<List<TrainerExerciseMedia>> ListConfirmedAsync(Guid trainerId);

    /// <summary>The trainer's confirmed videos, filed under the client's own exercise ids. A
    /// built-in passes through; a client's copy of a trainer's exercise is matched by
    /// <c>SourceExerciseId</c>; anything else is not returned.</summary>
    Task<List<ClientExerciseMediaDto>> GetForClientAsync(Guid trainerId, Guid clientId);

    Task SaveAsync();

    /// <summary>Makes <paramref name="row"/> the live video for its trainer and exercise, in one
    /// transaction with removing whichever was live. Returns the replaced object keys, which the
    /// caller deletes from the bucket once this has committed.</summary>
    Task<IReadOnlyList<string>> ConfirmAsync(TrainerExerciseMedia row);

    Task DeleteAsync(TrainerExerciseMedia row);

    /// <summary>Removes every row a trainer holds for an exercise, confirmed or not, and returns
    /// their object keys.</summary>
    Task<IReadOnlyList<string>> DeleteForExerciseAsync(Guid trainerId, Guid exerciseId);

    /// <summary>Rows still unconfirmed after <paramref name="olderThan"/> — an upload nobody
    /// finished.</summary>
    Task<List<TrainerExerciseMedia>> FindUnconfirmedOlderThanAsync(DateTime olderThan);

    Task DeleteRowsAsync(IReadOnlyList<Guid> ids, CancellationToken cancellationToken = default);

    /// <summary>Which of these object keys a row holds — the reconciliation sweep's query.</summary>
    Task<IReadOnlyList<string>> FindKnownObjectKeysAsync(IReadOnlyList<string> objectKeys);
}
