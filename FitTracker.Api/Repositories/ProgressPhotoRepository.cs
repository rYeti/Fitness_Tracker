using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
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
}
