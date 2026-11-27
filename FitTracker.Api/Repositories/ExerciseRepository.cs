using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IExerciseRepository"/>.</summary>
public class ExerciseRepository : IExerciseRepository
{
    private readonly AppDbContext _context;
    public ExerciseRepository(AppDbContext context)
    {
        _context = context;
    }

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id)
    {
        // A system exercise has no owner; it is nobody's to create again.
        var row = await _context.Exercise.AsNoTracking()
            .Where(e => e.Id == id)
            .Select(e => new { e.UserId })
            .FirstOrDefaultAsync();
        return row == null ? null : row.UserId ?? Guid.Empty;
    }

    /// <inheritdoc/>
    public async Task<Exercise> CreateExercisesAsync(Exercise exercise)
    {
        _context.Exercise.Add(exercise);
        await _context.SaveNewAsync();
        return exercise;
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteExerciseAsync(Guid id, Guid userId)
    {
        var exercise = await _context.Exercise.FirstOrDefaultAsync(e => e.Id == id && e.UserId == userId);
        if (exercise == null)
        {
            return false;
        }

        _context.Exercise.Remove(exercise);
        await _context.SaveChangesAsync();
        return true;
    }

    /// <inheritdoc/>
    public async Task<List<Exercise>> GetUserExercisesAsync(Guid id, DateTime? changedSince = null)
    {
        return await _context.Exercise
            .AsNoTracking()
            .Where(w => w.UserId == id)
            .ChangedSince(changedSince)
            .ToListAsync();
    }

    /// <inheritdoc/>
    public async Task<Exercise?> UpdateExerciseAsync(ExerciseRequestDto exercise, Guid userId, Guid id)
    {
        var exerciseDb = await _context.Exercise.SingleOrDefaultAsync(e => e.Id == id && e.UserId == userId);

        if (exerciseDb == null)
        {
            return null;
        }

        exerciseDb.Name = exercise.Name;
        exerciseDb.NameDe = exercise.NameDe ?? "";
        exerciseDb.IsCustom = exercise.IsCustom;
        exerciseDb.TargetMuscleGroups = exercise.TargetMuscleGroups;
        exerciseDb.Type = exercise.Type;
        exerciseDb.DescriptionDe = exercise.DescriptionDe ?? "";
        exerciseDb.Description = exercise.Description;
        await _context.SaveChangesAsync();

        return exerciseDb;
    }

    /// <inheritdoc/>
    public async Task<List<Exercise>> GetAllExercisesAsync(Guid userId)
    {
        return await _context.Exercise
            .AsNoTracking()
            .Where(e => e.UserId == null || e.UserId == userId)
            .ToListAsync();
    }

    /// <inheritdoc/>
    public async Task<HashSet<Guid>> GetVisibleIdsAsync(Guid userId, IReadOnlyCollection<Guid> ids)
    {
        var wanted = ids.ToList();
        return (await _context.Exercise
            .AsNoTracking()
            .Where(e => wanted.Contains(e.Id) && (e.UserId == null || e.UserId == userId))
            .Select(e => e.Id)
            .ToListAsync()).ToHashSet();
    }

    /// <inheritdoc/>
    public async Task<Exercise?> GetByIdAsync(Guid id)
    {
        return await _context.Exercise.AsNoTracking().FirstOrDefaultAsync(e => e.Id == id);
    }

    /// <inheritdoc/>
    public async Task<Exercise?> GetCopyAsync(Guid sourceExerciseId, Guid ownerId)
    {
        return await _context.Exercise.AsNoTracking()
            .FirstOrDefaultAsync(e => e.UserId == ownerId && e.SourceExerciseId == sourceExerciseId);
    }

    /// <inheritdoc/>
    public async Task<Dictionary<Guid, Guid>> GetSourceExerciseIdsAsync(IReadOnlyCollection<Guid> exerciseIds)
    {
        if (exerciseIds.Count == 0) return [];
        var ids = exerciseIds.ToList();
        return await _context.Exercise.AsNoTracking()
            .Where(e => ids.Contains(e.Id) && e.SourceExerciseId != null)
            .ToDictionaryAsync(e => e.Id, e => e.SourceExerciseId!.Value);
    }

    private static string? Blank(string? s) => string.IsNullOrWhiteSpace(s) ? null : s;

    /// <inheritdoc/>
    public async Task<Dictionary<Guid, ExerciseNames>> GetNamesByIdsAsync(IReadOnlyCollection<Guid> exerciseIds)
    {
        if (exerciseIds.Count == 0) return [];

        var ids = exerciseIds.ToList();
        var rows = await _context.Exercise
            .AsNoTracking()
            .Where(e => ids.Contains(e.Id))
            .Select(e => new { e.Id, e.Name, e.NameDe })
            .ToListAsync();

        return rows.ToDictionary(r => r.Id, r => new ExerciseNames(r.Name, Blank(r.NameDe)));
    }

    /// <inheritdoc/>
    public async Task<Dictionary<Guid, ExerciseNames>> GetNamesByWorkoutExerciseIdsAsync(IReadOnlyCollection<Guid> workoutExerciseIds)
    {
        if (workoutExerciseIds.Count == 0) return [];

        var ids = workoutExerciseIds.ToList();
        // An explicit join rather than a navigation: WorkoutExercise.ExerciseId carries no
        // foreign key (exercises can be seeded client-side), so there is nothing to navigate.
        var rows = await (
            from we in _context.WorkoutExercises.AsNoTracking()
            where ids.Contains(we.Id)
            join e in _context.Exercise.AsNoTracking() on we.ExerciseId equals e.Id
            select new { WorkoutExerciseId = we.Id, e.Name, e.NameDe })
            .ToListAsync();

        // An inner join can't produce duplicate keys here — Exercise.Id is the primary key —
        // but a workout-exercise row whose ExerciseId resolves to nothing simply drops out,
        // which is what callers' GetValueOrDefault(id, "") already expects.
        return rows.ToDictionary(r => r.WorkoutExerciseId, r => new ExerciseNames(r.Name, Blank(r.NameDe)));
    }

}