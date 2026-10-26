using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The sync's list endpoints took a list of any length. Each item costs the server real work
/// (a set or template replace stores one row per item; an exercise or food batch runs one
/// create, with its own save, per item, and the change tracker it scans grows with every
/// one), so the only thing bounding a request was the body size. See
/// docs/security-batch-limits.md.
/// </summary>
public class BatchLimitTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly User _me;

    public BatchLimitTests() => _me = _fx.AddUser("Robin", "Hale");

    public void Dispose() => _fx.Dispose();

    private const int Over = BatchLimits.MaxItems + 1;

    private T WithCaller<T>(T controller) where T : ControllerBase
    {
        controller.ControllerContext = new ControllerContext
        {
            HttpContext = new DefaultHttpContext
            {
                User = new ClaimsPrincipal(new ClaimsIdentity(
                    [new Claim(ClaimTypes.NameIdentifier, _me.Id.ToString())],
                    authenticationType: "Test")),
            },
        };
        return controller;
    }

    private WorkoutController Workouts => WithCaller(new WorkoutController(
        new WorkoutService(new WorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db))));
    private ScheduledWorkoutController Sessions => WithCaller(new ScheduledWorkoutController(
        new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db))));
    private MealController Meals => WithCaller(new MealController(
        new MealService(new MealRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db))));
    private WorkoutPlanController Plans => WithCaller(new WorkoutPlanController(
        new WorkoutPlanService(new WorkoutPlanRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db))));

    private static List<T> Many<T>(int n, Func<int, T> item) => Enumerable.Range(0, n).Select(item).ToList();

    private static void AssertRefused(IActionResult result) =>
        Assert.Equal(StatusCodes.Status400BadRequest, Assert.IsAssignableFrom<IStatusCodeActionResult>(result).StatusCode);

    [Fact]
    public async Task EveryBatchRefusesOneItemOverTheCapAndStoresNothing()
    {
        var workout = _fx.AddWorkout(_me.Id);
        var we = _fx.AddWorkoutExercise(workout.Id, Guid.NewGuid());
        var session = _fx.AddSession(workout.Id, DateTime.UtcNow);
        var entry = _fx.AddLoggedSet(session.Id, we.Id).ScheduledWorkoutExerciseId;
        var meal = _fx.AddMeal(_me.Id, DateTime.UtcNow);
        var food = _fx.AddFoodItem(_me.Id);
        var plan = _fx.AddPlan(_me.Id, "Mine", isActive: true);
        var exerciseId = Guid.NewGuid();

        AssertRefused(await Workouts.AddExercisesBatch(workout.Id,
            Many(Over, i => new WorkoutExerciseRequestDto { ExerciseId = exerciseId, OrderPosition = i + 1 })));
        AssertRefused(await Workouts.AddSetTemplatesBatch(we.Id,
            Many(Over, i => new WorkoutSetTemplateRequestDto { SetNumber = i + 1, TargetReps = "5" })));
        AssertRefused(await Sessions.CreateExercisesBatch(session.Id,
            Many(Over, _ => new ScheduledExerciseBatchItemDto { WorkoutExerciseId = we.Id })));
        AssertRefused(await Sessions.AddSetsBatch(session.Id, entry,
            Many(Over, i => new WorkoutSetRequestDto { SetNumber = i + 1 })));
        AssertRefused(await Meals.AddFoodsBatch(meal.Id,
            Many(Over, _ => new MealFoodEntryRequestDto { Id = Guid.NewGuid(), FoodItemId = food.Id })));
        AssertRefused(await Plans.AddWorkoutsBatch(plan.Id, Many(Over, _ => workout.Id)));
        AssertRefused(await Plans.ReplaceWorkouts(plan.Id, Many(Over, _ => workout.Id)));

        _fx.Db.ChangeTracker.Clear();
        Assert.Single(await _fx.Db.WorkoutExercises.ToListAsync());
        Assert.Empty(await _fx.Db.WorkoutSetTemplates.ToListAsync());
        Assert.Single(await _fx.Db.ScheduledWorkoutExercises.ToListAsync());
        Assert.Single(await _fx.Db.WorkoutSets.ToListAsync());
        Assert.Empty(await _fx.Db.MealFoodEntries.ToListAsync());
        Assert.Empty(await _fx.Db.WorkoutPlanWorkouts.ToListAsync());
    }

    [Fact]
    public async Task AWholeLogOfExactlyTheCapIsStored()
    {
        // The cap is inclusive: a replace can't be split across requests (each would delete
        // the last), so the largest log the server takes has to be stored whole.
        var workout = _fx.AddWorkout(_me.Id);
        var we = _fx.AddWorkoutExercise(workout.Id, Guid.NewGuid());
        var session = _fx.AddSession(workout.Id, DateTime.UtcNow);
        var entry = _fx.AddLoggedSet(session.Id, we.Id).ScheduledWorkoutExerciseId;

        var result = await Sessions.AddSetsBatch(session.Id, entry,
            Many(BatchLimits.MaxItems, i => new WorkoutSetRequestDto { SetNumber = i + 1 }));

        Assert.IsType<OkObjectResult>(result);
        Assert.Equal(BatchLimits.MaxItems, await _fx.Db.WorkoutSets.CountAsync(s => s.ScheduledWorkoutExerciseId == entry));
    }
}
