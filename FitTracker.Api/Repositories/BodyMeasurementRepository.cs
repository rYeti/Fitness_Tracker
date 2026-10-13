using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IBodyMeasurementRepository"/>.</summary>
public class BodyMeasurementRepository(AppDbContext context) : IBodyMeasurementRepository
{
    private readonly AppDbContext _context = context;

    /// <inheritdoc/>
    public async Task<List<BodyMeasurement>> GetAsync(Guid userId, DateTime? changedSince = null) =>
        await _context.BodyMeasurements.AsNoTracking()
            .Where(m => m.UserId == userId)
            .ChangedSince(changedSince)
            .OrderByDescending(m => m.Date)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<List<BodyMeasurement>> GetSinceAsync(Guid userId, DateTime from) =>
        await _context.BodyMeasurements.AsNoTracking()
            .Where(m => m.UserId == userId && m.Date >= from)
            .OrderBy(m => m.Date)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<BodyMeasurement> CreateAsync(Guid id, Guid userId, BodyMeasurementRequestDto dto)
    {
        var entry = new BodyMeasurement { Id = id, UserId = userId };
        Apply(entry, dto);
        _context.BodyMeasurements.Add(entry);
        await _context.SaveNewAsync();
        return entry;
    }

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id) =>
        (await _context.BodyMeasurements.AsNoTracking()
            .Where(m => m.Id == id)
            .Select(m => new { m.UserId })
            .FirstOrDefaultAsync())?.UserId;

    /// <inheritdoc/>
    public async Task<BodyMeasurement?> UpdateAsync(Guid id, Guid userId, BodyMeasurementRequestDto dto)
    {
        var entry = await _context.BodyMeasurements.SingleOrDefaultAsync(m => m.Id == id && m.UserId == userId);
        if (entry == null) return null;

        Apply(entry, dto);
        await _context.SaveChangesAsync();
        return entry;
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteAsync(Guid id, Guid userId)
    {
        var entry = await _context.BodyMeasurements.SingleOrDefaultAsync(m => m.Id == id && m.UserId == userId);
        if (entry == null) return false;

        _context.BodyMeasurements.Remove(entry);
        await _context.SaveChangesAsync();
        return true;
    }

    /// <summary>Copies every field of a request onto an entry: a whole-row write, so a field the
    /// request leaves null is cleared, which is how a value is taken back.</summary>
    private static void Apply(BodyMeasurement entry, BodyMeasurementRequestDto dto)
    {
        entry.Date = DateTime.SpecifyKind(dto.Date, DateTimeKind.Utc);
        entry.WaistCm = dto.WaistCm;
        entry.HipsCm = dto.HipsCm;
        entry.ChestCm = dto.ChestCm;
        entry.UpperArmCm = dto.UpperArmCm;
        entry.ThighCm = dto.ThighCm;
        entry.BodyFatPercent = dto.BodyFatPercent;
        entry.Note = dto.Note;
    }
}
