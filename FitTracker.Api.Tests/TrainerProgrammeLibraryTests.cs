using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Reflection;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The trainer's programme library: build a programme once, hand a copy of it to any number
/// of clients (docs/trainer-programme-library.md).
///
/// What these pin is not the CRUD. It is the three things a green build can't see:
/// that an assigned plan is the client's own — editing or deleting the library entry later
/// must leave it exactly as it was; that a retried assign (a timeout, a double tap) lands on
/// the copy that already exists instead of growing the client a second plan with the same
/// days; and that a programme naming an exercise the trainer has since deleted is refused
/// whole at assign time, with nothing half-created, rather than quietly handing the client
/// a day with a hole in it. Every one of those is a perfectly valid set of rows, which is
/// why nothing but a test notices.
/// </summary>
public class TrainerProgrammeLibraryTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly ExerciseService _exercises;
    private readonly TrainerProgrammeService _programmes;
    private readonly TrainerWorkoutBuilderService _builder;
    private readonly User _trainer;
    private readonly User _client;

    public TrainerProgrammeLibraryTests()
    {
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _client = _fx.AddUser("Marco", "Fenn");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);

        _exercises = new ExerciseService(new ExerciseRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
        var plans = new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
        var relationship = new ActiveRelationshipStub(_trainer.Id, _client.Id);

        _programmes = new TrainerProgrammeService(
            relationship,
            new WorkoutPlanTemplateRepository(_fx.Db),
            _exercises,
            new WorkoutPlanRepository(_fx.Db),
            plans,
            new SyncTombstoneRepository(_fx.Db));

        _builder = new TrainerWorkoutBuilderService(
            relationship,
            plans,
            new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            _exercises,
            new WorkoutService(new WorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)));
    }

    public void Dispose() => _fx.Dispose();

    // ── Whose library it is ──────────────────────────────────────────────────

    [Fact]
    public async Task ALibraryBelongsToItsTrainerAlone()
    {
        var squat = AddExercise(null, "Back Squat");
        var other = _fx.AddUser("Priya", "Nair");
        var theirs = await Create(other.Id, Programme("Theirs", Day("Legs", Ex(squat.Id, "5"))));
        await Create(_trainer.Id, Programme("Mine", Day("Push", Ex(squat.Id, "8"))));

        var listed = await _programmes.GetProgrammesAsync(_trainer.Id);

        Assert.Equal(["Mine"], listed.Select(p => p.Name));
        Assert.Null(await _programmes.GetProgrammeAsync(_trainer.Id, theirs.Id));
        Assert.Equal(TrainerWorkoutStatus.NotFound,
            (await _programmes.UpdateProgrammeAsync(_trainer.Id, theirs.Id, Programme("Hijacked"))).Status);
        Assert.False(await _programmes.DeleteProgrammeAsync(_trainer.Id, theirs.Id));
        Assert.Equal(TrainerWorkoutStatus.NotFound,
            (await _programmes.AssignAsync(_trainer.Id, theirs.Id, new AssignProgrammeRequestDto { ClientId = _client.Id })).Status);
        Assert.NotNull(await _programmes.GetProgrammeAsync(other.Id, theirs.Id));
    }

    [Fact]
    public async Task TheBuiltInListNeverShowsATrainersProgrammes()
    {
        await Create(_trainer.Id, Programme("Private Block"));
        _fx.Db.WorkoutPlanTemplates.Add(new WorkoutPlanTemplate
        {
            Id = Guid.NewGuid(),
            Name = "Push / Pull / Legs",
            Description = "4 days · Hypertrophy",
            Icon = "fitness_center",
            DaysPerWeek = 4,
        });
        _fx.Db.SaveChanges();

        var builtIn = await new WorkoutPlanTemplateService(new WorkoutPlanTemplateRepository(_fx.Db)).GetAllAsync();

        Assert.Equal(["Push / Pull / Legs"], builtIn.Select(t => t.Name));
    }

    [Fact]
    public async Task DeletingATrainersAccountTakesTheirLibraryWithIt()
    {
        var squat = AddExercise(null, "Back Squat");
        var lone = _fx.AddUser("Lone", "Trainer");
        await Create(lone.Id, Programme("Gone Soon", Day("Legs", Ex(squat.Id, "5"))));

        _fx.Db.Users.Remove(lone);
        _fx.Db.SaveChanges();

        Assert.Empty(await _fx.Db.WorkoutPlanTemplates.AsNoTracking().Where(t => t.TrainerId == lone.Id).ToListAsync());
        Assert.Empty(await _fx.Db.WorkoutPlanTemplateDays.AsNoTracking().ToListAsync());
        Assert.Empty(await _fx.Db.WorkoutPlanTemplateExercises.AsNoTracking().ToListAsync());
    }

    // ── Saving a programme ───────────────────────────────────────────────────

    [Fact]
    public async Task ASavedProgrammeRoundTripsItsDaysExercisesAndReps()
    {
        var bench = AddExercise(null, "Bench Press");
        var row = AddExercise(_trainer.Id, "Cable Row");

        var saved = await Create(_trainer.Id, Programme("Upper / Lower",
            Day("Upper", Ex(bench.Id, "8-12", "8-12", "6"), Ex(row.Id, "12")),
            Day("Lower")));

        var read = (await _programmes.GetProgrammeAsync(_trainer.Id, saved.Id))!;

        Assert.Equal(["Upper", "Lower"], read.Days.Select(d => d.Name));
        var upper = read.Days[0];
        Assert.Equal(["Bench Press", "Cable Row"], upper.Exercises.Select(e => e.ExerciseName));
        Assert.Equal(["8-12", "8-12", "6"], upper.Exercises[0].Sets.Select(s => s.TargetReps));
        Assert.Equal([1, 2, 3], upper.Exercises[0].Sets.Select(s => s.SetNumber));
        Assert.All(upper.Exercises, e => Assert.False(e.ExerciseMissing));
        Assert.Equal(2, (await _programmes.GetProgrammesAsync(_trainer.Id)).Single().DayCount);
    }

    [Fact]
    public async Task AnUpdateReplacesTheWholeDocumentAndKeepsTheDaysItNames()
    {
        var bench = AddExercise(null, "Bench Press");
        var squat = AddExercise(null, "Back Squat");
        var saved = await Create(_trainer.Id, Programme("Block",
            Day("Push", Ex(bench.Id, "8")),
            Day("Legs", Ex(squat.Id, "5"))));
        var push = saved.Days[0];

        var updated = await _programmes.UpdateProgrammeAsync(_trainer.Id, saved.Id, new ProgrammeRequestDto
        {
            Name = "Block v2",
            Days =
            [
                new ProgrammeDayRequestDto { Name = "Pull", Exercises = [Ex(bench.Id, "10")] },
                new ProgrammeDayRequestDto
                {
                    Id = push.Id,
                    Name = "Push (heavy)",
                    Exercises = [Ex(squat.Id, "3", "3"), Ex(bench.Id, "5")],
                },
            ],
        });

        Assert.Equal(TrainerWorkoutStatus.Ok, updated.Status);
        var read = (await _programmes.GetProgrammeAsync(_trainer.Id, saved.Id))!;
        Assert.Equal("Block v2", read.Name);
        Assert.Equal(["Pull", "Push (heavy)"], read.Days.Select(d => d.Name));
        Assert.Equal(push.Id, read.Days[1].Id);
        Assert.Equal(["Back Squat", "Bench Press"], read.Days[1].Exercises.Select(e => e.ExerciseName));
        Assert.Equal(["3", "3"], read.Days[1].Exercises[0].Sets.Select(s => s.TargetReps));
        Assert.DoesNotContain(read.Days, d => d.Name == "Legs");
        Assert.Equal(2, await _fx.Db.WorkoutPlanTemplateDays.AsNoTracking().CountAsync());
        Assert.Equal(3, await _fx.Db.WorkoutPlanTemplateExercises.AsNoTracking().CountAsync());
    }

    [Fact]
    public async Task ADayIdFromAnotherProgrammeIsNeverAdopted()
    {
        var bench = AddExercise(null, "Bench Press");
        var first = await Create(_trainer.Id, Programme("First", Day("Push", Ex(bench.Id, "8"))));
        var second = await Create(_trainer.Id, Programme("Second", Day("Pull", Ex(bench.Id, "8"))));

        await _programmes.UpdateProgrammeAsync(_trainer.Id, second.Id, new ProgrammeRequestDto
        {
            Name = "Second",
            Days = [new ProgrammeDayRequestDto { Id = first.Days[0].Id, Name = "Stolen" }],
        });

        var firstAfter = (await _programmes.GetProgrammeAsync(_trainer.Id, first.Id))!;
        Assert.Equal(["Push"], firstAfter.Days.Select(d => d.Name));
        Assert.Single(firstAfter.Days[0].Exercises);
    }

    [Fact]
    public async Task ARetriedCreateIsOneProgramme()
    {
        var id = Guid.NewGuid();
        var request = Programme("Block");
        request.Id = id;

        await _programmes.CreateProgrammeAsync(_trainer.Id, request);
        await _programmes.CreateProgrammeAsync(_trainer.Id, request);

        Assert.Single(await _programmes.GetProgrammesAsync(_trainer.Id));
    }

    // ── Which exercises a programme may name ─────────────────────────────────

    [Fact]
    public async Task AStrangersPrivateExerciseIsRefusedAndNothingIsStored()
    {
        var stranger = _fx.AddUser("Not", "Mine");
        var secret = AddExercise(stranger.Id, "Secret Curl");

        var result = await _programmes.CreateProgrammeAsync(_trainer.Id,
            Programme("Sneaky", Day("Arms", Ex(secret.Id, "10"))));

        Assert.Equal(TrainerWorkoutStatus.UnknownExercise, result.Status);
        Assert.Equal([secret.Id], result.UnknownExerciseIds);
        Assert.Empty(await _programmes.GetProgrammesAsync(_trainer.Id));
    }

    [Fact]
    public async Task OnlySystemAndOwnExercisesCanBeNamedAndAnythingElseIsRefusedWhole()
    {
        var system = AddExercise(null, "Back Squat");
        var own = AddExercise(_trainer.Id, "Cable Row");
        var foreign = AddExercise(_client.Id, "Their Private Move");
        var missing = Guid.NewGuid();

        var result = await _programmes.CreateProgrammeAsync(_trainer.Id,
            Programme("Block", Day("A", Ex(system.Id, "5"), Ex(own.Id, "8"), Ex(foreign.Id, "8"), Ex(missing, "8"))));

        Assert.Equal(TrainerWorkoutStatus.UnknownExercise, result.Status);
        Assert.Equal(new HashSet<Guid> { foreign.Id, missing }, result.UnknownExerciseIds!.ToHashSet());
        Assert.Equal(TrainerWorkoutStatus.Ok,
            (await _programmes.CreateProgrammeAsync(_trainer.Id, Programme("Fine", Day("A", Ex(system.Id, "5"), Ex(own.Id, "8"))))).Status);
    }

    [Fact]
    public async Task AnExerciseDeletedLaterIsFlaggedAndDoesNotBlockSavingTheRestOfTheProgramme()
    {
        var bench = AddExercise(null, "Bench Press");
        var mine = AddExercise(_trainer.Id, "My Curl Variation");
        var saved = await Create(_trainer.Id, Programme("Block",
            Day("Push", Ex(bench.Id, "8"), Ex(mine.Id, "12")),
            Day("Pull", Ex(bench.Id, "8"))));

        _fx.Db.Exercise.Remove(mine);
        _fx.Db.SaveChanges();

        var read = (await _programmes.GetProgrammeAsync(_trainer.Id, saved.Id))!;
        var missing = read.Days[0].Exercises.Single(e => e.ExerciseId == mine.Id);
        Assert.True(missing.ExerciseMissing);
        Assert.Equal("", missing.ExerciseName);
        Assert.False(read.Days[0].Exercises.Single(e => e.ExerciseId == bench.Id).ExerciseMissing);

        // The editor saves one day at a time over the whole document, so the stale
        // reference travels with every later save of any day.
        var resave = await _programmes.UpdateProgrammeAsync(_trainer.Id, saved.Id, new ProgrammeRequestDto
        {
            Name = "Block",
            Days =
            [
                new ProgrammeDayRequestDto { Id = read.Days[0].Id, Name = "Push", Exercises = [Ex(bench.Id, "8"), Ex(mine.Id, "12")] },
                new ProgrammeDayRequestDto { Id = read.Days[1].Id, Name = "Pull (edited)", Exercises = [Ex(bench.Id, "10")] },
            ],
        });
        Assert.Equal(TrainerWorkoutStatus.Ok, resave.Status);

        // But a deleted exercise can't be introduced anywhere new.
        var introduced = await _programmes.UpdateProgrammeAsync(_trainer.Id, saved.Id, new ProgrammeRequestDto
        {
            Name = "Block",
            Days = [new ProgrammeDayRequestDto { Name = "New", Exercises = [Ex(Guid.NewGuid(), "5")] }],
        });
        Assert.Equal(TrainerWorkoutStatus.UnknownExercise, introduced.Status);
    }

    // ── Assigning ────────────────────────────────────────────────────────────

    [Fact]
    public async Task OnlyAnActiveClientOfTheTrainerCanBeAssignedTo()
    {
        var saved = await Create(_trainer.Id, Programme("Block"));
        var stranger = _fx.AddUser("Not", "MyClient");

        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = stranger.Id });

        Assert.Equal(TrainerWorkoutStatus.NotPermitted, result.Status);
        Assert.Empty(await _fx.Db.WorkoutPlans.AsNoTracking().Where(p => p.UserId == stranger.Id).ToListAsync());
    }

    [Fact]
    public async Task AssigningGivesTheClientTheirOwnPlanOfTheSameDays()
    {
        var bench = AddExercise(null, "Bench Press");
        var squat = AddExercise(null, "Back Squat");
        var saved = await Create(_trainer.Id, new ProgrammeRequestDto
        {
            Name = "Strength Block",
            Description = "3 days · Strength",
            Days =
            [
                new ProgrammeDayRequestDto
                {
                    Name = "Push",
                    Difficulty = 2,
                    EstimatedDurationMinutes = 75,
                    Exercises =
                    [
                        new ClientWorkoutExerciseRequestDto { ExerciseId = bench.Id, Notes = "Pause the first rep", SupersetGroupId = 1, TargetReps = ["5", "5", "3"] },
                        new ClientWorkoutExerciseRequestDto { ExerciseId = squat.Id, TargetReps = ["8"] },
                    ],
                },
                new ProgrammeDayRequestDto { Name = "Rest-day mobility" },
            ],
        });

        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });

        Assert.Equal(TrainerWorkoutStatus.Ok, result.Status);
        var plan = await _fx.Db.WorkoutPlans.AsNoTracking().Include(p => p.PlanWorkouts).SingleAsync(p => p.UserId == _client.Id);
        Assert.Equal(result.Value!.Id, plan.Id);
        Assert.Equal("Strength Block", plan.Name);
        Assert.Equal(_trainer.Id, plan.AssignedByTrainerId);
        Assert.True(plan.IsActive);
        Assert.True(plan.IsFreeChoice);

        var workouts = await _fx.Db.Workouts.AsNoTracking()
            .Include(w => w.Exercises).ThenInclude(e => e.SetTemplates)
            .Where(w => w.UserId == _client.Id).ToListAsync();
        Assert.Equal(2, workouts.Count);
        Assert.Equal(workouts.Select(w => w.Id).Order(), plan.PlanWorkouts.Select(l => l.WorkoutId).Order());
        Assert.All(workouts, w =>
        {
            Assert.Equal(_trainer.Id, w.AssignedByTrainerId);
            Assert.True(w.IsTemplate);
        });

        var push = workouts.Single(w => w.Name == "Push");
        Assert.Equal(2, push.Difficulty);
        Assert.Equal(75, push.EstimatedDurationMinutes);
        var entries = push.Exercises.OrderBy(e => e.OrderPosition).ToList();
        Assert.Equal([bench.Id, squat.Id], entries.Select(e => e.ExerciseId));
        Assert.Equal("Pause the first rep", entries[0].Notes);
        Assert.Equal(1, entries[0].SupersetGroupId);
        Assert.Equal(["5", "5", "3"], entries[0].SetTemplates.OrderBy(s => s.SetNumber).Select(s => s.TargetReps));
        Assert.Equal([1, 2, 3], entries[0].SetTemplates.OrderBy(s => s.SetNumber).Select(s => s.SetNumber));
        Assert.Empty(workouts.Single(w => w.Name == "Rest-day mobility").Exercises);

        // What the console's builder then reads is the same plan, same days.
        var builderView = await _builder.GetClientWorkoutsAsync(_trainer.Id, _client.Id);
        Assert.NotNull(builderView);
        Assert.All(builderView!, w => Assert.Equal([plan.Id], w.PlanIds));
    }

    [Fact]
    public async Task ACopyIsIndependentOfTheProgrammeItCameFrom()
    {
        var bench = AddExercise(null, "Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8", "8"))));
        await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });

        await _programmes.UpdateProgrammeAsync(_trainer.Id, saved.Id, new ProgrammeRequestDto
        {
            Name = "Rewritten",
            Days = [new ProgrammeDayRequestDto { Name = "Something else" }],
        });
        await _programmes.DeleteProgrammeAsync(_trainer.Id, saved.Id);

        var plan = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.UserId == _client.Id);
        Assert.Equal("Block", plan.Name);
        var workout = await _fx.Db.Workouts.AsNoTracking()
            .Include(w => w.Exercises).ThenInclude(e => e.SetTemplates)
            .SingleAsync(w => w.UserId == _client.Id);
        Assert.Equal("Push", workout.Name);
        Assert.Equal(2, workout.Exercises.Single().SetTemplates.Count);
    }

    [Fact]
    public async Task OneProgrammeCanGoToManyClients()
    {
        var second = _fx.AddUser("Priya", "Nair");
        _fx.AddRelationship(_trainer.Id, second.Id, TrainerClientStatus.Active);
        var bench = AddExercise(null, "Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8"))));

        // The stub grants one client; a second service stands in for the second relationship.
        var forSecond = new TrainerProgrammeService(
            new ActiveRelationshipStub(_trainer.Id, second.Id),
            new WorkoutPlanTemplateRepository(_fx.Db), _exercises,
            new WorkoutPlanRepository(_fx.Db),
            new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new SyncTombstoneRepository(_fx.Db));

        await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });
        await forSecond.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = second.Id });

        var mine = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.UserId == _client.Id);
        var theirs = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.UserId == second.Id);
        Assert.NotEqual(mine.Id, theirs.Id);
        Assert.Empty((await _fx.Db.WorkoutPlanWorkouts.AsNoTracking().Where(l => l.PlanId == mine.Id).Select(l => l.WorkoutId).ToListAsync())
            .Intersect(await _fx.Db.WorkoutPlanWorkouts.AsNoTracking().Where(l => l.PlanId == theirs.Id).Select(l => l.WorkoutId).ToListAsync()));
    }

    [Fact]
    public async Task ARetriedAssignLeavesOneCopyAndKeepsWhatHappenedToIt()
    {
        var bench = AddExercise(null, "Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8")), Day("Pull", Ex(bench.Id, "8"))));
        var planId = Guid.NewGuid();
        var request = new AssignProgrammeRequestDto { ClientId = _client.Id, PlanId = planId };

        await _programmes.AssignAsync(_trainer.Id, saved.Id, request);

        // The client renames their copy, the trainer edits the programme, and the console —
        // which never heard the first answer — sends the same assign again.
        var copy = await _fx.Db.WorkoutPlans.SingleAsync(p => p.Id == planId);
        copy.Name = "My own name";
        _fx.Db.SaveChanges();
        await _programmes.UpdateProgrammeAsync(_trainer.Id, saved.Id, Programme("Block v2", Day("Only day")));

        var retry = await _programmes.AssignAsync(_trainer.Id, saved.Id, request);

        Assert.Equal(TrainerWorkoutStatus.Ok, retry.Status);
        Assert.Equal(planId, retry.Value!.Id);
        Assert.Equal("My own name", retry.Value.Name);
        Assert.Equal(1, await _fx.Db.WorkoutPlans.AsNoTracking().CountAsync(p => p.UserId == _client.Id));
        Assert.Equal(2, await _fx.Db.Workouts.AsNoTracking().CountAsync(w => w.UserId == _client.Id));
    }

    [Fact]
    public async Task ARetriedAssignDoesNotBringBackAPlanTheClientDeleted()
    {
        var bench = AddExercise(null, "Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8"))));
        var planId = Guid.NewGuid();
        var request = new AssignProgrammeRequestDto { ClientId = _client.Id, PlanId = planId };
        await _programmes.AssignAsync(_trainer.Id, saved.Id, request);

        // The client deletes their copy (a tombstone), then the console, which never heard the
        // first answer, sends the same assign again.
        _fx.Db.WorkoutPlans.Remove(await _fx.Db.WorkoutPlans.SingleAsync(p => p.Id == planId));
        _fx.Db.SaveChanges();

        await Assert.ThrowsAsync<ClientIdGoneException>(() => _programmes.AssignAsync(_trainer.Id, saved.Id, request));
        Assert.Empty(await _fx.Db.WorkoutPlans.AsNoTracking().Where(p => p.UserId == _client.Id).ToListAsync());
    }

    [Fact]
    public async Task APlanIdThatIsSomeoneElsesIsAConflict()
    {
        var other = _fx.AddUser("Priya", "Nair");
        var theirs = _fx.AddPlan(other.Id, "Their plan", isActive: false);
        var saved = await Create(_trainer.Id, Programme("Block"));

        await Assert.ThrowsAsync<ClientIdConflictException>(() => _programmes.AssignAsync(
            _trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id, PlanId = theirs.Id }));
    }

    [Fact]
    public async Task ATrainersOwnExerciseIsGivenToTheClientOnceAndReusedAfter()
    {
        var mine = AddExercise(_trainer.Id, "Cable Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(mine.Id, "8"))));

        await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });
        await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });

        var copies = await _fx.Db.Exercise.AsNoTracking().Where(e => e.UserId == _client.Id).ToListAsync();
        var copy = Assert.Single(copies);
        Assert.Equal(mine.Id, copy.SourceExerciseId);
        var prescribed = await _fx.Db.WorkoutExercises.AsNoTracking()
            .Where(e => e.Workout.UserId == _client.Id).Select(e => e.ExerciseId).ToListAsync();
        Assert.Equal(2, prescribed.Count);
        Assert.All(prescribed, id => Assert.Equal(copy.Id, id));
    }

    [Fact]
    public async Task AProgrammeNamingADeletedExerciseIsRefusedAndNothingIsCreated()
    {
        var kept = AddExercise(_trainer.Id, "Cable Row");
        var gone = AddExercise(_trainer.Id, "Sled Push");
        var saved = await Create(_trainer.Id, Programme("Block",
            Day("Pull", Ex(kept.Id, "10")),
            Day("Legs", Ex(gone.Id, "20"))));
        _fx.Db.Exercise.Remove(gone);
        _fx.Db.SaveChanges();

        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });

        Assert.Equal(TrainerWorkoutStatus.UnknownExercise, result.Status);
        Assert.Equal([gone.Id], result.UnknownExerciseIds);
        Assert.Empty(await _fx.Db.WorkoutPlans.AsNoTracking().Where(p => p.UserId == _client.Id).ToListAsync());
        Assert.Empty(await _fx.Db.Workouts.AsNoTracking().Where(w => w.UserId == _client.Id).ToListAsync());
        // Not even the copy of the exercise that was fine: a refused prescription copies nothing.
        Assert.Empty(await _fx.Db.Exercise.AsNoTracking().Where(e => e.UserId == _client.Id).ToListAsync());
    }

    [Fact]
    public async Task AnAssignWhosePlanFailsToSaveLeavesNoExerciseCopyBehind()
    {
        var mine = AddExercise(_trainer.Id, "Cable Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(mine.Id, "8"))));
        var db = _fx.NewContext(new FailOnPlanInsert());
        var failing = new TrainerProgrammeService(
            new ActiveRelationshipStub(_trainer.Id, _client.Id),
            new WorkoutPlanTemplateRepository(db),
            new ExerciseService(new ExerciseRepository(db), new SyncTombstoneRepository(db)),
            new WorkoutPlanRepository(db),
            new WorkoutPlanService(new WorkoutPlanRepository(db), new SyncTombstoneRepository(db)),
            new SyncTombstoneRepository(db));

        await Assert.ThrowsAsync<DbUpdateException>(() =>
            failing.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id }));

        // The copy is the client's exercise, synced to their phone: an assign that reported
        // failure must not have given them one.
        Assert.Empty(await _fx.Db.Exercise.AsNoTracking().Where(e => e.UserId == _client.Id).ToListAsync());
    }

    /// <summary>Fails the save that inserts a plan, as a database error would.</summary>
    private sealed class FailOnPlanInsert : Microsoft.EntityFrameworkCore.Diagnostics.SaveChangesInterceptor
    {
        public override ValueTask<Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult<int>> SavingChangesAsync(
            Microsoft.EntityFrameworkCore.Diagnostics.DbContextEventData eventData,
            Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult<int> result,
            CancellationToken cancellationToken = default) =>
            eventData.Context!.ChangeTracker.Entries<WorkoutPlan>().Any(e => e.State == EntityState.Added)
                ? throw new DbUpdateException("plan insert failed")
                : base.SavingChangesAsync(eventData, result, cancellationToken);
    }

    [Fact]
    public async Task MakingItTheCurrentPlanDeactivatesTheOthersAndNotMakingItLeavesThemAlone()
    {
        var existing = _fx.AddPlan(_client.Id, "Current", isActive: true);
        var bench = AddExercise(null, "Bench Press");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8"))));

        var inactive = await _programmes.AssignAsync(_trainer.Id, saved.Id,
            new AssignProgrammeRequestDto { ClientId = _client.Id, MakeActive = false });

        Assert.False(inactive.Value!.IsActive);
        Assert.True((await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == existing.Id)).IsActive);

        var active = await _programmes.AssignAsync(_trainer.Id, saved.Id,
            new AssignProgrammeRequestDto { ClientId = _client.Id });

        Assert.True(active.Value!.IsActive);
        Assert.False((await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == existing.Id)).IsActive);
        Assert.Single(await _fx.Db.WorkoutPlans.AsNoTracking().Where(p => p.UserId == _client.Id && p.IsActive).ToListAsync());
    }

    // ── Schedules (docs/trainer-plan-schedules.md) ───────────────────────────
    //
    // A Cycle is sessions on the client's calendar, laid by the server and pulled by the
    // phone. Every one of these failures is a set of valid rows: a session too many, a
    // session gone that someone trained, a schedule the phone quietly put back.

    private static readonly DateTime Tomorrow = DateTime.UtcNow.Date.AddDays(1);

    [Fact]
    public async Task AnAssignWithACycleLaysItsSessionsInTheCopysOwnSave()
    {
        var (saved, push, pull) = await PushPullProgramme();

        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = 1, Slots = [push, null, pull] },
        });

        var plan = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == result.Value!.Id);
        var copyOf = await CopiesByName(plan.Id);
        Assert.False(plan.IsFreeChoice);
        Assert.Equal(7, plan.DurationDays);
        Assert.Equal(Tomorrow, plan.StartDate);
        // The copy's own workouts, not the programme's days: the phone resolves only its own rows.
        Assert.Equal([copyOf["Push"], null, copyOf["Pull"]], CycleCalendar.Parse(plan.CyclePatternJson));

        var sessions = await Sessions(plan.Id);
        Assert.Equal(
            [(0, copyOf["Push"]), (2, copyOf["Pull"]), (3, copyOf["Push"]), (5, copyOf["Pull"]), (6, copyOf["Push"])],
            sessions.Select(s => ((int)(s.ScheduledDate - Tomorrow).TotalDays, (Guid?)s.WorkoutId)));
        // Each session carries an entry per exercise, so the phone has something to log against.
        Assert.All(sessions, s => Assert.Single(s.Exercises));
    }

    [Fact]
    public async Task ThePlansAPhonePullsSayWhichOnesATrainerGave()
    {
        // The phone hides the schedule switch and the delete on exactly these, from the
        // plan list the sync feed serves (docs/trainer-plan-schedules.md).
        var (saved, _, _) = await PushPullProgramme();
        var own = _fx.AddPlan(_client.Id, "My own", isActive: false);
        var given = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto { ClientId = _client.Id });

        var pulled = await new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db))
            .GetUserPlansAsync(_client.Id);

        Assert.True(pulled.Single(p => p.Id == given.Value!.Id).AssignedByTrainer);
        Assert.False(pulled.Single(p => p.Id == own.Id).AssignedByTrainer);
    }

    [Fact]
    public async Task ARetriedAssignWithACycleDoesNotScheduleTwice()
    {
        var (saved, push, _) = await PushPullProgramme();
        var request = new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            PlanId = Guid.NewGuid(),
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = 2, Slots = [push] },
        };

        await _programmes.AssignAsync(_trainer.Id, saved.Id, request);
        await _programmes.AssignAsync(_trainer.Id, saved.Id, request);

        Assert.Equal(14, (await Sessions(request.PlanId.Value)).Count);
    }

    [Fact]
    public async Task AnAssignWhoseCycleNamesADayTheProgrammeDoesNotHaveCreatesNothing()
    {
        var (saved, _, _) = await PushPullProgramme();

        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = 1, Slots = [Guid.NewGuid()] },
        });

        Assert.Equal(TrainerWorkoutStatus.InvalidSchedule, result.Status);
        Assert.Empty(await _fx.Db.WorkoutPlans.AsNoTracking().Where(p => p.UserId == _client.Id).ToListAsync());
    }

    [Fact]
    public async Task ChangingAScheduleRemovesOnlySessionsNobodyTrained()
    {
        var plan = await AssignCycle(weeks: 1);
        var copyOf = await CopiesByName(plan);
        var before = await Sessions(plan);
        // The first three days are history: trained, skipped, and one with a set logged.
        await _fx.Db.ScheduledWorkouts.Where(s => s.Id == before[0].Id).ExecuteUpdateAsync(u => u.SetProperty(s => s.IsCompleted, true));
        await _fx.Db.ScheduledWorkouts.Where(s => s.Id == before[1].Id).ExecuteUpdateAsync(u => u.SetProperty(s => s.IsSkipped, true));
        _fx.AddLoggedSet(before[2].Id, before[2].Exercises.Single().WorkoutExerciseId);

        var result = await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, new SetPlanScheduleRequestDto
        {
            StartDate = Tomorrow,
            Weeks = 1,
            Slots = [copyOf["Pull"], null],
        });

        Assert.Equal(TrainerWorkoutStatus.Ok, result.Status);
        var after = await Sessions(plan);
        // Days 0–2 stay as they were, whatever the new Cycle says; 3–6 were untouched pushes and
        // go; the new Cycle wants pulls on 0, 2, 4 and 6, and 0 and 2 are already taken.
        Assert.Equal(
            [(0, copyOf["Push"]), (1, copyOf["Push"]), (2, copyOf["Push"]), (4, copyOf["Pull"]), (6, copyOf["Pull"])],
            after.Select(s => ((int)(s.ScheduledDate - Tomorrow).TotalDays, (Guid?)s.WorkoutId)));
        Assert.Equal(
            before.Skip(3).Select(s => s.Id).Order(),
            _fx.Db.SyncTombstones.AsNoTracking().Where(t => t.EntityType == SyncEntityTypes.ScheduledWorkout).Select(t => t.EntityId).AsEnumerable().Order());
    }

    [Fact]
    public async Task SendingTheSameScheduleTwiceChangesNothing()
    {
        var plan = await AssignCycle(weeks: 1);
        var request = new SetPlanScheduleRequestDto { StartDate = Tomorrow, Weeks = 2, Slots = [(await CopiesByName(plan))["Pull"], null] };

        await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, request);
        var first = (await Sessions(plan)).Select(s => s.Id).ToList();
        var tombstones = await _fx.Db.SyncTombstones.CountAsync();
        await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, request);

        Assert.Equal(first, (await Sessions(plan)).Select(s => s.Id));
        Assert.Equal(tombstones, await _fx.Db.SyncTombstones.CountAsync());
    }

    [Fact]
    public async Task SwitchingToFreeChoiceClearsTheSessionsKeepsTheDaysAndReachesTheFeed()
    {
        var plan = await AssignCycle(weeks: 1);
        var pattern = (await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == plan)).CyclePatternJson;
        var longAgo = new DateTime(2020, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        _fx.Backdate(longAgo);

        var result = await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan,
            new SetPlanScheduleRequestDto { IsFreeChoice = true, StartDate = Tomorrow });

        Assert.True(result.Plan!.IsFreeChoice);
        // Kept so switching back to a Cycle offers the same days (the console reads them).
        Assert.Equal(pattern, result.Plan.CyclePatternJson);
        Assert.Null(result.Plan.DurationDays);
        Assert.Empty(await Sessions(plan));
        Assert.True(_fx.UpdatedAtOf<WorkoutPlan>(plan) > longAgo);
    }

    [Fact]
    public async Task ExtendingFollowsTheCalendarAndARetryAddsNothing()
    {
        var (saved, push, _) = await PushPullProgramme();
        var assigned = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = 1, Slots = [push, null, null] },
        });
        var plan = assigned.Value!.Id;
        // The client postpones day 3's session to day 4.
        var postponed = (await Sessions(plan))[1];
        await _fx.Db.ScheduledWorkouts.Where(s => s.Id == postponed.Id)
            .ExecuteUpdateAsync(u => u.SetProperty(s => s.ScheduledDate, Tomorrow.AddDays(4)));

        await _builder.ExtendClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, 14);
        await _builder.ExtendClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, 14);

        // Day 7 is slot 1, a rest day: the extension carries on from the calendar, not from
        // the postponed session, and leaves that session where the client put it.
        Assert.Equal([0, 4, 6, 9, 12], (await Sessions(plan)).Select(s => (int)(s.ScheduledDate - Tomorrow).TotalDays));
        Assert.Equal(14, (await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == plan)).DurationDays);
    }

    [Fact]
    public async Task ExtendingAPlanThatRanOutLaysNothingInThePast()
    {
        var (saved, push, _) = await PushPullProgramme();
        var assigned = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = 1, Slots = [push] },
        });
        var plan = assigned.Value!.Id;
        // The plan started a month ago and its week is long over.
        var monthAgo = Tomorrow.AddDays(-31);
        await _fx.Db.WorkoutPlans.Where(p => p.Id == plan).ExecuteUpdateAsync(u => u.SetProperty(p => p.StartDate, monthAgo));
        await _fx.Db.ScheduledWorkouts.Where(s => s.WorkoutPlanId == plan).ExecuteDeleteAsync();
        _fx.Db.ChangeTracker.Clear();

        await _builder.ExtendClientPlanScheduleAsync(_trainer.Id, _client.Id, plan, 31 + 14);

        var days = (await Sessions(plan)).Select(s => s.ScheduledDate).ToList();
        Assert.NotEmpty(days);
        Assert.All(days, d => Assert.True(d >= DateTime.UtcNow.Date.AddDays(-1), $"{d:O} is in the past"));
        Assert.Equal(31 + 14, (await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == plan)).DurationDays);
    }

    [Fact]
    public async Task AClientsOwnPushLeavesATrainersScheduleAlone()
    {
        var plan = await AssignCycle(weeks: 1);
        var stored = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == plan);

        // What the phone sends when it renames or activates a copy it pulled before the Cycle.
        await new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)).UpdatePlanAsync(
            plan, _client.Id, new WorkoutPlanRequestDto
            {
                Name = "Renamed",
                StartDate = DateTime.UtcNow.AddDays(-30),
                CyclePatternJson = "",
                IsFreeChoice = true,
                DurationDays = null,
            });

        var after = await _fx.Db.WorkoutPlans.AsNoTracking().SingleAsync(p => p.Id == plan);
        Assert.Equal("Renamed", after.Name);
        Assert.Equal((stored.StartDate, stored.CyclePatternJson, stored.IsFreeChoice, stored.DurationDays),
            (after.StartDate, after.CyclePatternJson, after.IsFreeChoice, after.DurationDays));
    }

    [Fact]
    public async Task OnlyATrainerPlanOfTheirsTakesTheirSchedule()
    {
        var own = _fx.AddPlan(_client.Id, "My own", isActive: false);
        var plan = await AssignCycle(weeks: 1);
        var elsewhere = _fx.AddWorkout(_client.Id, "Not in this plan");

        Assert.Equal(TrainerWorkoutStatus.NotTrainerPlan, (await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, own.Id,
            new SetPlanScheduleRequestDto { IsFreeChoice = true, StartDate = Tomorrow })).Status);
        Assert.Equal(TrainerWorkoutStatus.InvalidSchedule, (await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan,
            new SetPlanScheduleRequestDto { StartDate = Tomorrow, Weeks = 1, Slots = [elsewhere.Id] })).Status);
        Assert.Equal(TrainerWorkoutStatus.InvalidSchedule, (await _builder.SetClientPlanScheduleAsync(_trainer.Id, _client.Id, plan,
            new SetPlanScheduleRequestDto { IsFreeChoice = true, StartDate = Tomorrow.AddDays(-5) })).Status);
    }

    /// <summary>A programme of a Push and a Pull day, and the two days' ids.</summary>
    private async Task<(ProgrammeDto Saved, Guid Push, Guid Pull)> PushPullProgramme()
    {
        var bench = AddExercise(null, "Bench Press");
        var row = AddExercise(null, "Barbell Row");
        var saved = await Create(_trainer.Id, Programme("Block", Day("Push", Ex(bench.Id, "8")), Day("Pull", Ex(row.Id, "8"))));
        return (saved, saved.Days.Single(d => d.Name == "Push").Id, saved.Days.Single(d => d.Name == "Pull").Id);
    }

    /// <summary>Assigns the Push/Pull programme as a Cycle of Push every day, and returns the copy's id.</summary>
    private async Task<Guid> AssignCycle(int weeks)
    {
        var (saved, push, _) = await PushPullProgramme();
        var result = await _programmes.AssignAsync(_trainer.Id, saved.Id, new AssignProgrammeRequestDto
        {
            ClientId = _client.Id,
            Schedule = new AssignScheduleDto { StartDate = Tomorrow, Weeks = weeks, Slots = [push] },
        });
        return result.Value!.Id;
    }

    private async Task<Dictionary<string, Guid?>> CopiesByName(Guid planId)
    {
        var ids = await _fx.Db.WorkoutPlanWorkouts.AsNoTracking().Where(l => l.PlanId == planId).Select(l => l.WorkoutId).ToListAsync();
        return await _fx.Db.Workouts.AsNoTracking().Where(w => ids.Contains(w.Id)).ToDictionaryAsync(w => w.Name, w => (Guid?)w.Id);
    }

    private Task<List<ScheduledWorkout>> Sessions(Guid planId) =>
        _fx.Db.ScheduledWorkouts.AsNoTracking().Include(s => s.Exercises)
            .Where(s => s.WorkoutPlanId == planId).OrderBy(s => s.ScheduledDate).ToListAsync();

    // ── The licence ──────────────────────────────────────────────────────────

    /// <summary>A lapsed licence makes the console read-only, so every write on the library
    /// carries the filter and no read does. Reflection, because the filter is an attribute a
    /// new action can forget and nothing else would notice.</summary>
    [Fact]
    public void EveryLibraryWriteNeedsALicenceAndNoReadDoes()
    {
        var actions = typeof(TrainerProgrammeController)
            .GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly);
        Assert.NotEmpty(actions);

        foreach (var action in actions)
        {
            var isRead = action.GetCustomAttributes<HttpGetAttribute>().Any();
            var hasFilter = action.GetCustomAttributes<ServiceFilterAttribute>()
                .Any(f => f.ServiceType == typeof(RequireEntitledLicenceFilter));

            Assert.True(hasFilter != isRead, $"{action.Name}: a {(isRead ? "read" : "write")} {(hasFilter ? "has" : "lacks")} the licence filter");
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private async Task<ProgrammeDto> Create(Guid trainerId, ProgrammeRequestDto request)
    {
        var result = await _programmes.CreateProgrammeAsync(trainerId, request);
        Assert.Equal(TrainerWorkoutStatus.Ok, result.Status);
        return result.Value!;
    }

    private static ProgrammeRequestDto Programme(string name, params ProgrammeDayRequestDto[] days) =>
        new() { Name = name, Days = [.. days] };

    private static ProgrammeDayRequestDto Day(string name, params ClientWorkoutExerciseRequestDto[] exercises) =>
        new() { Name = name, Exercises = [.. exercises] };

    private static ClientWorkoutExerciseRequestDto Ex(Guid exerciseId, params string[] targetReps) =>
        new() { ExerciseId = exerciseId, TargetReps = [.. targetReps] };

    private Exercise AddExercise(Guid? userId, string name)
    {
        var exercise = new Exercise { Id = Guid.NewGuid(), UserId = userId, Name = name };
        _fx.Db.Exercise.Add(exercise);
        _fx.Db.SaveChanges();
        return exercise;
    }
}
