using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Client Detail's strength card, and specifically why it showed "no strength data"
/// for clients who had trained every week.
///
/// The query used to require <c>ScheduledWorkoutExercise.IsCompleted</c>, a flag set
/// by exactly one endpoint (<c>PATCH .../exercises/{id}/complete</c>) that no shipped
/// client calls — the device never sends completion for a session's individual
/// exercise entries, only for its logged sets. The flag was therefore false on every
/// entry the app had ever created, and the card was empty for every client who had
/// ever logged anything. See docs/trainer-session-review.md.
/// </summary>
public class TrainerStrengthProgressionTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly TrainerConsoleService _console;
    private readonly User _trainer;
    private readonly User _client;
    private readonly Exercise _squat;

    public TrainerStrengthProgressionTests()
    {
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _client = _fx.AddUser("Marco", "Fenn");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);

        _squat = new Exercise { Id = Guid.NewGuid(), Name = "Back Squat" };
        _fx.Db.Exercise.Add(_squat);
        _fx.Db.SaveChanges();

        _console = new TrainerConsoleService(
            new ActiveRelationshipStub(_trainer.Id, _client.Id),
            null!,
            new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            null!,
            null!,
            new ExerciseService(new ExerciseRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            null!,
            null!,
            null!, null!, new WeeklyCheckInRepository(_fx.Db));
    }

    public void Dispose() => _fx.Dispose();

    [Fact]
    public async Task ShowsSetsLoggedUnderAnEntryTheAppNeverMarkedComplete()
    {
        var workout = AddWorkout("Lower A");
        var exercise = AddWorkoutExercise(workout);
        var plan = AddPlan("Spring Block", isActive: true);
        var session = AddSession(workout, plan, DaysAgo(2));

        // The entry's own IsCompleted is left false — that's what the app actually
        // sends. Only the sets say the client trained.
        var entry = AddScheduledEntry(session, exercise, isCompleted: false);
        AddSet(entry, setNumber: 1, reps: 5, weight: 100, setType: 0);

        var progression = await LoadStrength();

        var row = Assert.Single(progression);
        Assert.Equal(exercise.Id, row.ExerciseId);
        Assert.Equal("Back Squat", row.ExerciseName);
        Assert.Equal(100, row.CurrentWeight);
    }

    [Fact]
    public async Task DeltaComparesTheTopSetOfEachSessionNotEachOther()
    {
        var workout = AddWorkout("Lower A");
        var exercise = AddWorkoutExercise(workout);
        var plan = AddPlan("Spring Block", isActive: true);

        var first = AddSession(workout, plan, DaysAgo(9));
        var firstEntry = AddScheduledEntry(first, exercise, isCompleted: false);
        AddSet(firstEntry, setNumber: 1, reps: 5, weight: 100, setType: 0);

        var second = AddSession(workout, plan, DaysAgo(2));
        var secondEntry = AddScheduledEntry(second, exercise, isCompleted: false);
        // Two sets in the same session, on the same date: the higher one is the
        // session's working weight, not a "delta" against its own sibling set.
        AddSet(secondEntry, setNumber: 1, reps: 5, weight: 100, setType: 0);
        AddSet(secondEntry, setNumber: 2, reps: 5, weight: 105, setType: 0);

        var row = Assert.Single(await LoadStrength());

        Assert.Equal(105, row.CurrentWeight);
        Assert.Equal(5, row.DeltaFromPrevious);
    }

    [Fact]
    public async Task IgnoresWarmUpsAndUncompletedSets()
    {
        var workout = AddWorkout("Lower A");
        var exercise = AddWorkoutExercise(workout);
        var plan = AddPlan("Spring Block", isActive: true);
        var session = AddSession(workout, plan, DaysAgo(1));
        var entry = AddScheduledEntry(session, exercise, isCompleted: false);

        AddSet(entry, setNumber: 1, reps: 5, weight: 140, setType: WorkoutSet.WarmUpSetType);
        AddSet(entry, setNumber: 2, reps: 5, weight: 100, setType: 0, isCompleted: false);
        AddSet(entry, setNumber: 3, reps: 5, weight: 95, setType: 0);

        var row = Assert.Single(await LoadStrength());

        Assert.Equal(95, row.CurrentWeight);
    }

    [Fact]
    public async Task OmitsAnExerciseWithNoWeightedWorkingSets()
    {
        var workout = AddWorkout("Conditioning");
        var exercise = AddWorkoutExercise(workout);
        var plan = AddPlan("Spring Block", isActive: true);
        var session = AddSession(workout, plan, DaysAgo(1));
        var entry = AddScheduledEntry(session, exercise, isCompleted: false);

        // Bodyweight: no weight recorded at all.
        AddSet(entry, setNumber: 1, reps: 20, weight: null, setType: 0);

        Assert.Empty(await LoadStrength());
    }

    // ── Seeding ─────────────────────────────────────────────────────────────

    private static DateTime DaysAgo(int days) => DateTime.UtcNow.Date.AddDays(-days);

    private async Task<List<StrengthProgressionDto>> LoadStrength() =>
        (await _console.GetClientWorkoutSummaryAsync(_trainer.Id, _client.Id))!.StrengthProgression;

    private Workout AddWorkout(string name)
    {
        var workout = new Workout { Id = Guid.NewGuid(), UserId = _client.Id, Name = name };
        _fx.Db.Workouts.Add(workout);
        _fx.Db.SaveChanges();
        return workout;
    }

    private WorkoutPlan AddPlan(string name, bool isActive)
    {
        var plan = new WorkoutPlan
        {
            Id = Guid.NewGuid(),
            UserId = _client.Id,
            Name = name,
            IsActive = isActive,
            StartDate = DaysAgo(60),
            CreatedAt = DaysAgo(60),
        };
        _fx.Db.WorkoutPlans.Add(plan);
        _fx.Db.SaveChanges();
        return plan;
    }

    private WorkoutExercise AddWorkoutExercise(Workout workout)
    {
        var we = new WorkoutExercise
        {
            Id = Guid.NewGuid(),
            WorkoutId = workout.Id,
            ExerciseId = _squat.Id,
            OrderPosition = _fx.Db.WorkoutExercises.Count(e => e.WorkoutId == workout.Id),
        };
        _fx.Db.WorkoutExercises.Add(we);
        _fx.Db.SaveChanges();
        return we;
    }

    private ScheduledWorkout AddSession(Workout workout, WorkoutPlan? plan, DateTime date)
    {
        var session = new ScheduledWorkout
        {
            Id = Guid.NewGuid(),
            WorkoutId = workout.Id,
            WorkoutPlanId = plan?.Id,
            ScheduledDate = date,
            CreatedAt = date,
            IsCompleted = false,
        };
        _fx.Db.ScheduledWorkouts.Add(session);
        _fx.Db.SaveChanges();
        return session;
    }

    private ScheduledWorkoutExercise AddScheduledEntry(
        ScheduledWorkout session, WorkoutExercise exercise, bool isCompleted)
    {
        var entry = new ScheduledWorkoutExercise
        {
            Id = Guid.NewGuid(),
            ScheduledWorkoutId = session.Id,
            WorkoutExerciseId = exercise.Id,
            IsCompleted = isCompleted,
        };
        _fx.Db.ScheduledWorkoutExercises.Add(entry);
        _fx.Db.SaveChanges();
        return entry;
    }

    private void AddSet(
        ScheduledWorkoutExercise entry,
        int setNumber,
        int reps,
        double? weight,
        int setType,
        bool isCompleted = true)
    {
        _fx.Db.WorkoutSets.Add(new WorkoutSet
        {
            Id = Guid.NewGuid(),
            ScheduledWorkoutExerciseId = entry.Id,
            SetNumber = setNumber,
            Reps = reps,
            Weight = weight,
            WeightUnit = weight is null ? null : "kg",
            SetType = setType,
            IsCompleted = isCompleted,
        });
        _fx.Db.SaveChanges();
    }
}
