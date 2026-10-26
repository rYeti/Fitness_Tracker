using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IProgressPhotoRepository"/>.</summary>
public class ProgressPhotoRepository(AppDbContext context) : IProgressPhotoRepository
{
    private readonly AppDbContext _context = context;

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id) =>
        (await _context.ProgressPhotos.AsNoTracking()
            .Where(p => p.Id == id)
            .Select(p => new { p.UserId })
            .FirstOrDefaultAsync())?.UserId;

    /// <inheritdoc/>
    public async Task<ProgressPhoto> CreateAsync(Guid id, Guid userId, DateTime takenAt)
    {
        var photo = new ProgressPhoto { Id = id, UserId = userId, TakenAt = takenAt };
        _context.ProgressPhotos.Add(photo);
        await _context.SaveNewAsync();
        return photo;
    }

    /// <inheritdoc/>
    public async Task<List<ProgressPhoto>> GetNewestAsync(Guid userId, int limit) =>
        await _context.ProgressPhotos.AsNoTracking()
            .Where(p => p.UserId == userId)
            .OrderByDescending(p => p.TakenAt).ThenByDescending(p => p.Id)
            .Take(limit)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<ProgressPhoto?> FindAsync(Guid id, Guid userId) =>
        await _context.ProgressPhotos.SingleOrDefaultAsync(p => p.Id == id && p.UserId == userId);

    /// <inheritdoc/>
    public async Task DeleteAsync(ProgressPhoto photo)
    {
        _context.ProgressPhotos.Remove(photo);
        await _context.SaveChangesAsync();
    }

    /// <inheritdoc/>
    public async Task<IReadOnlyList<ProgressPhoto>> FindForObjectKeysAsync(IReadOnlyList<string> objectKeys)
    {
        var named = new HashSet<(Guid, Guid)>();
        foreach (var key in objectKeys)
            if (ProgressPhotoService.TryParseKey(key, out var userId, out var photoId)) named.Add((userId, photoId));

        var rows = new List<ProgressPhoto>();
        // In chunks, for the reason ChatAttachmentRepository.KeyLookupChunkSize gives: one IN list
        // over a whole bucket's listing passes Postgres's parameter limit.
        foreach (var chunk in named.Select(n => n.Item2).Distinct().Chunk(ChatAttachmentRepository.KeyLookupChunkSize))
        {
            rows.AddRange(await _context.ProgressPhotos.AsNoTracking()
                .Where(p => chunk.Contains(p.Id))
                .ToListAsync());
        }
        // The key's user must be the row's: an object under someone else's prefix is not this photo.
        return [.. rows.Where(r => named.Contains((r.UserId, r.Id)))];
    }

    /// <inheritdoc/>
    public async Task DeleteRowsAsync(IReadOnlyList<Guid> ids, CancellationToken cancellationToken = default)
    {
        if (ids.Count == 0) return;
        await _context.ProgressPhotos.Where(p => ids.Contains(p.Id)).ExecuteDeleteAsync(cancellationToken);
    }
}
