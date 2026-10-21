using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>What the roster shows of a client's active plan: its name, and — only when a
/// trainer laid its schedule as a Cycle — the stored instant of its last session, which is when
/// the plan runs out (<c>docs/trainer-plan-schedules.md</c>). Null for Free choice and for a
/// plan the client built, whose schedule is theirs to run out of.</summary>
public record ActivePlanInfo(string Name, DateTime? LastSessionDate);

/// <summary>Data-access contract for workout plans and their workout membership records.</summary>
public interface IWorkoutPlanRepository
{
    /// <summary>Returns all workout plans belonging to the specified user.</summary>
    /// <param name="userId">The user's ID.</param>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the sync
    /// changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<List<WorkoutPlan>> GetUserPlansAsync(Guid userId, DateTime? changedSince = null);

    /// <summary>Each client's active plan, keyed by client id. Clients with no active plan are
    /// absent.</summary>
    /// <remarks>Where a client somehow holds more than one active plan, the most recently
    /// created wins. Picking the first row the database happened to return, as the roster
    /// used to, meant the label could change between two identical requests.</remarks>
    Task<Dictionary<Guid, ActivePlanInfo>> GetActivePlansAsync(IReadOnlyCollection<Guid> userIds);

    /// <summary>Returns a single workout plan belonging to the specified user, including its member workouts.</summary>
    /// <param name="id">The ID of the plan to retrieve.</param>
    /// <param name="userId">The ID of the user who owns the plan.</param>
    /// <returns>The matching plan, or <c>null</c> if not found.</returns>
    Task<WorkoutPlan?> GetPlanByIdAsync(Guid id, Guid userId);

    /// <summary>Creates and persists a new workout plan.</summary>
    /// <param name="plan">The workout plan entity to persist.</param>
    /// <returns>The newly created workout plan.</returns>
    Task<WorkoutPlan> CreatePlanAsync(WorkoutPlan plan);

    /// <summary>Creates a plan together with its workouts — each with its exercises and their
    /// set templates — and the links between them, in one save. Either all of it is stored or
    /// none of it is, so a plan that exists always holds every day it was created with.</summary>
    /// <remarks>The caller builds the graph: <c>UserId</c>, ids and foreign keys are set on the
    /// rows it passes. When the plan is active, the user's other plans are deactivated in the
    /// same save, as <see cref="CreatePlanAsync"/> does. <paramref name="exerciseCopies"/> are the
    /// not-yet-saved exercises the plan's days use, stored in that same save.</remarks>
    /// <paramref name="sessions"/>, when given, are a Cycle's sessions, stored in that same save.
    Task<WorkoutPlan> CreatePlanWithWorkoutsAsync(
        WorkoutPlan plan, IReadOnlyList<Workout> workouts, IReadOnlyList<Exercise> exerciseCopies,
        IReadOnlyList<ScheduledWorkout>? sessions = null);

    /// <summary>Who owns the plan stored under <paramref name="id"/>, or null when there is
    /// none. Lets a create tell a repeat of its own id from someone else's (see
    /// <c>ClientIds</c>).</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    /// <summary>Makes a plan owned by <paramref name="userId"/> hold exactly the given workouts:
    /// links missing from the list are removed, new ones added. Workouts the caller doesn't
    /// own, or the server doesn't hold, are left out.</summary>
    /// <returns>The plan with its links, or <c>null</c> if the plan isn't found/owned.</returns>
    Task<WorkoutPlan?> ReplacePlanWorkoutsAsync(Guid planId, Guid userId, IReadOnlyCollection<Guid> workoutIds);

    /// <summary>Updates an existing workout plan owned by the specified user.</summary>
    /// <param name="id">The ID of the plan to update.</param>
    /// <param name="userId">The ID of the user who owns the plan.</param>
    /// <param name="dto">The updated plan data.</param>
    /// <param name="actingAsTrainer">Whether the caller is the client's trainer. Anyone else
    /// leaves a trainer plan's schedule fields as they are.</param>
    /// <returns>The updated workout plan, or <c>null</c> if not found.</returns>
    Task<WorkoutPlan?> UpdatePlanAsync(Guid id, Guid userId, WorkoutPlanRequestDto dto, bool actingAsTrainer = false);

    /// <summary>Gives the plan a schedule from <paramref name="startDay"/> (a UTC midnight) on:
    /// Free choice, or a Cycle of <paramref name="slots"/> for <paramref name="durationDays"/>.
    /// Sessions from that day which nobody trained, skipped or logged against are removed
    /// where the schedule doesn't want them, and the ones it wants are added; the same call
    /// twice changes nothing. Null when the user has no such plan.</summary>
    Task<WorkoutPlan?> SetScheduleAsync(
        Guid planId, Guid userId, bool isFreeChoice, DateTime startDay, IReadOnlyList<Guid?> slots, int? durationDays);

    /// <summary>Lengthens a Cycle plan to <paramref name="toDurationDays"/>, adding the
    /// sessions its slots put on the new days and removing nothing. A plan already that long
    /// is returned as it is. Null when the user has no such plan.</summary>
    Task<WorkoutPlan?> ExtendScheduleAsync(Guid planId, Guid userId, int toDurationDays);

    /// <summary>Makes the given plan the user's one active plan, clearing every other one of
    /// theirs in the same save. Used by the Trainer Console's dedicated activate endpoint,
    /// where the request carries only a plan id, not a whole plan body.</summary>
    /// <returns><c>false</c> if the plan isn't found/owned.</returns>
    Task<bool> SetActivePlanAsync(Guid id, Guid userId);

    /// <summary>Deletes a workout plan owned by the specified user. Its days are left in
    /// place — see <c>WorkoutPlanRepository.DeletePlanAsync</c>.</summary>
    /// <param name="id">The ID of the plan to delete.</param>
    /// <param name="userId">The ID of the user who owns the plan.</param>
    /// <param name="actingAsTrainer">True only when the caller is the trainer who assigned
    /// this plan, deleting it via the Trainer Console. False (the default) is every
    /// self-service call, where a plan with a non-null <c>AssignedByTrainerId</c> is not
    /// the caller's to delete.</param>
    /// <returns><see cref="PlanDeleteResult"/> describing the outcome.</returns>
    Task<PlanDeleteResult> DeletePlanAsync(Guid id, Guid userId, bool actingAsTrainer = false);

    /// <summary>Adds a workout to a plan by persisting the join record, if both are owned by the specified user.</summary>
    /// <param name="link">The plan-workout join entity to persist.</param>
    /// <param name="userId">The ID of the user who must own both the plan and the workout.</param>
    /// <returns><c>true</c> if the link exists now — created, or already there; <c>false</c>
    /// if the plan or workout isn't found/owned.</returns>
    Task<bool> AddWorkoutToPlanAsync(WorkoutPlanWorkout link, Guid userId);

    /// <summary>Removes a workout from a plan owned by the specified user by deleting the join record.</summary>
    /// <param name="planId">The ID of the plan.</param>
    /// <param name="workoutId">The ID of the workout to remove.</param>
    /// <param name="userId">The ID of the user who must own the plan.</param>
    /// <returns><c>true</c> if the link was deleted; <c>false</c> if not found or not owned.</returns>
    Task<bool> RemoveWorkoutFromPlanAsync(Guid planId, Guid workoutId, Guid userId);
}
