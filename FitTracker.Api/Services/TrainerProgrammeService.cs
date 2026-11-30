using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="ITrainerProgrammeService"/>. See
/// docs/trainer-programme-library.md for why a programme is copied, never referenced, and why
/// an assign is one save.</summary>
public class TrainerProgrammeService(
    ITrainerClientService trainerClientService,
    IWorkoutPlanTemplateRepository programmes,
    IExerciseService exerciseService,
    IWorkoutPlanRepository planRepository,
    IWorkoutPlanService workoutPlanService,
    ISyncTombstoneRepository tombstones) : ITrainerProgrammeService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IWorkoutPlanTemplateRepository _programmes = programmes;
    private readonly IExerciseService _exerciseService = exerciseService;
    private readonly IWorkoutPlanRepository _planRepository = planRepository;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly ISyncTombstoneRepository _tombstones = tombstones;

    /// <inheritdoc/>
    public async Task<List<ProgrammeSummaryDto>> GetProgrammesAsync(Guid trainerId)
    {
        var rows = await _programmes.GetTrainerProgrammesAsync(trainerId);
        return [.. rows.Select(p => new ProgrammeSummaryDto
        {
            Id = p.Id,
            Name = p.Name,
            Description = p.Description,
            DayCount = p.DaysPerWeek,
            UpdatedAt = p.UpdatedAt,
        })];
    }

    /// <inheritdoc/>
    public async Task<ProgrammeDto?> GetProgrammeAsync(Guid trainerId, Guid programmeId)
    {
        var programme = await _programmes.GetTrainerProgrammeAsync(programmeId, trainerId);
        return programme == null ? null : await ToDtoAsync(programme);
    }

    /// <inheritdoc/>
    public async Task<ProgrammeResult<ProgrammeDto>> CreateProgrammeAsync(Guid trainerId, ProgrammeRequestDto dto)
    {
        // Checked before anything is stored, so a refused programme leaves nothing behind.
        var unknown = await UnknownExerciseIdsAsync(trainerId, dto, storedIds: []);
        if (unknown.Count > 0)
        {
            return new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.UnknownExercise, UnknownExerciseIds: unknown);
        }

        var outcome = await ClientIds.CreateOrResolveAsync(
            dto.Id,
            trainerId,
            _programmes.GetOwnerAsync,
            // A library programme is not a synced row, so nothing tombstones it.
            _ => Task.FromResult(false),
            // The id was already used for one of the trainer's programmes: the request is a
            // retry of that create, so it applies its content to the programme that is there.
            async id => new Outcome(await ReplaceAsync(trainerId, id, dto)),
            async id => new Outcome(await ToDtoAsync(await _programmes.CreateAsync(NewProgramme(trainerId, id, dto)))));

        return new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.Ok, outcome!.Programme);
    }

    /// <inheritdoc/>
    public async Task<ProgrammeResult<ProgrammeDto>> UpdateProgrammeAsync(Guid trainerId, Guid programmeId, ProgrammeRequestDto dto)
    {
        var existing = await _programmes.GetTrainerProgrammeAsync(programmeId, trainerId);
        if (existing == null) return new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.NotFound);

        // An exercise already in this programme stays valid even if the trainer has since
        // deleted it: a day is saved on its own over a whole-document PUT, so refusing every
        // stored reference would fail the save of every other day in the programme too. A
        // reference is checked when it is introduced, not each time it is carried.
        var storedIds = existing.Days.SelectMany(d => d.Exercises).Select(e => e.ExerciseId).ToHashSet();
        var unknown = await UnknownExerciseIdsAsync(trainerId, dto, storedIds);
        if (unknown.Count > 0)
        {
            return new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.UnknownExercise, UnknownExerciseIds: unknown);
        }

        var saved = await ReplaceAsync(trainerId, programmeId, dto);
        return saved == null
            ? new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.NotFound)
            : new ProgrammeResult<ProgrammeDto>(TrainerWorkoutStatus.Ok, saved);
    }

    /// <inheritdoc/>
    public Task<bool> DeleteProgrammeAsync(Guid trainerId, Guid programmeId) =>
        _programmes.DeleteAsync(programmeId, trainerId);

    /// <inheritdoc/>
    public async Task<List<ClientExerciseOptionDto>> GetLibraryExercisesAsync(Guid trainerId)
    {
        // System exercises and the trainer's own: exactly what GetAllExercisesAsync returns
        // for the trainer, and exactly what a programme may name.
        var exercises = await _exerciseService.GetAllExercisesAsync(trainerId);
        return [.. exercises
            .OrderBy(e => e.Name, StringComparer.OrdinalIgnoreCase)
            .Select(e => new ClientExerciseOptionDto
            {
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
    public Task<ExerciseResponseDto> CreateLibraryExerciseAsync(Guid trainerId, ExerciseRequestDto dto)
    {
        dto.IsCustom = true;
        return _exerciseService.CreateExercise(dto, trainerId);
    }

    /// <inheritdoc/>
    public async Task<ProgrammeResult<WorkoutPlanResponseDto>> AssignAsync(Guid trainerId, Guid programmeId, AssignProgrammeRequestDto dto)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, dto.ClientId);
        if (!isTrainer) return new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.NotPermitted);

        var programme = await _programmes.GetTrainerProgrammeAsync(programmeId, trainerId);
        if (programme == null) return new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.NotFound);

        // A slot names a day of this programme or nothing; anything else is a request the
        // console built wrong, refused before anything is made.
        var dayIds = programme.Days.Select(d => d.Id).ToHashSet();
        if (dto.Schedule is { } schedule
            && (!schedule.Slots.Any(s => s != null) || schedule.Slots.Any(s => s != null && !dayIds.Contains(s.Value))))
        {
            return new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.InvalidSchedule);
        }

        var clientId = dto.ClientId;
        var outcome = await ClientIds.CreateOrResolveAsync(
            dto.PlanId,
            clientId,
            _planRepository.GetOwnerAsync,
            // A plan the client deleted is gone, not free: assigning again under its id would
            // bring it back for a device that has not pulled the delete (answered 410).
            id => _tombstones.WasDeletedAsync(clientId, id),
            // A retry after a lost answer: the copy is there already. It is returned as it
            // is now — applying the programme again would overwrite whatever the client or
            // a later edit has done to it since (the same rule as a sent meal template).
            async id => new AssignOutcome(await _workoutPlanService.GetPlanByIdAsync(id, clientId)),
            async id =>
            {
                var exerciseIds = programme.Days.SelectMany(d => d.Exercises).Select(e => e.ExerciseId);
                // The copies are built, not saved: they go in the plan's own save below, so a plan
                // that fails to save leaves the client no exercise they never asked for.
                var copies = new List<Exercise>();
                var (unknown, resolved) = await _exerciseService.ResolvePrescriptionAsync(trainerId, clientId, exerciseIds, copies);
                if (unknown.Count > 0) return new AssignOutcome(null, unknown);

                var plan = new WorkoutPlan
                {
                    Id = id,
                    UserId = clientId,
                    Name = programme.Name,
                    Description = string.IsNullOrWhiteSpace(programme.Description) ? null : programme.Description,
                    StartDate = DateTime.UtcNow,
                    CreatedAt = DateTime.UtcNow,
                    IsActive = dto.MakeActive,
                    CyclePatternJson = "",
                    IsFreeChoice = true,
                    AssignedByTrainerId = trainerId,
                };
                var workoutByDay = BuildWorkouts(programme, clientId, trainerId, resolved);
                var sessions = dto.Schedule is { } cycle ? LayCycle(plan, cycle, workoutByDay) : null;
                await _planRepository.CreatePlanWithWorkoutsAsync(plan, [.. workoutByDay.Values], copies, sessions);
                return new AssignOutcome(await _workoutPlanService.GetPlanByIdAsync(id, clientId));
            });

        if (outcome!.UnknownExerciseIds is { Count: > 0 } missing)
        {
            return new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.UnknownExercise, UnknownExerciseIds: missing);
        }

        return outcome.Plan == null
            ? new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.NotFound)
            : new ProgrammeResult<WorkoutPlanResponseDto>(TrainerWorkoutStatus.Ok, outcome.Plan);
    }

    /// <summary>The client's workouts for a programme's days — new rows under new ids, owned
    /// by the client and marked as the trainer's, shaped like the ones the Workout Builder
    /// makes so the device needs nothing new to read them.</summary>
    private static Dictionary<Guid, Workout> BuildWorkouts(
        WorkoutPlanTemplate programme, Guid clientId, Guid trainerId, Dictionary<Guid, Guid> resolvedExerciseIds)
    {
        // By programme day id, in the programme's order (a Dictionary keeps insertion order
        // while nothing is removed).
        var workouts = new Dictionary<Guid, Workout>();
        foreach (var day in programme.Days.OrderBy(d => d.Position))
        {
            var workoutId = Guid.NewGuid();
            var exercises = new List<WorkoutExercise>();
            var order = 0;
            foreach (var exercise in day.Exercises.OrderBy(e => e.Position))
            {
                var workoutExerciseId = Guid.NewGuid();
                exercises.Add(new WorkoutExercise
                {
                    Id = workoutExerciseId,
                    WorkoutId = workoutId,
                    ExerciseId = resolvedExerciseIds[exercise.ExerciseId],
                    OrderPosition = order++,
                    Notes = exercise.Notes,
                    SupersetGroupId = exercise.SupersetGroupId,
                    SetTemplates = [.. exercise.TargetReps.Select((reps, index) => new WorkoutSetTemplate
                    {
                        Id = Guid.NewGuid(),
                        WorkoutExerciseId = workoutExerciseId,
                        SetNumber = index + 1,
                        TargetReps = reps,
                        OrderPosition = index,
                    })],
                });
            }

            workouts.Add(day.Id, new Workout
            {
                Id = workoutId,
                UserId = clientId,
                Name = day.Name,
                Description = day.Description,
                Difficulty = day.Difficulty,
                EstimatedDurationMinutes = day.EstimatedDurationMinutes,
                IsTemplate = true,
                AssignedByTrainerId = trainerId,
                Exercises = exercises,
            });
        }

        return workouts;
    }

    /// <summary>Turns <paramref name="plan"/> into a Cycle of the copy's workouts and returns its
    /// sessions, unsaved, for the copy's own save.</summary>
    private static List<ScheduledWorkout> LayCycle(WorkoutPlan plan, AssignScheduleDto cycle, Dictionary<Guid, Workout> workoutByDay)
    {
        var start = ClientDayWindow.DayFor(cycle.StartDate);
        List<Guid?> slots = [.. cycle.Slots.Select(day => day is Guid id ? workoutByDay[id].Id : (Guid?)null)];
        plan.IsFreeChoice = false;
        plan.StartDate = start;
        plan.DurationDays = cycle.Weeks * 7;
        plan.CyclePatternJson = CycleCalendar.Serialize(slots);

        var workouts = workoutByDay.Values.ToDictionary(w => w.Id);
        return [.. CycleCalendar.Days(start, slots, start, start.AddDays(plan.DurationDays.Value))
            .Select(d => ScheduledWorkoutRepository.NewSession(
                d.WorkoutId, plan.Id, d.Day, workouts[d.WorkoutId].Exercises.OrderBy(e => e.OrderPosition).Select(e => e.Id)))];
    }

    /// <summary>The request's exercise ids a programme may not name: anything that is not a
    /// system exercise, one of the trainer's own, or one <paramref name="storedIds"/> says the
    /// programme already holds.</summary>
    private async Task<List<Guid>> UnknownExerciseIdsAsync(Guid trainerId, ProgrammeRequestDto dto, HashSet<Guid> storedIds)
    {
        var requested = dto.Days.SelectMany(d => d.Exercises).Select(e => e.ExerciseId).Distinct().ToList();
        if (requested.Count == 0) return [];

        var allowed = await _exerciseService.GetVisibleIdsAsync(trainerId, requested);
        return [.. requested.Where(id => !allowed.Contains(id) && !storedIds.Contains(id))];
    }

    private async Task<ProgrammeDto?> ReplaceAsync(Guid trainerId, Guid programmeId, ProgrammeRequestDto dto)
    {
        var days = dto.Days.Select(d => new WorkoutPlanTemplateDay
        {
            Id = d.Id ?? Guid.Empty,
            Name = d.Name,
            Description = d.Description,
            Difficulty = d.Difficulty,
            EstimatedDurationMinutes = d.EstimatedDurationMinutes,
            Exercises = [.. d.Exercises.Select(e => new WorkoutPlanTemplateExercise
            {
                ExerciseId = e.ExerciseId,
                Notes = e.Notes,
                SupersetGroupId = e.SupersetGroupId,
                TargetReps = [.. e.TargetReps],
            })],
        }).ToList();

        var saved = await _programmes.ReplaceAsync(programmeId, trainerId, dto.Name, dto.Description ?? "", days);
        return saved == null ? null : await ToDtoAsync(saved);
    }

    private static WorkoutPlanTemplate NewProgramme(Guid trainerId, Guid id, ProgrammeRequestDto dto)
    {
        var now = DateTime.UtcNow;
        var days = new List<WorkoutPlanTemplateDay>();
        for (var i = 0; i < dto.Days.Count; i++)
        {
            var source = dto.Days[i];
            var dayId = Guid.NewGuid();
            days.Add(new WorkoutPlanTemplateDay
            {
                Id = dayId,
                TemplateId = id,
                Position = i,
                Name = source.Name,
                Description = source.Description,
                Difficulty = source.Difficulty,
                EstimatedDurationMinutes = source.EstimatedDurationMinutes,
                Exercises = [.. source.Exercises.Select((e, position) => new WorkoutPlanTemplateExercise
                {
                    Id = Guid.NewGuid(),
                    DayId = dayId,
                    Position = position,
                    ExerciseId = e.ExerciseId,
                    Notes = e.Notes,
                    SupersetGroupId = e.SupersetGroupId,
                    TargetReps = [.. e.TargetReps],
                })],
            });
        }

        return new WorkoutPlanTemplate
        {
            Id = id,
            TrainerId = trainerId,
            Name = dto.Name,
            Description = dto.Description ?? "",
            Icon = "",
            DaysPerWeek = days.Count,
            CreatedAt = now,
            UpdatedAt = now,
            Days = days,
        };
    }

    private async Task<ProgrammeDto> ToDtoAsync(WorkoutPlanTemplate programme)
    {
        var exerciseIds = programme.Days.SelectMany(d => d.Exercises).Select(e => e.ExerciseId).Distinct().ToList();
        var names = await _exerciseService.GetNamesByIdsAsync(exerciseIds);

        return new ProgrammeDto
        {
            Id = programme.Id,
            Name = programme.Name,
            Description = programme.Description,
            UpdatedAt = programme.UpdatedAt,
            Days = [.. programme.Days.OrderBy(d => d.Position).Select(day => new ClientWorkoutDto
            {
                Id = day.Id,
                Name = day.Name,
                Description = day.Description,
                Difficulty = day.Difficulty,
                EstimatedDurationMinutes = day.EstimatedDurationMinutes,
                Exercises = [.. day.Exercises.OrderBy(e => e.Position).Select(e => new ClientWorkoutExerciseDto
                {
                    Id = e.Id,
                    ExerciseId = e.ExerciseId,
                    ExerciseName = names.TryGetValue(e.ExerciseId, out var n) ? n.Name : "",
                    ExerciseNameDe = n?.NameDe,
                    OrderPosition = e.Position,
                    Notes = e.Notes,
                    SupersetGroupId = e.SupersetGroupId,
                    ExerciseMissing = !names.ContainsKey(e.ExerciseId),
                    Sets = [.. e.TargetReps.Select((reps, index) => new WorkoutSetTemplateResponseDto
                    {
                        WorkoutExerciseId = e.Id,
                        SetNumber = index + 1,
                        TargetReps = reps,
                        OrderPosition = index,
                    })],
                })],
            })],
        };
    }

    /// <summary><see cref="ClientIds.CreateOrResolveAsync"/> wants one reference type for
    /// both of its answers; these carry a programme, and a plan or the exercises that refused one.</summary>
    private sealed record Outcome(ProgrammeDto? Programme);

    private sealed record AssignOutcome(WorkoutPlanResponseDto? Plan, IReadOnlyList<Guid>? UnknownExerciseIds = null);
}
