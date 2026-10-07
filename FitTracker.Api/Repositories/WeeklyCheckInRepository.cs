using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>See <see cref="IWeeklyCheckInRepository"/>.</summary>
public class WeeklyCheckInRepository(AppDbContext context) : IWeeklyCheckInRepository
{
    private readonly AppDbContext _context = context;

    /// <inheritdoc/>
    public async Task<WeeklyCheckIn?> GetAsync(Guid trainerId, Guid clientId, DateOnly weekEnding) =>
        await _context.WeeklyCheckIns
            .AsNoTracking()
            .FirstOrDefaultAsync(c => c.TrainerId == trainerId && c.ClientId == clientId && c.WeekEnding == weekEnding);

    /// <inheritdoc/>
    public async Task<List<WeeklyCheckIn>> GetSinceAsync(Guid trainerId, DateOnly fromWeekEnding) =>
        await _context.WeeklyCheckIns
            .AsNoTracking()
            .Where(c => c.TrainerId == trainerId && c.WeekEnding >= fromWeekEnding)
            .ToListAsync();

    /// <inheritdoc/>
    /// <remarks>Only clients still in an Active relationship: a check-in from someone who has
    /// since left can't be opened from the console, so listing it would leave a badge the
    /// trainer has no way to clear.</remarks>
    public async Task<List<WeeklyCheckIn>> GetAwaitingReviewAsync(Guid trainerId) =>
        await _context.WeeklyCheckIns
            .AsNoTracking()
            .Where(c => c.TrainerId == trainerId && c.ReviewedAt == null)
            .Where(c => _context.TrainerClients.Any(r =>
                r.TrainerId == trainerId && r.ClientId == c.ClientId && r.Status == TrainerClientStatus.Active))
            .OrderByDescending(c => c.WeekEnding)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<bool> AddAsync(WeeklyCheckIn checkIn)
    {
        _context.WeeklyCheckIns.Add(checkIn);
        try
        {
            await _context.SaveChangesAsync();
            // Not a synced type, so the interceptor records nothing for it. Recorded here, once
            // the row is written, so the client's trainer gets ClientDataChanged and their
            // console's inbox and badge refresh. The client is the owner and the actor, so no
            // device is asked to pull.
            _context.ChangedData?.RecordStatement(
                _context.Database.CurrentTransaction?.TransactionId,
                new ChangedData(checkIn.ClientId, DataAreas.CheckIns));
            return true;
        }
        catch (DbUpdateException)
        {
            // The unique index on (trainer, client, week): another request stored this week
            // between the caller's check and this insert. Detach so the context stays usable.
            _context.Entry(checkIn).State = EntityState.Detached;
            if (await GetAsync(checkIn.TrainerId, checkIn.ClientId, checkIn.WeekEnding) is not null) return false;
            throw;
        }
    }

    /// <inheritdoc/>
    public async Task<WeeklyCheckIn?> MarkReviewedAsync(Guid trainerId, Guid clientId, DateOnly weekEnding)
    {
        var checkIn = await _context.WeeklyCheckIns
            .FirstOrDefaultAsync(c => c.TrainerId == trainerId && c.ClientId == clientId && c.WeekEnding == weekEnding);
        if (checkIn is null) return null;
        if (checkIn.ReviewedAt is null)
        {
            checkIn.ReviewedAt = DateTime.UtcNow;
            await _context.SaveChangesAsync();
        }
        return checkIn;
    }
}
