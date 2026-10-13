using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

public class WorkoutPlanTemplateRepository(AppDbContext context) : IWorkoutPlanTemplateRepository
{
    private readonly AppDbContext _dbContext = context;

    /// <inheritdoc/>
    public async Task<List<WorkoutPlanTemplate>> GetAllAsync() =>
        await _dbContext.WorkoutPlanTemplates
            .AsNoTracking()
            .Where(t => t.TrainerId == null)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<List<WorkoutPlanTemplate>> GetTrainerProgrammesAsync(Guid trainerId) =>
        await _dbContext.WorkoutPlanTemplates
            .AsNoTracking()
            .Where(t => t.TrainerId == trainerId)
            .OrderBy(t => t.Name)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task<WorkoutPlanTemplate?> GetTrainerProgrammeAsync(Guid id, Guid trainerId)
    {
        var programme = await _dbContext.WorkoutPlanTemplates
            .AsNoTracking()
            .AsSplitQuery()
            .Include(t => t.Days)
            .ThenInclude(d => d.Exercises)
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);
        if (programme == null) return null;

        // Ordered here rather than in the query: an Include can't be ordered through a
        // ThenInclude on every provider, and a programme holds a handful of rows.
        programme.Days = [.. programme.Days.OrderBy(d => d.Position).ThenBy(d => d.Id)];
        foreach (var day in programme.Days)
        {
            day.Exercises = [.. day.Exercises.OrderBy(e => e.Position).ThenBy(e => e.Id)];
        }

        return programme;
    }

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id) =>
        (await _dbContext.WorkoutPlanTemplates.AsNoTracking()
            .Where(t => t.Id == id && t.TrainerId != null)
            .Select(t => new { t.TrainerId })
            .FirstOrDefaultAsync())?.TrainerId;

    /// <inheritdoc/>
    public async Task<WorkoutPlanTemplate> CreateAsync(WorkoutPlanTemplate template)
    {
        _dbContext.WorkoutPlanTemplates.Add(template);
        await _dbContext.SaveNewAsync();
        return template;
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlanTemplate?> ReplaceAsync(
        Guid id, Guid trainerId, string name, string description, IReadOnlyList<WorkoutPlanTemplateDay> days)
    {
        var programme = await _dbContext.WorkoutPlanTemplates
            .Include(t => t.Days)
            .ThenInclude(d => d.Exercises)
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);
        if (programme == null) return null;

        programme.Name = name;
        programme.Description = description;
        programme.DaysPerWeek = days.Count;
        programme.UpdatedAt = DateTime.UtcNow;

        var stored = programme.Days.ToDictionary(d => d.Id);
        var kept = new HashSet<Guid>();

        for (var i = 0; i < days.Count; i++)
        {
            var incoming = days[i];

            if (incoming.Id != Guid.Empty && stored.TryGetValue(incoming.Id, out var day) && kept.Add(day.Id))
            {
                day.Position = i;
                day.Name = incoming.Name;
                day.Description = incoming.Description;
                day.Difficulty = incoming.Difficulty;
                day.EstimatedDurationMinutes = incoming.EstimatedDurationMinutes;

                // The exercises go as a whole and come back under fresh ids: nothing refers
                // to a library exercise's row, and re-using the old ids would make EF track
                // a delete and an insert of the same key in one save.
                _dbContext.WorkoutPlanTemplateExercises.RemoveRange(day.Exercises.ToList());
                day.Exercises.Clear();
                AddExercises(day, incoming);
            }
            else
            {
                // New, or an id that isn't one of this programme's days — never adopted.
                var added = new WorkoutPlanTemplateDay
                {
                    Id = Guid.NewGuid(),
                    TemplateId = programme.Id,
                    Position = i,
                    Name = incoming.Name,
                    Description = incoming.Description,
                    Difficulty = incoming.Difficulty,
                    EstimatedDurationMinutes = incoming.EstimatedDurationMinutes,
                };
                AddExercises(added, incoming);
                // Through the DbSet, not the navigation: a row reached only through a
                // navigation with its key already set is taken for an existing one and saved
                // as an UPDATE (see WorkoutPlanRepository.ReplacePlanWorkoutsAsync).
                _dbContext.WorkoutPlanTemplateDays.Add(added);
            }
        }

        foreach (var gone in programme.Days.Where(d => !kept.Contains(d.Id) && stored.ContainsKey(d.Id)).ToList())
        {
            _dbContext.WorkoutPlanTemplateDays.Remove(gone);
        }

        await _dbContext.SaveChangesAsync();
        return await GetTrainerProgrammeAsync(id, trainerId);
    }

    /// <summary>Adds <paramref name="source"/>'s exercises to <paramref name="day"/> as new
    /// rows, through the DbSet (see the note in <see cref="ReplaceAsync"/>).</summary>
    private void AddExercises(WorkoutPlanTemplateDay day, WorkoutPlanTemplateDay source)
    {
        var position = 0;
        foreach (var exercise in source.Exercises)
        {
            _dbContext.WorkoutPlanTemplateExercises.Add(new WorkoutPlanTemplateExercise
            {
                Id = Guid.NewGuid(),
                DayId = day.Id,
                Position = position++,
                ExerciseId = exercise.ExerciseId,
                Notes = exercise.Notes,
                SupersetGroupId = exercise.SupersetGroupId,
                TargetReps = [.. exercise.TargetReps],
            });
        }
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteAsync(Guid id, Guid trainerId)
    {
        var programme = await _dbContext.WorkoutPlanTemplates
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);
        if (programme == null) return false;

        _dbContext.WorkoutPlanTemplates.Remove(programme);
        await _dbContext.SaveChangesAsync();
        return true;
    }
}
