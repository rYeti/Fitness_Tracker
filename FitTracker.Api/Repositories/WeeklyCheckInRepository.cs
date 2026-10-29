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
    /// trainer has no way to clear. Every row listed here can be opened by its week, whatever
    /// day it ends on (<c>CheckInService.BuildDetailAsync</c> opens any week that has a
    /// check-in), so a check-in day the trainer has since moved doesn't strand one.</remarks>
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
            // The interceptor records the new row for the client's trainer (DataAreas.CheckIns).
            await _context.SaveChangesAsync();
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
    public async Task<WeeklyCheckIn?> MarkReviewedAsync(Guid trainerId, Guid clientId, DateOnly weekEnding, DateTime reviewedAt)
    {
        var checkIn = await _context.WeeklyCheckIns
            .FirstOrDefaultAsync(c => c.TrainerId == trainerId && c.ClientId == clientId && c.WeekEnding == weekEnding);
        if (checkIn is null) return null;
        if (checkIn.ReviewedAt is null)
        {
            checkIn.ReviewedAt = reviewedAt;
            await _context.SaveChangesAsync();
        }
        return checkIn;
    }

    /// <inheritdoc/>
    public async Task<string?> GetStandardQuestionsJsonAsync(Guid trainerId) =>
        await _context.TrainerCheckInForms.AsNoTracking()
            .Where(f => f.TrainerId == trainerId)
            .Select(f => f.QuestionsJson)
            .FirstOrDefaultAsync();

    /// <inheritdoc/>
    public async Task SetStandardQuestionsJsonAsync(Guid trainerId, string? questionsJson)
    {
        var form = await _context.TrainerCheckInForms.FirstOrDefaultAsync(f => f.TrainerId == trainerId);
        if (questionsJson is null)
        {
            if (form is null) return;
            _context.TrainerCheckInForms.Remove(form);
        }
        else if (form is null)
        {
            form = new TrainerCheckInForm { TrainerId = trainerId, QuestionsJson = questionsJson };
            _context.TrainerCheckInForms.Add(form);
        }
        else
        {
            form.QuestionsJson = questionsJson;
        }
        try
        {
            await _context.SaveChangesAsync();
        }
        catch (DbUpdateException) when (_context.Entry(form).State == EntityState.Added)
        {
            // Two first saves raced and the other inserted the row: replace what it wrote.
            _context.Entry(form).State = EntityState.Detached;
            var stored = await _context.TrainerCheckInForms.FirstAsync(f => f.TrainerId == trainerId);
            stored.QuestionsJson = questionsJson!;
            await _context.SaveChangesAsync();
        }
    }
}
