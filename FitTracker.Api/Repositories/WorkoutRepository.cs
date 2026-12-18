using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IWorkoutRepository"/>.</summary>
public class WorkoutRepository : IWorkoutRepository
{
    private readonly AppDbContext _context;

    /// <summary>Initialises a new instance of <see cref="WorkoutRepository"/>.</summary>
    /// <param name="context">The database context.</param>
    public WorkoutRepository(AppDbContext context)
    {
        _context = context;
    }

    /// <inheritdoc/>
    public async Task<List<Workout>> GetUserWorkoutsAsync(Guid userId, DateTime? changedSince = null)
    {
        // Every exercise entry, retired ones included: logged sets resolve through them, and
        // the sync feed ships this same list for the workouts that changed.
        return await _context.Workouts
            .AsNoTracking()
            .Where(w => w.UserId == userId)
            .ChangedSince(changedSince)
            .Include(w => w.Exercises)
                .ThenInclude(e => e.SetTemplates)
            .ToListAsync();
    }

    /// <inheritdoc/>
    public async Task<Dictionary<Guid, string>> GetNamesByIdsAsync(IReadOnlyCollection<Guid> workoutIds)
    {
        if (workoutIds.Count == 0) return [];

        var ids = workoutIds.ToList();
        var rows = await _context.Workouts
            .AsNoTracking()
            .Where(w => ids.Contains(w.Id))
            .Select(w => new { w.Id, w.Name })
            .ToListAsync();

        return rows.ToDictionary(r => r.Id, r => r.Name);
    }

    /// <inheritdoc/>
    public async Task<List<WorkoutExercise>> GetExercisesByIdsAsync(IReadOnlyCollection<Guid> workoutExerciseIds)
    {
        if (workoutExerciseIds.Count == 0) return [];

        var ids = workoutExerciseIds.ToList();
        return await _context.WorkoutExercises
            .AsNoTracking()
            .Where(e => ids.Contains(e.Id))
            .Include(e => e.SetTemplates)
            .ToListAsync();
    }

    /// <inheritdoc/>
    public async Task<Workout?> GetWorkoutByIdAsync(Guid id, Guid userId)
    {
        return await _context.Workouts
            .Where(w => w.Id == id && w.UserId == userId)
            .Include(w => w.Exercises)
                .ThenInclude(e => e.SetTemplates)
            .FirstOrDefaultAsync();
    }

    /// <inheritdoc/>
    public async Task<Workout> CreateWorkoutAsync(Workout workout)
    {
        _context.Workouts.Add(workout);
        await _context.SaveNewAsync();
        return workout;
    }

    /// <inheritdoc/>
    public async Task<Guid?> GetWorkoutOwnerAsync(Guid id) =>
        (await _context.Workouts.AsNoTracking()
            .Where(w => w.Id == id)
            .Select(w => new { w.UserId })
            .FirstOrDefaultAsync())?.UserId;

    /// <inheritdoc/>
    public async Task<Guid?> GetWorkoutExerciseOwnerAsync(Guid id) =>
        (await _context.WorkoutExercises.AsNoTracking()
            .Where(e => e.Id == id)
            .Select(e => new { e.Workout.UserId })
            .FirstOrDefaultAsync())?.UserId;

    /// <inheritdoc/>
    public async Task<Workout?> UpdateWorkoutAsync(Guid id, Guid userId, WorkoutRequestDto dto)
    {
        var workout = await _context.Workouts.FirstOrDefaultAsync(w => w.Id == id && w.UserId == userId);
        if (workout == null) return null;

        workout.Name = dto.Name;
        workout.Description = dto.Description;
        workout.Difficulty = dto.Difficulty;
        workout.EstimatedDurationMinutes = dto.EstimatedDurationMinutes;
        workout.IsTemplate = dto.IsTemplate;
        workout.ScheduledDate = dto.ScheduledDate;
        workout.Color = dto.Color;

        await _context.SaveChangesAsync();
        return workout;
    }

    /// <inheritdoc/>
    public async Task<WorkoutDeleteResult> DeleteWorkoutAsync(Guid id, Guid userId, bool actingAsTrainer = false)
    {
        var workout = await _context.Workouts.FirstOrDefaultAsync(w => w.Id == id && w.UserId == userId);
        if (workout == null) return WorkoutDeleteResult.NotFound;

        // A trainer's own delete (actingAsTrainer, reached only via TrainerWorkoutBuilderService
        // after it has already checked IsActiveTrainerOfAsync) bypasses this: the trainer is
        // removing their own prescription. Every other caller is the workout's owner acting
        // for themselves, and a workout their trainer assigned is not theirs to remove.
        if (!actingAsTrainer && workout.AssignedByTrainerId != null)
        {
            return WorkoutDeleteResult.AssignedByTrainer;
        }

        // One transaction, begun before anything is read: the reads below decide what the
        // bulk statements delete and stamp, and the bulk delete commits on its own otherwise,
        // so a failure after it would leave sessions gone with no tombstone to tell a device.
        await using var transaction = _context.Database.CurrentTransaction == null
            ? await _context.Database.BeginTransactionAsync()
            : null;

        // Same restricted foreign key that DeleteWorkoutExerciseAsync had to learn about,
        // one level up: ScheduledWorkouts points here with Restrict, so removing a workout
        // the user had ever scheduled threw a foreign-key violation. The client saw a 500,
        // deleted its own copy anyway, and the workout stayed on the server — where a full
        // pull, which only happens once the local tables have been emptied, put it back.
        var sessions = await _context.ScheduledWorkouts
            .Where(sw => sw.WorkoutId == id)
            .Select(sw => new { sw.Id, HasLoggedSets = sw.Exercises.Any(e => e.Sets.Any()) })
            .ToListAsync();

        // A session with sets logged against it is real training history. There is no
        // RemovedAt on Workout to retire the workout behind, the way there is one level
        // down on WorkoutExercise, so the workout stays — and saying so plainly beats a
        // 500 the client retries until the end of time.
        if (sessions.Any(s => s.HasLoggedSets))
        {
            return WorkoutDeleteResult.HasLoggedHistory;
        }

        // Everything left is a placeholder — a date the plan generated, or one still in
        // the future, that nobody ever performed. Nothing is lost by dropping it, and
        // dropping it is what releases the foreign key.
        var emptySessionIds = sessions.Select(s => s.Id).ToList();
        if (emptySessionIds.Count > 0)
        {
            // The check above is a read, and the client's phone can log a set against one
            // of these sessions between it and this statement; the cascade would then delete
            // that set with the session. So the delete asks again, row by row, as it runs.
            var deleted = await _context.ScheduledWorkouts
                .Where(sw => emptySessionIds.Contains(sw.Id) && !sw.Exercises.Any(e => e.Sets.Any()))
                .ExecuteDeleteAsync();

            // Only the sessions actually deleted get tombstones: telling a device to delete
            // one that gained a set would delete that set on the device.
            var removed = emptySessionIds;
            if (deleted < emptySessionIds.Count)
            {
                var kept = await _context.ScheduledWorkouts
                    .Where(sw => emptySessionIds.Contains(sw.Id))
                    .Select(sw => sw.Id)
                    .ToListAsync();
                removed = [.. emptySessionIds.Except(kept)];
            }

            // ExecuteDelete bypasses the change tracker, which would otherwise re-assert
            // these rows during the SaveChanges below — and it bypasses the change
            // tracking the sync feed reads, so the sessions' tombstones are written by hand.
            DetachTracked<ScheduledWorkout>(sw => removed.Contains(sw.Id));
            _context.Bury(userId, SyncEntityTypes.ScheduledWorkout, removed);

            if (removed.Count < emptySessionIds.Count)
            {
                // A session gained a set since the check: the workout has history now, and
                // stays. The placeholders that did go are recorded as gone.
                await _context.SaveChangesAsync();
                if (transaction != null) await transaction.CommitAsync();
                return WorkoutDeleteResult.HasLoggedHistory;
            }
        }

        // Plans listing the workout lose it to the database's cascade on their links, which
        // the change tracking never sees; they changed, so they are marked here — by
        // predicate, immediately before the delete, so a plan that linked the workout after
        // anything above was read is marked too.
        await _context.TouchWhereAsync<WorkoutPlan>(p => p.PlanWorkouts.Any(l => l.WorkoutId == id), owner: userId);

        _context.Workouts.Remove(workout);
        await _context.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        return WorkoutDeleteResult.Deleted;
    }

    /// <inheritdoc/>
    public async Task<WorkoutExercise?> AddExerciseToWorkoutAsync(WorkoutExercise we, Guid userId)
    {
        var ownsWorkout = await _context.Workouts.AnyAsync(w => w.Id == we.WorkoutId && w.UserId == userId);
        if (!ownsWorkout) return null;

        // Adding an exercise is idempotent per slot. Every caller of this is a sync push,
        // and a push whose response was lost still committed here — so the client retried
        // with a row it thought had never arrived, and the workout grew a second copy of
        // the same exercise. Returning the row that already occupies the slot hands the
        // client the ID it was missing instead, which is what it needed all along.
        //
        // OrderPosition is part of the key because a workout may legitimately contain the
        // same movement more than once — a superset pairing it with itself — and those
        // instances are distinguishable only by position. Two entries sharing the exercise
        // *and* the slot are not. Retired entries are excluded: re-adding a movement the
        // user removed should give them a fresh row, not resurrect the old one.
        var existing = await _context.WorkoutExercises.FirstOrDefaultAsync(e =>
            e.WorkoutId == we.WorkoutId &&
            e.ExerciseId == we.ExerciseId &&
            e.OrderPosition == we.OrderPosition &&
            e.RemovedAt == null);
        if (existing != null) return existing;
        if (await IsAnotherUsersExerciseAsync(we.ExerciseId, userId)) return null;

        _context.WorkoutExercises.Add(we);
        await _context.SaveNewAsync();
        return we;
    }

    /// <summary>Whether <paramref name="exerciseId"/> is a custom exercise in someone else's
    /// library (FF-SEC-012).</summary>
    /// <remarks>
    /// Only an exercise that exists and has another owner is refused. A built-in has no owner.
    /// An id the server has never seen is stored as before: the column has no foreign key,
    /// because built-ins are seeded on the device and may not exist here. A trainer's write
    /// arrives with the client's id and the client's copy of the trainer's exercise
    /// (docs/trainer-workout-builder.md). So nothing a device or the console sends is refused;
    /// a refused push would hold the workout on the phone for good (docs/mobile-data-usage.md).
    /// </remarks>
    private Task<bool> IsAnotherUsersExerciseAsync(Guid exerciseId, Guid userId) =>
        _context.Exercise.AnyAsync(e => e.Id == exerciseId && e.UserId != null && e.UserId != userId);

    /// <inheritdoc/>
    public async Task<WorkoutExercise?> UpdateWorkoutExerciseAsync(Guid weId, Guid userId, WorkoutExerciseRequestDto dto)
    {
        var we = await _context.WorkoutExercises
            .Include(e => e.Workout)
            .FirstOrDefaultAsync(e => e.Id == weId && e.Workout.UserId == userId);
        if (we == null) return null;
        // Checked when it is introduced, not each time it is carried: most updates keep the exercise.
        if (we.ExerciseId != dto.ExerciseId && await IsAnotherUsersExerciseAsync(dto.ExerciseId, userId)) return null;

        we.ExerciseId = dto.ExerciseId;
        we.OrderPosition = dto.OrderPosition;
        we.Notes = dto.Notes;
        we.SupersetGroupId = dto.SupersetGroupId;

        await _context.SaveChangesAsync();
        return we;
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteWorkoutExerciseAsync(Guid weId, Guid userId)
    {
        var we = await _context.WorkoutExercises
            .Include(e => e.Workout)
            .FirstOrDefaultAsync(e => e.Id == weId && e.Workout.UserId == userId);
        if (we == null) return false;
        if (we.RemovedAt != null) return true;

        // Scheduling a workout stamps a ScheduledWorkoutExercise row per exercise, and
        // that row holds a restricted foreign key back here. Plainly removing the
        // exercise therefore failed with a foreign-key violation for any workout the
        // user had ever scheduled — the client's DELETE 500'd, the exercise stayed in
        // the workout server-side, and every session generated afterwards carried it
        // again as an entry nobody logged anything against.
        //
        // One transaction, begun before the read, so the sessions below are marked changed
        // if and only if they lose their entries.
        await using var transaction = _context.Database.CurrentTransaction == null
            ? await _context.Database.BeginTransactionAsync()
            : null;

        var scheduledEntries = await _context.ScheduledWorkoutExercises
            .Where(e => e.WorkoutExerciseId == weId)
            .Select(e => new { e.Id, e.ScheduledWorkoutId, HasLoggedSets = e.Sets.Any() })
            .ToListAsync();

        // Entries with nothing logged are placeholders for a session that was never
        // performed, or one still in the future. Nothing is lost by dropping them.
        var emptyEntries = scheduledEntries.Where(e => !e.HasLoggedSets).ToList();
        var emptyEntryIds = emptyEntries.Select(e => e.Id).ToList();
        var allEmptyGone = true;
        if (emptyEntryIds.Count > 0)
        {
            // "Nothing logged" was a read; a set pushed since would go with its entry in the
            // cascade. The delete asks again as it runs, and an entry that gained a set in
            // between stays — which makes the exercise one with history, retired below.
            var deleted = await _context.ScheduledWorkoutExercises
                .Where(e => emptyEntryIds.Contains(e.Id) && !e.Sets.Any())
                .ExecuteDeleteAsync();
            allEmptyGone = deleted == emptyEntryIds.Count;

            // ExecuteDelete goes straight to the database and leaves the change tracker
            // believing those rows are still there. Anything already tracking one would
            // otherwise take part in the SaveChanges below and re-assert a row that no
            // longer exists. (One that survived is only forgotten, which is harmless.)
            DetachTracked<ScheduledWorkoutExercise>(e => emptyEntryIds.Contains(e.Id));

            // The change tracking the sync feed reads never saw that delete either, and each
            // of those sessions just lost an exercise. One that kept its entry is stamped
            // for nothing and sent again unchanged, which is harmless.
            await _context.TouchAsync<ScheduledWorkout>(emptyEntries.Select(e => e.ScheduledWorkoutId).ToList(), owner: userId);
        }

        if (scheduledEntries.Count == emptyEntryIds.Count && allEmptyGone)
        {
            // Nothing references the exercise any more, so it can go for good.
            _context.WorkoutExercises.Remove(we);
        }
        else
        {
            // Sets were logged against it in past sessions. Deleting the row would take
            // that history with it, so retire the exercise instead: it stops being part
            // of the workout, but stays resolvable for the sessions that used it.
            we.RemovedAt = DateTime.UtcNow;
        }

        await _context.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        return true;
    }

    /// <inheritdoc/>
    public async Task<WorkoutSetTemplate?> AddSetTemplateAsync(WorkoutSetTemplate t, Guid userId)
    {
        var ownsExercise = await _context.WorkoutExercises
            .AnyAsync(e => e.Id == t.WorkoutExerciseId && e.Workout.UserId == userId);
        if (!ownsExercise) return null;

        _context.WorkoutSetTemplates.Add(t);
        await _context.SaveChangesAsync();
        return t;
    }

    /// <inheritdoc/>
    public async Task<List<WorkoutSetTemplate>?> ReplaceSetTemplatesAsync(Guid workoutExerciseId, Guid userId, List<WorkoutSetTemplate> templates)
    {
        var workout = await _context.WorkoutExercises
            .Where(e => e.Id == workoutExerciseId && e.Workout.UserId == userId)
            .Select(e => (Guid?)e.WorkoutId)
            .FirstOrDefaultAsync();
        if (workout is not { } workoutId) return null;

        // The templates keep the ids they were sent with (the app mints them), so an id may
        // already be stored: under this exercise, which the replace removes anyway; under
        // another of the caller's exercises, which means the app moved it, so it goes from
        // there too; or under someone else's, which is not the caller's to take. One
        // transaction, as ReplaceSetsAsync has always had: without it a failed insert left
        // the exercise with no prescription at all, and two requests replacing the same list
        // at once could interleave their deletes and inserts into both lists.
        //
        // The loaded list matters here in particular: the Workout Builder's update path reads
        // the workout, replaces its sets and reads it again in one request, and the second
        // read reuses the same tracked WorkoutExercise, whose SetTemplates would otherwise
        // still hold the deleted rows beside the new ones.
        await _context.ReplaceListAsync<WorkoutSetTemplate, Workout>(
            templates,
            t => t.Id,
            inList: t => t.WorkoutExerciseId == workoutExerciseId,
            ownedByCaller: t => t.WorkoutExercise.Workout.UserId == userId,
            listRoot: workoutId,
            rootOf: t => t.WorkoutExercise.WorkoutId,
            loadedList: () => _context.ChangeTracker.Entries<WorkoutExercise>()
                .FirstOrDefault(e => e.Entity.Id == workoutExerciseId)
                ?.Entity.SetTemplates,
            owner: userId);
        return templates;
    }

    /// <inheritdoc/>
    public async Task<WorkoutSetTemplate?> UpdateSetTemplateAsync(Guid id, Guid userId, WorkoutSetTemplateRequestDto dto)
    {
        var template = await _context.WorkoutSetTemplates
            .Include(t => t.WorkoutExercise)
                .ThenInclude(e => e.Workout)
            .FirstOrDefaultAsync(t => t.Id == id && t.WorkoutExercise.Workout.UserId == userId);
        if (template == null) return null;

        template.SetNumber = dto.SetNumber;
        template.TargetReps = dto.TargetReps;
        template.TargetWeight = dto.TargetWeight;
        template.OrderPosition = dto.OrderPosition;

        await _context.SaveChangesAsync();
        return template;
    }

    /// <summary>Drops the change tracker's copies of entities a bulk delete has already
    /// removed from the database, so a later SaveChanges doesn't act on them.</summary>
    private void DetachTracked<T>(Func<T, bool> match) where T : class
    {
        var stale = _context.ChangeTracker.Entries<T>()
            .Where(e => match(e.Entity))
            .ToList();
        foreach (var entry in stale) entry.State = EntityState.Detached;
    }

    /// <inheritdoc/>
    public async Task<HashSet<Guid>> GetWorkoutExerciseIdsWithLoggedSetsAsync(IReadOnlyCollection<Guid> workoutExerciseIds)
    {
        if (workoutExerciseIds.Count == 0) return [];

        var ids = workoutExerciseIds.ToList();
        return (await _context.ScheduledWorkoutExercises
            .Where(e => ids.Contains(e.WorkoutExerciseId) && e.Sets.Any())
            .Select(e => e.WorkoutExerciseId)
            .Distinct()
            .ToListAsync())
            .ToHashSet();
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteSetTemplateAsync(Guid id, Guid userId)
    {
        var template = await _context.WorkoutSetTemplates
            .Include(t => t.WorkoutExercise)
                .ThenInclude(e => e.Workout)
            .FirstOrDefaultAsync(t => t.Id == id && t.WorkoutExercise.Workout.UserId == userId);
        if (template == null) return false;

        _context.WorkoutSetTemplates.Remove(template);
        await _context.SaveChangesAsync();
        return true;
    }
}
