using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-012: a meal or workout that is the caller's could point at a food or a custom
/// exercise that is someone else's. These pin the refusal, and, because a refused push never
/// leaves the phone (docs/mobile-data-usage.md), every kind of reference a syncing device or
/// the console really sends still being stored.
/// </summary>
public class ForeignReferenceTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly User _me;
    private readonly User _other;
    private readonly MealService _meals;
    private readonly WorkoutService _workouts;

    public ForeignReferenceTests()
    {
        _me = _fx.AddUser("Mira");
        _other = _fx.AddUser("Otto");
        _meals = new MealService(new MealRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
        _workouts = new WorkoutService(new WorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
    }

    public void Dispose() => _fx.Dispose();

    private Meal MyMeal() => _fx.AddMeal(_me.Id, new DateTime(2026, 11, 2, 0, 0, 0, DateTimeKind.Utc));

    private Exercise AddExercise(Guid? ownerId, Guid? sourceId = null)
    {
        var exercise = new Exercise
        {
            Id = Guid.NewGuid(),
            Name = "Cable Fly",
            UserId = ownerId,
            IsCustom = ownerId != null,
            SourceExerciseId = sourceId,
        };
        _fx.Db.Exercise.Add(exercise);
        _fx.Db.SaveChanges();
        return exercise;
    }

    private static WorkoutExerciseRequestDto Entry(Guid exerciseId, int position = 0, Guid? id = null) =>
        new() { Id = id, ExerciseId = exerciseId, OrderPosition = position };

    // ── Food ────────────────────────────────────────────────

    [Fact]
    public async Task AnotherUsersFoodIsRefusedByTheSingleAdd()
    {
        var meal = MyMeal();
        var theirs = _fx.AddFoodItem(_other.Id);

        Assert.Null(await _meals.AddFoodToMealAsync(meal.Id, _me.Id, theirs.Id));

        Assert.Empty(_fx.Db.MealFoodEntries.AsNoTracking());
    }

    [Fact]
    public async Task AnotherUsersFoodRefusesTheWholeBatchAndStoresNothing()
    {
        var meal = MyMeal();
        var mine = _fx.AddFoodItem(_me.Id);
        var theirs = _fx.AddFoodItem(_other.Id);

        var stored = await _meals.AddFoodsToMealBatchAsync(meal.Id, _me.Id,
        [
            new() { Id = Guid.NewGuid(), FoodItemId = mine.Id },
            new() { Id = Guid.NewGuid(), FoodItemId = theirs.Id },
        ]);

        Assert.Null(stored);
        Assert.Empty(_fx.Db.MealFoodEntries.AsNoTracking());
    }

    [Fact]
    public async Task MyOwnFoodAndAFoodTheServerNeverSawAreStillStored()
    {
        // The second is a meal that outlived its food: no foreign key, and the app's meal must
        // still reach the server (docs/sync-dangling-references.md).
        var meal = MyMeal();
        var mine = _fx.AddFoodItem(_me.Id);
        var unknown = Guid.NewGuid();

        var stored = await _meals.AddFoodsToMealBatchAsync(meal.Id, _me.Id,
        [
            new() { Id = Guid.NewGuid(), FoodItemId = mine.Id },
            new() { Id = Guid.NewGuid(), FoodItemId = unknown },
        ]);
        var single = await _meals.AddFoodToMealAsync(meal.Id, _me.Id, mine.Id);

        Assert.Equal([mine.Id, unknown], stored!.Select(e => e.FoodItemId));
        Assert.NotNull(single);
        Assert.Equal(3, _fx.Db.MealFoodEntries.AsNoTracking().Count());
    }

    // ── Exercises ───────────────────────────────────────────

    [Fact]
    public async Task AnotherUsersExerciseIsRefusedOnAdd()
    {
        var workout = _fx.AddWorkout(_me.Id);
        var theirs = AddExercise(_other.Id);

        Assert.Null(await _workouts.AddExerciseToWorkoutAsync(workout.Id, _me.Id, Entry(theirs.Id, id: Guid.NewGuid())));

        Assert.Empty(_fx.Db.WorkoutExercises.AsNoTracking());
    }

    [Fact]
    public async Task ABatchLeavesOutAnotherUsersExerciseAndStoresTheRest()
    {
        // The batch answers per item (requestedId), so one refused item doesn't cost the
        // device the others.
        var workout = _fx.AddWorkout(_me.Id);
        var theirs = AddExercise(_other.Id);
        var mine = AddExercise(_me.Id);
        var mineId = Guid.NewGuid();

        var stored = await _workouts.AddExercisesToWorkoutBatchAsync(workout.Id, _me.Id,
        [
            Entry(theirs.Id, 0, Guid.NewGuid()),
            Entry(mine.Id, 1, mineId),
        ]);

        Assert.Equal([mineId], stored!.Select(e => e.RequestedId));
        Assert.Equal(mine.Id, _fx.Db.WorkoutExercises.AsNoTracking().Single().ExerciseId);
    }

    [Fact]
    public async Task AnUpdateCannotSwapInAnotherUsersExercise()
    {
        var workout = _fx.AddWorkout(_me.Id);
        var mine = AddExercise(_me.Id);
        var theirs = AddExercise(_other.Id);
        var entry = _fx.AddWorkoutExercise(workout.Id, mine.Id);

        Assert.Null(await _workouts.UpdateWorkoutExerciseAsync(entry.Id, _me.Id, Entry(theirs.Id)));
        // The same id sent again as a create is resolved to an update of it.
        Assert.Null(await _workouts.AddExerciseToWorkoutAsync(workout.Id, _me.Id, Entry(theirs.Id, id: entry.Id)));

        Assert.Equal(mine.Id, _fx.Db.WorkoutExercises.AsNoTracking().Single().ExerciseId);
    }

    [Fact]
    public async Task EveryReferenceADeviceSendsIsStillStored()
    {
        var workout = _fx.AddWorkout(_me.Id);
        Guid[] sent =
        [
            AddExercise(ownerId: null).Id,                              // a built-in
            AddExercise(_me.Id).Id,                                     // my own custom exercise
            AddExercise(_me.Id, sourceId: AddExercise(_other.Id).Id).Id, // my copy of my trainer's
            Guid.NewGuid(),                                             // a built-in seeded on the device only
        ];

        var stored = await _workouts.AddExercisesToWorkoutBatchAsync(workout.Id, _me.Id,
            [.. sent.Select((id, i) => Entry(id, i, Guid.NewGuid()))]);

        Assert.Equal(sent, stored!.Select(e => e.ExerciseId));
    }

    // ── A session's swap ───────────────────────────────────

    [Fact]
    public async Task AnotherUsersExerciseIsRefusedAsASwapAndAnyOtherIsStored()
    {
        var workout = _fx.AddWorkout(_me.Id);
        var slot = _fx.AddWorkoutExercise(workout.Id, AddExercise(ownerId: null).Id);
        var session = _fx.AddSession(workout.Id, new DateTime(2026, 12, 10, 0, 0, 0, DateTimeKind.Utc));
        var entryId = _fx.AddLoggedSet(session.Id, slot.Id, weight: 65).ScheduledWorkoutExerciseId;
        var sessions = new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
        Guid? Stored() => _fx.Db.ScheduledWorkoutExercises.AsNoTracking().Single(e => e.Id == entryId).OverrideExerciseId;

        Assert.False(await sessions.UpdateExerciseOverrideAsync(entryId, _me.Id, AddExercise(_other.Id).Id));
        Assert.Null(Stored());

        // As for a workout's entries: a built-in, my own, or one the server doesn't hold.
        foreach (var id in new[] { AddExercise(ownerId: null).Id, AddExercise(_me.Id).Id, Guid.NewGuid() })
        {
            Assert.True(await sessions.UpdateExerciseOverrideAsync(entryId, _me.Id, id));
            Assert.Equal(id, Stored());
        }
    }
}
