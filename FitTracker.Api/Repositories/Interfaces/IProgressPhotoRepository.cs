using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Persistence for <see cref="ProgressPhoto"/> rows.</summary>
public interface IProgressPhotoRepository
{
    /// <summary>The owner of the photo stored under <paramref name="id"/>, or null when there is none.</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    /// <summary>Inserts a row under <paramref name="id"/>.</summary>
    Task<ProgressPhoto> CreateAsync(Guid id, Guid userId, DateTime takenAt);

    /// <summary>The user's newest photos, at most <paramref name="limit"/>.</summary>
    Task<List<ProgressPhoto>> GetNewestAsync(Guid userId, int limit);

    /// <summary>The user's photo, or null when it is not theirs or does not exist.</summary>
    Task<ProgressPhoto?> FindAsync(Guid id, Guid userId);

    /// <summary>Deletes a row.</summary>
    Task DeleteAsync(ProgressPhoto photo);

    /// <summary>The rows these object keys belong to — the reaper's reconciliation query. A key
    /// that names no row, or is not a progress-photo key, has nothing in the answer.</summary>
    Task<IReadOnlyList<ProgressPhoto>> FindForObjectKeysAsync(IReadOnlyList<string> objectKeys);

    /// <summary>Deletes rows by id.</summary>
    Task DeleteRowsAsync(IReadOnlyList<Guid> ids, CancellationToken cancellationToken = default);
}
