using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ITrainerWorkoutBuilderService"/> and docs/trainer-workout-builder.md.</summary>
public class TrainerWorkoutBuilderService(
    ITrainerClientService trainerClientService,
    IWorkoutPlanService workoutPlanService,
    IScheduledWorkoutService scheduledWorkoutService,
    IExerciseService exerciseService,
    IWorkoutService workoutService) : ITrainerWorkoutBuilderService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;
    private readonly IExerciseService _exerciseService = exerciseService;
    private readonly IWorkoutService _workoutService = workoutService;

    /// <inheritdoc/>
    public async Task<WorkoutPlanResponseDto?> CreateClientWorkoutPlanAsync(Guid trainerId, Guid clientId, WorkoutPlanRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _workoutPlanService.CreatePlanAsync(dto, clientId, assignedByTrainerId: trainerId);
    }

    /// <inheritdoc/>
    public async Task<WorkoutPlanResponseDto?> UpdateClientWorkoutPlanAsync(Guid trainerId, Guid clientId, Guid planId, WorkoutPlanRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _workoutPlanService.UpdatePlanAsync(planId, clientId, dto);
    }

    /// <inheritdoc/>
    public async Task<TrainerWorkoutStatus> ActivateClientWorkoutPlanAsync(Guid trainerId, Guid clientId, Guid planId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return TrainerWorkoutStatus.NotPermitted;

        var activated = await _workoutPlanService.SetActivePlanAsync(planId, clientId);
        return activated ? TrainerWorkoutStatus.Ok : TrainerWorkoutStatus.NotFound;
    }

    /// <inheritdoc/>
    public async Task<TrainerWorkoutStatus> DeleteClientWorkoutPlanAsync(Guid trainerId, Guid clientId, Guid planId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return TrainerWorkoutStatus.NotPermitted;

        var result = await _workoutPlanService.DeletePlanAsync(planId, clientId, actingAsTrainer: true);
        return result switch
        {
            PlanDeleteResult.Deleted => TrainerWorkoutStatus.Ok,
            _ => TrainerWorkoutStatus.NotFound,
        };
    }

    // ── Workout Builder: create/edit a client's workouts ────────────────────

    /// <inheritdoc/>
    public async Task<List<ClientWorkoutDto>?> GetClientWorkoutsAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        var workouts = await _workoutService.GetUserWorkoutsAsync(clientId);
        var plans = await _workoutPlanService.GetUserPlansAsync(clientId);
        var allExercises = workouts.SelectMany(w => w.Exercises).ToList();
        var names = await ExerciseNamesForAsync(allExercises);
        var loggedIds = await LoggedWorkoutExerciseIdsForAsync(allExercises);

        return [.. workouts.Select(w => ToClientWorkoutDto(w, plans, names, loggedIds))];
    }

    /// <inheritdoc/>
    public async Task<List<ClientExerciseOptionDto>?> GetClientExerciseLibraryAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // System exercises + whatever the client already owns, including any earlier copies
        // of the trainer's own exercises.
        var clientVisible = await _exerciseService.GetAllExercisesAsync(clientId);
        // The trainer's own, offered alongside so they can prescribe something they haven't
        // given this specific client yet. If they already have — a copy with a different id
        // — both the original and the copy show up; that's a minor picker duplication, not
        // an incorrect one, and resolving it needs the copy's provenance in a DTO nothing
        // else reads, which isn't worth the surface for a cosmetic dedupe.
        var trainerOwned = (await _exerciseService.GetAllExercisesAsync(trainerId))
            .Where(e => e.UserId == trainerId);

        var byId = new Dictionary<Guid, ExerciseResponseDto>();
        foreach (var e in clientVisible) byId[e.id] = e;
        foreach (var e in trainerOwned) byId.TryAdd(e.id, e);

        // Where a demo for each exercise is filed. The client's own copy of a trainer's exercise
        // answers with the trainer's original, but only when the original really is this
        // trainer's: a copy of someone else's exercise answers null.
        var trainerOwnedIds = trainerOwned.Select(e => e.id).ToHashSet();
        var clientOwnedIds = byId.Values.Where(e => e.UserId == clientId).Select(e => e.id).ToList();
        var sources = await _exerciseService.GetSourceExerciseIdsAsync(clientOwnedIds);

        Guid? MediaExerciseIdFor(ExerciseResponseDto e)
        {
            if (e.UserId == null || e.UserId == trainerId) return e.id;
            if (e.UserId == clientId && sources.TryGetValue(e.id, out var source) && trainerOwnedIds.Contains(source))
                return source;
            return null;
        }

        return [.. byId.Values
            .OrderBy(e => e.Name, StringComparer.OrdinalIgnoreCase)
            .Select(e => new ClientExerciseOptionDto
            {
                MediaExerciseId = MediaExerciseIdFor(e),
                Id = e.id,
                Name = e.Name,
                NameDe = e.NameDe,
                Description = e.Description,
                DescriptionDe = e.DescriptionDe,
                Type = e.Type,
                TargetMuscleGroups = e.TargetMuscleGroups,
                ImageUrl = e.ImageUrl,
                IsTrainerOwned = e.UserId == trainerId,
            })];
    }

    /// <inheritdoc/>
    public async Task<ExerciseResponseDto?> CreateTrainerExerciseAsync(Guid trainerId, Guid clientId, ExerciseRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        dto.IsCustom = true;
        return await _exerciseService.CreateExercise(dto, trainerId);
    }

    /// <inheritdoc/>
    public async Task<TrainerWorkoutResult> CreateClientWorkoutAsync(Guid trainerId, Guid clientId, ClientWorkoutRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return new TrainerWorkoutResult(TrainerWorkoutStatus.NotPermitted);

        // Validated before anything is created, so a bad plan id can't leave an orphan
        // workout behind.
        if (dto.PlanId is Guid requestedPlanId)
        {
            var plan = await _workoutPlanService.GetPlanByIdAsync(requestedPlanId, clientId);
            if (plan == null) return new TrainerWorkoutResult(TrainerWorkoutStatus.NotFound);
        }

        var (unknownIds, resolvedExerciseIds) = await _exerciseService.ResolvePrescriptionAsync(
            trainerId, clientId, dto.Exercises.Select(e => e.ExerciseId));
        if (unknownIds.Count > 0)
        {
            return new TrainerWorkoutResult(TrainerWorkoutStatus.UnknownExercise, UnknownExerciseIds: unknownIds);
        }

        var workout = await _workoutService.CreateWorkoutAsync(new WorkoutRequestDto
        {
            Name = dto.Name,
            Description = dto.Description,
            Difficulty = dto.Difficulty,
            EstimatedDurationMinutes = dto.EstimatedDurationMinutes,
            IsTemplate = true,
        }, clientId, assignedByTrainerId: trainerId);

        if (dto.PlanId is Guid planId)
        {
            await _workoutPlanService.AddWorkoutToPlanAsync(planId, workout.Id, clientId);
        }

        await ApplyExercisePrescriptionAsync(clientId, workout.Id, [], dto.Exercises, resolvedExerciseIds);

        var saved = await LoadClientWorkoutDtoAsync(clientId, workout.Id);
        return new TrainerWorkoutResult(TrainerWorkoutStatus.Ok, saved);
    }

    /// <inheritdoc/>
    public async Task<TrainerWorkoutResult> UpdateClientWorkoutAsync(Guid trainerId, Guid clientId, Guid workoutId, ClientWorkoutRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return new TrainerWorkoutResult(TrainerWorkoutStatus.NotPermitted);

        var existingWorkout = await _workoutService.GetWorkoutByIdAsync(workoutId, clientId);
        if (existingWorkout == null) return new TrainerWorkoutResult(TrainerWorkoutStatus.NotFound);

        var (unknownIds, resolvedExerciseIds) = await _exerciseService.ResolvePrescriptionAsync(
            trainerId, clientId, dto.Exercises.Select(e => e.ExerciseId));
        if (unknownIds.Count > 0)
        {
            return new TrainerWorkoutResult(TrainerWorkoutStatus.UnknownExercise, UnknownExerciseIds: unknownIds);
        }

        await _workoutService.UpdateWorkoutAsync(workoutId, clientId, new WorkoutRequestDto
        {
            Name = dto.Name,
            Description = dto.Description,
            Difficulty = dto.Difficulty,
            EstimatedDurationMinutes = dto.EstimatedDurationMinutes,
            IsTemplate = true,
        });

        var existingLive = existingWorkout.Exercises.Where(e => e.RemovedAt == null).ToList();
        await ApplyExercisePrescriptionAsync(clientId, workoutId, existingLive, dto.Exercises, resolvedExerciseIds);

        var saved = await LoadClientWorkoutDtoAsync(clientId, workoutId);
        return new TrainerWorkoutResult(TrainerWorkoutStatus.Ok, saved);
    }

    /// <inheritdoc/>
    public async Task<TrainerWorkoutStatus> DeleteClientWorkoutAsync(Guid trainerId, Guid clientId, Guid workoutId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return TrainerWorkoutStatus.NotPermitted;

        var result = await _workoutService.DeleteWorkoutAsync(workoutId, clientId, actingAsTrainer: true);
        return result switch
        {
            WorkoutDeleteResult.Deleted => TrainerWorkoutStatus.Ok,
            WorkoutDeleteResult.HasLoggedHistory => TrainerWorkoutStatus.HasLoggedHistory,
            _ => TrainerWorkoutStatus.NotFound,
        };
    }

    /// <inheritdoc/>
    public async Task<int?> ScheduleClientPlanAsync(Guid trainerId, Guid clientId, Guid planId, IReadOnlyList<string> cyclePattern, int durationWeeks)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        if (cyclePattern.Count == 0 || durationWeeks <= 0) return 0;

        var plan = await _workoutPlanService.GetPlanByIdAsync(planId, clientId);
        if (plan == null) return null;

        // Cycle entries that don't name one of the client's workouts are rest days: there is
        // nothing to schedule for them, so they're skipped rather than requiring a synthetic
        // "Rest Day" workout the way the trainee's own client-side create flow does.
        //
        // Names are not unique: assigning one programme to a client twice leaves two
        // workouts called "Push". A name resolves to the plan's own workout of that name, and
        // only then to another of the client's, so scheduling one plan never throws on a
        // twin and never reaches into a different plan's day when its own has the name.
        var planWorkoutIds = plan.WorkoutIds.ToHashSet();
        var workoutIdByName = (await _workoutService.GetUserWorkoutsAsync(clientId))
            .GroupBy(w => w.Name)
            .ToDictionary(g => g.Key, g => (g.FirstOrDefault(w => planWorkoutIds.Contains(w.Id)) ?? g.First()).Id);

        // A plan's start is a day marker like any other, so take its day rather than its
        // instant's UTC date, which for a device-written local midnight is the day before.
        var startDate = ClientDayWindow.DayOf(plan.StartDate);
        var totalDays = durationWeeks * 7;
        var rangeEnd = startDate.AddDays(totalDays);

        // Additive only: a date already scheduled for this plan is left untouched. The
        // client's sync pull has no path for deleting a scheduled session the server stops
        // reporting, so regenerating over an existing one would either leave a duplicate or
        // silently orphan whichever copy the device already pulled.
        var (rangeFrom, rangeTo) = ClientDayWindow.ForRange(startDate, rangeEnd.AddDays(-1));
        var alreadyScheduled = (await _scheduledWorkoutService.GetUserScheduledWorkoutsInRangeAsync(clientId, rangeFrom, rangeTo))
            .Where(s => s.WorkoutPlanId == planId)
            .Select(s => ClientDayWindow.DayOf(s.ScheduledDate))
            .ToHashSet();

        var created = 0;
        for (var day = 0; day < totalDays; day++)
        {
            var date = startDate.AddDays(day);
            if (alreadyScheduled.Contains(date)) continue;

            var workoutName = cyclePattern[day % cyclePattern.Count];
            if (!workoutIdByName.TryGetValue(workoutName, out var workoutId)) continue;

            var result = await _scheduledWorkoutService.CreateScheduledWorkoutAsync(new ScheduledWorkoutRequestDto
            {
                WorkoutId = workoutId,
                WorkoutPlanId = planId,
                ScheduledDate = date,
            }, clientId);
            if (result != null) created++;
        }

        return created;
    }

    /// <summary>Applies one prescription diff onto a workout's live exercises: an incoming
    /// entry that keeps both its id and its exercise is updated in place, everything else is
    /// added fresh (a genuinely new entry, or the replacement half of a swap), and whatever
    /// was live before and isn't accounted for afterwards is removed — via
    /// <see cref="IWorkoutService.DeleteWorkoutExerciseAsync"/>, which already retires rather
    /// than deletes an entry the client has logged sets against.</summary>
    private async Task ApplyExercisePrescriptionAsync(
        Guid clientId,
        Guid workoutId,
        List<WorkoutExerciseResponseDto> existingLive,
        List<ClientWorkoutExerciseRequestDto> incoming,
        Dictionary<Guid, Guid> resolvedExerciseIds)
    {
        var existingById = existingLive.ToDictionary(e => e.Id);
        var keptIds = new HashSet<Guid>();

        for (var i = 0; i < incoming.Count; i++)
        {
            var entry = incoming[i];
            var resolvedExerciseId = resolvedExerciseIds[entry.ExerciseId];

            var isKeep = entry.Id is Guid existingWeId
                && existingById.TryGetValue(existingWeId, out var existing)
                && existing.ExerciseId == resolvedExerciseId;

            Guid targetWeId;
            if (isKeep)
            {
                targetWeId = entry.Id!.Value;
                await _workoutService.UpdateWorkoutExerciseAsync(targetWeId, clientId, new WorkoutExerciseRequestDto
                {
                    ExerciseId = resolvedExerciseId,
                    OrderPosition = i,
                    Notes = entry.Notes,
                    SupersetGroupId = entry.SupersetGroupId,
                });
            }
            else
            {
                // A brand-new entry, or the replacement half of a swap — either way the old
                // row at entry.Id (if any) is simply not added to keptIds, so the cleanup
                // pass below removes it.
                var created = await _workoutService.AddExerciseToWorkoutAsync(workoutId, clientId, new WorkoutExerciseRequestDto
                {
                    ExerciseId = resolvedExerciseId,
                    OrderPosition = i,
                    Notes = entry.Notes,
                    SupersetGroupId = entry.SupersetGroupId,
                });
                targetWeId = created!.Id;
            }

            keptIds.Add(targetWeId);

            var setDtos = entry.TargetReps.Select((reps, idx) => new WorkoutSetTemplateRequestDto
            {
                SetNumber = idx + 1,
                TargetReps = reps,
                OrderPosition = idx,
            }).ToList();
            await _workoutService.ReplaceSetTemplatesAsync(targetWeId, clientId, setDtos);
        }

        foreach (var goneId in existingById.Keys.Except(keptIds))
        {
            await _workoutService.DeleteWorkoutExerciseAsync(goneId, clientId);
        }
    }

    private async Task<ClientWorkoutDto?> LoadClientWorkoutDtoAsync(Guid clientId, Guid workoutId)
    {
        var workout = await _workoutService.GetWorkoutByIdAsync(workoutId, clientId);
        if (workout == null) return null;

        var plans = await _workoutPlanService.GetUserPlansAsync(clientId);
        var names = await ExerciseNamesForAsync(workout.Exercises);
        var loggedIds = await LoggedWorkoutExerciseIdsForAsync(workout.Exercises);
        return ToClientWorkoutDto(workout, plans, names, loggedIds);
    }

    private Task<Dictionary<Guid, string>> ExerciseNamesForAsync(IEnumerable<WorkoutExerciseResponseDto> exercises) =>
        _exerciseService.GetNamesByIdsAsync(
            [.. exercises.Where(e => e.RemovedAt == null).Select(e => e.ExerciseId).Distinct()]);

    /// <summary>Which of a workout's live exercise entries have at least one logged set
    /// against them — the input <see cref="FoldDuplicateExerciseSlots"/> needs to pick the
    /// right survivor out of a duplicated slot.</summary>
    private Task<HashSet<Guid>> LoggedWorkoutExerciseIdsForAsync(IEnumerable<WorkoutExerciseResponseDto> exercises) =>
        _workoutService.GetWorkoutExerciseIdsWithLoggedSetsAsync(
            [.. exercises.Where(e => e.RemovedAt == null).Select(e => e.Id).Distinct()]);

    private static ClientWorkoutDto ToClientWorkoutDto(
        WorkoutResponseDto workout,
        List<WorkoutPlanResponseDto> plans,
        Dictionary<Guid, string> exerciseNames,
        HashSet<Guid> loggedWorkoutExerciseIds) => new()
    {
        Id = workout.Id,
        Name = workout.Name,
        Description = workout.Description,
        Difficulty = workout.Difficulty,
        EstimatedDurationMinutes = workout.EstimatedDurationMinutes,
        PlanIds = [.. plans.Where(p => p.WorkoutIds.Contains(workout.Id)).Select(p => p.Id)],
        Exercises = [.. FoldDuplicateExerciseSlots(workout.Exercises, exerciseNames, loggedWorkoutExerciseIds)
            .OrderBy(e => e.OrderPosition)
            .Select(e => new ClientWorkoutExerciseDto
            {
                Id = e.Id,
                ExerciseId = e.ExerciseId,
                ExerciseName = exerciseNames.GetValueOrDefault(e.ExerciseId, ""),
                OrderPosition = e.OrderPosition,
                Notes = e.Notes,
                SupersetGroupId = e.SupersetGroupId,
                Sets = [.. FoldDuplicateSetTemplates(e.SetTemplates)],
            })],
    };

    /// <summary>Reduces a workout's live exercises to one row per <c>(ExerciseId,
    /// OrderPosition)</c> slot — the same key <see cref="Repositories.WorkoutRepository.
    /// AddExerciseToWorkoutAsync"/> is idempotent on, and the same key <see
    /// cref="TrainerClientProgressService.CollapseDuplicateEntries"/> folds Session Review's sessions on — and drops any
    /// entry whose exercise definition no longer exists (absent from <paramref
    /// name="exerciseNames"/>; see <see cref="ExerciseNamesForAsync"/>).</summary>
    /// <remarks>Duplicate rows in one slot are residue from before adding an exercise became
    /// idempotent per slot (`docs/trainer-session-review.md` §2); nothing will ever delete
    /// them on its own, because this is a training log, not a table a migration gets to tidy.
    /// Every other reader of these tables already folds duplicates on read — the sync client
    /// as it pulls, Session Review as it reports — so the Workout Builder rendering the raw
    /// rows was the one place a trainer could ever see them.
    ///
    /// Unlike <see cref="TrainerClientProgressService.CollapseDuplicateEntries"/>, this fold always keeps exactly one row
    /// per slot, even when more than one twin carries logged sets: the id returned here is
    /// what the builder echoes straight back on save, and an editor can only ever be pointed
    /// at one row for a slot. The survivor is the twin with logged history, if any — so the
    /// trainer's edit lands on the row the client's sessions actually point at, rather than a
    /// twin nobody ever trained — tie-broken by the lowest id for a result that doesn't change
    /// between requests. One consequence worth being explicit about: <see
    /// cref="UpdateClientWorkoutAsync"/> diffs against the *unfolded* live rows (`existingLive`
    /// there), so a twin hidden here is simply absent from the next save's payload and is
    /// removed by that method's own cleanup pass — retired if it has logged history, deleted
    /// if not. Saving a day is what actually cleans up its duplicates; this fold only keeps
    /// the trainer from seeing them in the meantime.</remarks>
    private static IEnumerable<WorkoutExerciseResponseDto> FoldDuplicateExerciseSlots(
        List<WorkoutExerciseResponseDto> exercises,
        Dictionary<Guid, string> exerciseNames,
        HashSet<Guid> loggedWorkoutExerciseIds)
    {
        var live = exercises.Where(e => e.RemovedAt == null && exerciseNames.ContainsKey(e.ExerciseId));

        return live
            .GroupBy(e => (e.ExerciseId, e.OrderPosition))
            .Select(slot =>
            {
                var logged = slot.Where(e => loggedWorkoutExerciseIds.Contains(e.Id)).ToList();
                IEnumerable<WorkoutExerciseResponseDto> candidates = logged.Count > 0 ? logged : slot;
                return candidates.OrderBy(e => e.Id).First();
            });
    }

    /// <summary>Reduces a prescription to one template per <c>SetNumber</c>. Re-saving a
    /// workout appended a fresh copy of the whole prescription instead of replacing it until
    /// <see cref="Services.WorkoutService.AddSetTemplatesBatchAsync"/> was fixed
    /// (`docs/trainer-session-review.md` §4), so rows written before that can still hold
    /// several generations of the same sets. Session Review already folds this the same
    /// way (<c>:339-351</c>).</summary>
    private static IEnumerable<WorkoutSetTemplateResponseDto> FoldDuplicateSetTemplates(
        List<WorkoutSetTemplateResponseDto> templates) =>
        templates
            .GroupBy(t => t.SetNumber)
            .OrderBy(g => g.Key)
            .Select(g => g.OrderBy(t => t.OrderPosition).First());
}
