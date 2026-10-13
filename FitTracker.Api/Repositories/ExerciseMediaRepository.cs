using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

public class ExerciseMediaRepository(AppDbContext context) : IExerciseMediaRepository
{
    private readonly AppDbContext _context = context;

    /// <summary>One lookup's worth of keys; see <c>ChatAttachmentRepository.KeyLookupChunkSize</c>.</summary>
    public const int KeyLookupChunkSize = 1000;

    /// <inheritdoc/>
    public async Task<(TrainerExerciseMedia? Row, ExerciseMediaMintState State)> MintOrGetAsync(TrainerExerciseMedia candidate)
    {
        var existing = await _context.TrainerExerciseMedia.FirstOrDefaultAsync(m => m.Id == candidate.Id);
        if (existing != null)
        {
            if (existing.TrainerId != candidate.TrainerId || existing.ExerciseId != candidate.ExerciseId)
                return (null, ExerciseMediaMintState.IdBelongsElsewhere);
            if (existing.ConfirmedAt != null)
                return (null, ExerciseMediaMintState.AlreadyConfirmed);

            // A retry may declare slightly different metadata (the trainer picked another file
            // after a failure). The object key is the same, so the new bytes overwrite the old.
            existing.ContentType = candidate.ContentType;
            existing.ByteLength = candidate.ByteLength;
            existing.DurationMs = candidate.DurationMs;
            existing.Width = candidate.Width;
            existing.Height = candidate.Height;
            existing.Cues = candidate.Cues;
            existing.UpdatedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();
            return (existing, ExerciseMediaMintState.Existing);
        }

        _context.TrainerExerciseMedia.Add(candidate);
        await _context.SaveChangesAsync();
        return (candidate, ExerciseMediaMintState.Created);
    }

    /// <inheritdoc/>
    public Task<TrainerExerciseMedia?> FindOwnedAsync(Guid id, Guid trainerId) =>
        _context.TrainerExerciseMedia.FirstOrDefaultAsync(m => m.Id == id && m.TrainerId == trainerId);

    /// <inheritdoc/>
    public Task<TrainerExerciseMedia?> FindAsync(Guid id) =>
        _context.TrainerExerciseMedia.FirstOrDefaultAsync(m => m.Id == id);

    /// <inheritdoc/>
    public Task<List<TrainerExerciseMedia>> ListConfirmedAsync(Guid trainerId) =>
        _context.TrainerExerciseMedia
            .AsNoTracking()
            .Where(m => m.TrainerId == trainerId && m.ConfirmedAt != null)
            .OrderBy(m => m.CreatedAt)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<List<ClientExerciseMediaDto>> GetForClientAsync(Guid trainerId, Guid clientId)
    {
        var media = await ListConfirmedAsync(trainerId);
        if (media.Count == 0) return [];

        var exerciseIds = media.Select(m => m.ExerciseId).Distinct().ToList();

        // A built-in is one shared row, so the client's workouts already carry the same id.
        var builtIns = await _context.Exercise.AsNoTracking()
            .Where(e => exerciseIds.Contains(e.Id) && e.UserId == null)
            .Select(e => e.Id)
            .ToListAsync();

        // A trainer's own exercise reaches the client as a copy that remembers where it came
        // from. Only a copy *this client* owns counts, so another client's copy, or a copy of
        // some other trainer's exercise, can never match.
        var copies = await _context.Exercise.AsNoTracking()
            .Where(e => e.UserId == clientId && e.SourceExerciseId != null && exerciseIds.Contains(e.SourceExerciseId.Value))
            .Select(e => new { e.Id, Source = e.SourceExerciseId!.Value })
            .ToListAsync();

        var builtInSet = builtIns.ToHashSet();
        var result = new List<ClientExerciseMediaDto>();
        foreach (var m in media)
        {
            if (builtInSet.Contains(m.ExerciseId))
                result.Add(ToClientDto(m, m.ExerciseId));

            foreach (var copy in copies.Where(c => c.Source == m.ExerciseId))
                result.Add(ToClientDto(m, copy.Id));
        }
        return result;
    }

    private static ClientExerciseMediaDto ToClientDto(TrainerExerciseMedia m, Guid clientExerciseId) =>
        new(clientExerciseId, m.Id, m.ContentType, m.ByteLength, m.DurationMs, m.Width, m.Height, m.Cues, m.UpdatedAt);

    /// <inheritdoc/>
    public Task SaveAsync() => _context.SaveChangesAsync();

    /// <inheritdoc/>
    public async Task<IReadOnlyList<string>> ConfirmAsync(TrainerExerciseMedia row)
    {
        // Two statements in one transaction rather than one SaveChanges: whether a single batch
        // deletes the old row before it confirms the new one is the database's call, and the
        // filtered unique index would reject the wrong order. An explicit order cannot.
        await using var transaction = await _context.Database.BeginTransactionAsync();

        var replaced = await _context.TrainerExerciseMedia
            .Where(m => m.TrainerId == row.TrainerId && m.ExerciseId == row.ExerciseId
                        && m.ConfirmedAt != null && m.Id != row.Id)
            .ToListAsync();
        var keys = replaced.Select(m => m.ObjectKey).ToList();
        if (replaced.Count > 0)
        {
            _context.TrainerExerciseMedia.RemoveRange(replaced);
            await _context.SaveChangesAsync();
        }

        var now = DateTime.UtcNow;
        row.ConfirmedAt = now;
        row.UpdatedAt = now;
        await _context.SaveChangesAsync();

        await transaction.CommitAsync();
        return keys;
    }

    /// <inheritdoc/>
    public async Task DeleteAsync(TrainerExerciseMedia row)
    {
        _context.TrainerExerciseMedia.Remove(row);
        await _context.SaveChangesAsync();
    }

    /// <inheritdoc/>
    public async Task<IReadOnlyList<string>> DeleteForExerciseAsync(Guid trainerId, Guid exerciseId)
    {
        var rows = await _context.TrainerExerciseMedia
            .Where(m => m.TrainerId == trainerId && m.ExerciseId == exerciseId)
            .ToListAsync();
        if (rows.Count == 0) return [];

        var keys = rows.Select(m => m.ObjectKey).ToList();
        _context.TrainerExerciseMedia.RemoveRange(rows);
        await _context.SaveChangesAsync();
        return keys;
    }

    /// <inheritdoc/>
    public Task<List<TrainerExerciseMedia>> FindUnconfirmedOlderThanAsync(DateTime olderThan) =>
        _context.TrainerExerciseMedia
            .Where(m => m.ConfirmedAt == null && m.CreatedAt < olderThan)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task DeleteRowsAsync(IReadOnlyList<Guid> ids, CancellationToken cancellationToken = default)
    {
        if (ids.Count == 0) return;
        await _context.TrainerExerciseMedia.Where(m => ids.Contains(m.Id)).ExecuteDeleteAsync(cancellationToken);
    }

    /// <inheritdoc/>
    public async Task<IReadOnlyList<string>> FindKnownObjectKeysAsync(IReadOnlyList<string> objectKeys)
    {
        if (objectKeys.Count == 0) return [];

        var known = new List<string>();
        foreach (var chunk in objectKeys.Chunk(KeyLookupChunkSize))
        {
            known.AddRange(await _context.TrainerExerciseMedia
                .Where(m => chunk.Contains(m.ObjectKey))
                .Select(m => m.ObjectKey)
                .ToListAsync());
        }
        return known;
    }
}
