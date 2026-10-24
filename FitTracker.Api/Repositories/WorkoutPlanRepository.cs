using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="IWorkoutPlanRepository"/>.</summary>
public class WorkoutPlanRepository : IWorkoutPlanRepository
{
    private readonly AppDbContext _context;

    /// <summary>Initialises a new instance of <see cref="WorkoutPlanRepository"/>.</summary>
    /// <param name="context">The database context.</param>
    public WorkoutPlanRepository(AppDbContext context)
    {
        _context = context;
    }

    /// <inheritdoc/>
    public async Task<List<WorkoutPlan>> GetUserPlansAsync(Guid userId, DateTime? changedSince = null)
    {
        return await _context.WorkoutPlans
            .AsNoTracking()
            .Where(p => p.UserId == userId)
            .ChangedSince(changedSince)
            .Include(p => p.PlanWorkouts)
            .ToListAsync();
    }

    /// <inheritdoc/>
    public async Task<Dictionary<Guid, ActivePlanInfo>> GetActivePlansAsync(IReadOnlyCollection<Guid> userIds)
    {
        if (userIds.Count == 0) return [];

        var ids = userIds.ToList();
        // One query for the names and the ends together: the roster is read for every client at
        // once, and its cost must not grow with them (docs/trainer-console-loading.md).
        var rows = await _context.WorkoutPlans
            .AsNoTracking()
            .Where(p => ids.Contains(p.UserId) && p.IsActive)
            .OrderByDescending(p => p.CreatedAt)
            .Select(p => new
            {
                p.UserId,
                p.Name,
                // Only a Cycle a trainer laid runs out on the trainer's roster.
                LastSession = p.AssignedByTrainerId != null && !p.IsFreeChoice
                    ? p.ScheduledWorkouts.Max(sw => (DateTime?)sw.ScheduledDate)
                    : null,
            })
            .ToListAsync();

        // Folded here rather than in SQL: First() inside a GroupBy projection doesn't
        // translate, and there are only ever a handful of active plans per user.
        return rows
            .GroupBy(r => r.UserId)
            .ToDictionary(g => g.Key, g => new ActivePlanInfo(g.First().Name, g.First().LastSession));
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan?> GetPlanByIdAsync(Guid id, Guid userId)
    {
        return await _context.WorkoutPlans
            .Where(p => p.Id == id && p.UserId == userId)
            .Include(p => p.PlanWorkouts)
            .FirstOrDefaultAsync();
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan> CreatePlanAsync(WorkoutPlan plan)
    {
        _context.WorkoutPlans.Add(plan);
        if (plan.IsActive) await DeactivateOthersAsync(plan.UserId, plan.Id);
        await _context.SaveNewAsync();
        return plan;
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan> CreatePlanWithWorkoutsAsync(
        WorkoutPlan plan, IReadOnlyList<Workout> workouts, IReadOnlyList<Exercise> exerciseCopies,
        IReadOnlyList<ScheduledWorkout>? sessions = null)
    {
        _context.Exercise.AddRange(exerciseCopies);
        _context.WorkoutPlans.Add(plan);
        // A Cycle's sessions are part of the copy, so they are in its one save too: a retry
        // that finds the plan finds its schedule, and never lays it a second time.
        if (sessions != null) _context.ScheduledWorkouts.AddRange(sessions);

        foreach (var workout in workouts)
        {
            // Adding a workout adds the exercises and set templates hanging off it.
            _context.Workouts.Add(workout);
            // Through the DbSet, not the plan's navigation — see ReplacePlanWorkoutsAsync.
            _context.WorkoutPlanWorkouts.Add(new WorkoutPlanWorkout
            {
                Id = Guid.NewGuid(),
                PlanId = plan.Id,
                WorkoutId = workout.Id,
            });
        }

        if (plan.IsActive) await DeactivateOthersAsync(plan.UserId, plan.Id);

        // One save is one transaction: the plan and every day land together or not at all,
        // which is what lets a retried assign treat "the plan exists" as "the copy is whole".
        await _context.SaveNewAsync();
        return plan;
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan?> SetScheduleAsync(
        Guid planId, Guid userId, bool isFreeChoice, DateTime startDay, IReadOnlyList<Guid?> slots, int? durationDays)
    {
        // One transaction, begun before anything is read: the reads decide what the bulk
        // delete removes, and that delete commits on its own otherwise, so a failure after it
        // would leave sessions gone with no tombstone to tell a device.
        await using var transaction = _context.Database.CurrentTransaction == null
            ? await _context.Database.BeginTransactionAsync()
            : null;

        var plan = await _context.WorkoutPlans.FirstOrDefaultAsync(p => p.Id == planId && p.UserId == userId);
        if (plan == null) return null;

        // The state the plan should be in from startDay on. Free choice wants no sessions the
        // trainer laid; the client schedules their own.
        var wanted = isFreeChoice
            ? []
            : CycleCalendar.Days(startDay, slots, startDay, startDay.AddDays(durationDays!.Value))
                .ToDictionary(d => d.Day, d => d.WorkoutId);

        var since = ClientDayWindow.StartOf(startDay);
        var sessions = (await _context.ScheduledWorkouts
                .Where(sw => sw.WorkoutPlanId == planId && sw.ScheduledDate >= since)
                .Select(sw => new
                {
                    sw.Id,
                    sw.ScheduledDate,
                    sw.WorkoutId,
                    Untouched = !sw.IsCompleted && !sw.IsSkipped && !sw.Exercises.Any(e => e.Sets.Any()),
                })
                .ToListAsync())
            .Select(s => (s.Id, Day: ClientDayWindow.DayOf(s.ScheduledDate), s.WorkoutId, s.Untouched))
            .Where(s => s.Day >= startDay)
            .ToList();

        // Only what is wrong goes: a session already where the schedule wants it stays under
        // its id, so sending the same schedule twice changes nothing. Anything trained,
        // skipped or logged against stays whatever the schedule now says.
        var stale = sessions
            .Where(s => s.Untouched && !(wanted.TryGetValue(s.Day, out var workoutId) && workoutId == s.WorkoutId))
            .Select(s => s.Id)
            .ToList();
        var removed = stale.Count == 0 ? [] : await DeleteUntouchedSessionsAsync(userId, stale);

        // A day that still holds one of the plan's sessions gets no second one.
        var held = sessions.Where(s => !removed.Contains(s.Id)).Select(s => s.Day).ToHashSet();
        await AddSessionsAsync(planId, wanted.Where(d => !held.Contains(d.Key)).Select(d => (d.Key, d.Value)));

        plan.IsFreeChoice = isFreeChoice;
        plan.DurationDays = isFreeChoice ? null : durationDays;
        // The Cycle is counted from its start. A Free-choice plan keeps the start and the days
        // it had, so switching back to a Cycle offers the same days in the same rhythm.
        if (!isFreeChoice)
        {
            plan.CyclePatternJson = CycleCalendar.Serialize(slots);
            plan.StartDate = startDay;
        }

        await _context.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        return plan;
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan?> ExtendScheduleAsync(Guid planId, Guid userId, int toDurationDays)
    {
        var plan = await _context.WorkoutPlans.FirstOrDefaultAsync(p => p.Id == planId && p.UserId == userId);
        if (plan == null) return null;

        // An absolute target, not "add N weeks": a retry after a lost answer finds the plan
        // already that long and adds nothing.
        var current = plan.DurationDays ?? 0;
        if (toDurationDays <= current) return plan;

        // shortcut: two extends of one plan at the same instant can both add a day's
        // session (no transaction); the console sends one at a time, so upgrade only if
        // another caller appears.
        var start = ClientDayWindow.DayOf(plan.StartDate);
        // A plan that ran out some time ago is extended from now, not from where it
        // stopped: sessions laid in the past would show up as sessions the client missed.
        // Yesterday's date is as far back as a trainer west of UTC can still be "today".
        var from = start.AddDays(current);
        var earliest = DateTime.UtcNow.Date.AddDays(-1);
        if (from < earliest) from = earliest;
        var since = ClientDayWindow.StartOf(from);
        var held = (await _context.ScheduledWorkouts
                .Where(sw => sw.WorkoutPlanId == planId && sw.ScheduledDate >= since)
                .Select(sw => sw.ScheduledDate)
                .ToListAsync())
            .Select(ClientDayWindow.DayOf)
            .ToHashSet();

        var slots = CycleCalendar.Parse(plan.CyclePatternJson);
        await AddSessionsAsync(planId, CycleCalendar.Days(start, slots, from, start.AddDays(toDurationDays))
            .Where(d => !held.Contains(d.Day)));

        plan.DurationDays = toDurationDays;
        await _context.SaveChangesAsync();
        return plan;
    }

    /// <summary>Adds a session for each day, with an entry for each of its workout's live
    /// exercises, to the pending save.</summary>
    private async Task AddSessionsAsync(Guid planId, IEnumerable<(DateTime Day, Guid WorkoutId)> days)
    {
        var toAdd = days.ToList();
        if (toAdd.Count == 0) return;

        var workoutIds = toAdd.Select(d => d.WorkoutId).Distinct().ToList();
        var entries = (await _context.WorkoutExercises
                .Where(we => workoutIds.Contains(we.WorkoutId) && we.RemovedAt == null)
                .OrderBy(we => we.OrderPosition)
                .Select(we => new { we.WorkoutId, we.Id })
                .ToListAsync())
            .ToLookup(we => we.WorkoutId, we => we.Id);

        foreach (var (day, workoutId) in toAdd)
        {
            _context.ScheduledWorkouts.Add(ScheduledWorkoutRepository.NewSession(workoutId, planId, day, entries[workoutId]));
        }
    }

    /// <summary>Deletes the sessions among <paramref name="ids"/> that nobody has trained,
    /// skipped or logged a set against, and records each one actually deleted as gone.</summary>
    private async Task<List<Guid>> DeleteUntouchedSessionsAsync(Guid userId, List<Guid> ids)
    {
        // The read that chose these is not the delete: the phone can log a set in between,
        // and the cascade would take it with the session. So the delete asks again as it runs.
        var deleted = await _context.ScheduledWorkouts
            .Where(sw => ids.Contains(sw.Id) && !sw.IsCompleted && !sw.IsSkipped && !sw.Exercises.Any(e => e.Sets.Any()))
            .ExecuteDeleteAsync();

        var removed = ids;
        if (deleted < ids.Count)
        {
            var kept = await _context.ScheduledWorkouts.Where(sw => ids.Contains(sw.Id)).Select(sw => sw.Id).ToListAsync();
            removed = [.. ids.Except(kept)];
        }

        // ExecuteDelete bypasses the change tracking the sync feed reads, so the sessions'
        // tombstones are written by hand — only for the ones that went.
        _context.Bury(userId, SyncEntityTypes.ScheduledWorkout, removed);
        return removed;
    }

    /// <summary>Clears <c>IsActive</c> on every other plan of <paramref name="userId"/>, tracked
    /// so the pending <c>SaveChanges</c>/<c>SaveNewAsync</c> call picks the change up and stamps
    /// it through the ordinary change-tracking interceptor — never a second, separate save, and
    /// never <c>ExecuteUpdate</c>, which the interceptor can't see.</summary>
    private async Task DeactivateOthersAsync(Guid userId, Guid keepId)
    {
        var others = await _context.WorkoutPlans
            .Where(p => p.UserId == userId && p.Id != keepId && p.IsActive)
            .ToListAsync();
        foreach (var other in others) other.IsActive = false;
    }

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id) =>
        (await _context.WorkoutPlans.AsNoTracking()
            .Where(p => p.Id == id)
            .Select(p => new { p.UserId })
            .FirstOrDefaultAsync())?.UserId;

    /// <inheritdoc/>
    public async Task<WorkoutPlan?> ReplacePlanWorkoutsAsync(Guid planId, Guid userId, IReadOnlyCollection<Guid> workoutIds)
    {
        var plan = await _context.WorkoutPlans
            .Include(p => p.PlanWorkouts)
            .FirstOrDefaultAsync(p => p.Id == planId && p.UserId == userId);
        if (plan == null) return null;

        var wanted = workoutIds.Distinct().ToList();
        var linkable = (await _context.Workouts
                .Where(w => wanted.Contains(w.Id) && w.UserId == userId)
                .Select(w => w.Id)
                .ToListAsync())
            .ToHashSet();

        // The list is a set of workouts, so a plan holds one link per workout. Keeping every
        // link to a wanted workout was not enough: the batch this replaced stored a link again
        // each time it was sent the same one, so plans already hold twins, and a replace that
        // kept them left the Trainer Console listing the workout twice. The first link to each
        // workout stays; the others go with the links to workouts no longer wanted.
        var linked = new HashSet<Guid>();
        foreach (var link in plan.PlanWorkouts.ToList())
        {
            if (linkable.Contains(link.WorkoutId) && linked.Add(link.WorkoutId)) continue;
            plan.PlanWorkouts.Remove(link);
            _context.WorkoutPlanWorkouts.Remove(link);
        }

        foreach (var workoutId in wanted.Where(id => linkable.Contains(id) && !linked.Contains(id)))
        {
            // Through the DbSet, not the navigation: a row reached only through a navigation
            // with its key already set is taken for an existing one and saved as an UPDATE.
            _context.WorkoutPlanWorkouts.Add(new WorkoutPlanWorkout { Id = Guid.NewGuid(), PlanId = planId, WorkoutId = workoutId });
        }

        await _context.SaveChangesAsync();
        return plan;
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlan?> UpdatePlanAsync(Guid id, Guid userId, WorkoutPlanRequestDto dto, bool actingAsTrainer = false)
    {
        var plan = await _context.WorkoutPlans.FirstOrDefaultAsync(p => p.Id == id && p.UserId == userId);
        if (plan == null) return null;

        plan.Name = dto.Name;
        plan.Description = dto.Description;
        // A trainer plan's schedule is the trainer's (SetScheduleAsync). The phone sends all
        // four of these on every push of the plan — an activation, a rename — from whatever
        // copy it last pulled, so taking them would undo a schedule set since that pull.
        if (actingAsTrainer || plan.AssignedByTrainerId == null)
        {
            plan.StartDate = dto.StartDate;
            plan.CyclePatternJson = dto.CyclePatternJson;
            plan.IsFreeChoice = dto.IsFreeChoice;
            plan.DurationDays = dto.DurationDays;
        }
        // Null means "leave it" — an app built before this field existed sends none, and
        // a request that doesn't mention activation shouldn't silently deactivate a plan.
        if (dto.IsActive is bool active)
        {
            plan.IsActive = active;
            if (active) await DeactivateOthersAsync(userId, id);
        }

        await _context.SaveChangesAsync();
        return plan;
    }

    /// <inheritdoc/>
    public async Task<bool> SetActivePlanAsync(Guid id, Guid userId)
    {
        var plan = await _context.WorkoutPlans.FirstOrDefaultAsync(p => p.Id == id && p.UserId == userId);
        if (plan == null) return false;

        plan.IsActive = true;
        await DeactivateOthersAsync(userId, id);
        await _context.SaveChangesAsync();
        return true;
    }

    /// <inheritdoc/>
    public async Task<PlanDeleteResult> DeletePlanAsync(Guid id, Guid userId, bool actingAsTrainer = false)
    {
        var plan = await _context.WorkoutPlans.FirstOrDefaultAsync(p => p.Id == id && p.UserId == userId);
        if (plan == null) return PlanDeleteResult.NotFound;

        // See WorkoutRepository.DeleteWorkoutAsync for the same check one level down.
        if (!actingAsTrainer && plan.AssignedByTrainerId != null)
        {
            return PlanDeleteResult.AssignedByTrainer;
        }

        // The database detaches the plan's sessions itself (ON DELETE SET NULL), out of
        // sight of the change tracking the sync feed reads. They changed, so they are
        // marked here, in the same transaction as the delete that changes them — by
        // predicate, immediately before it, since a list of their ids read first would miss
        // a session scheduled under the plan in between.
        await using var transaction = _context.Database.CurrentTransaction == null
            ? await _context.Database.BeginTransactionAsync()
            : null;
        await _context.TouchWhereAsync<ScheduledWorkout>(sw => sw.WorkoutPlanId == id, owner: userId);

        _context.WorkoutPlans.Remove(plan);
        await _context.SaveChangesAsync();
        if (transaction != null) await transaction.CommitAsync();
        return PlanDeleteResult.Deleted;
    }

    /// <inheritdoc/>
    public async Task<bool> AddWorkoutToPlanAsync(WorkoutPlanWorkout link, Guid userId)
    {
        var ownsPlan = await _context.WorkoutPlans.AnyAsync(p => p.Id == link.PlanId && p.UserId == userId);
        if (!ownsPlan) return false;

        var ownsWorkout = await _context.Workouts.AnyAsync(w => w.Id == link.WorkoutId && w.UserId == userId);
        if (!ownsWorkout) return false;

        // Adding a workout a plan already holds adds nothing. The batch a shipped app sends
        // is "every link I haven't heard back about", so a retry after a lost response
        // posted the same links again — and each one was stored again.
        var alreadyLinked = await _context.WorkoutPlanWorkouts
            .AnyAsync(l => l.PlanId == link.PlanId && l.WorkoutId == link.WorkoutId);
        if (alreadyLinked) return true;

        _context.WorkoutPlanWorkouts.Add(link);
        await _context.SaveChangesAsync();
        return true;
    }

    /// <inheritdoc/>
    public async Task<bool> RemoveWorkoutFromPlanAsync(Guid planId, Guid workoutId, Guid userId)
    {
        var link = await _context.WorkoutPlanWorkouts
            .FirstOrDefaultAsync(l => l.PlanId == planId && l.WorkoutId == workoutId && l.WorkoutPlan.UserId == userId);
        if (link == null) return false;

        _context.WorkoutPlanWorkouts.Remove(link);
        await _context.SaveChangesAsync();
        return true;
    }
}
