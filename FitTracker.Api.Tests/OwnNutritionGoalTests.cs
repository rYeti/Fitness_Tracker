using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// A user's own nutrition goals: macros and a rest-day set beside their calorie goal.
/// See docs/own-nutrition-goals.md.
/// </summary>
public class OwnNutritionGoalTests : IDisposable
{
    private static DateTime Stored(int day) => new(2026, 8, day - 1, 22, 0, 0, DateTimeKind.Utc);

    private readonly DbFixture _fx = new();
    private readonly Guid _trainerId;
    private readonly Guid _clientId;

    public OwnNutritionGoalTests()
    {
        _trainerId = _fx.AddUser("Dana", "Whitfield").Id;
        _clientId = _fx.AddUser("Marco", "Fenn").Id;
        _fx.AddRelationship(_trainerId, _clientId, TrainerClientStatus.Active);
    }

    public void Dispose() => _fx.Dispose();

    private UserSettingsService Settings => new(new UserSettingsRepository(_fx.Db));

    private static NutritionTargetsDto Split => new()
    {
        TrainingDay = new DayTargetsDto { Calories = 2600, ProteinG = 170, CarbsG = 300 },
        RestDay = new DayTargetsDto { Calories = 2100, ProteinG = 170, CarbsG = 180 },
    };

    private async Task<NutritionTargetsDto> StoredGoalsAsync()
    {
        _fx.Db.ChangeTracker.Clear();
        return (await Settings.GetSettingsAsync(_clientId))!.Goals!;
    }

    [Fact]
    public async Task APutWithoutGoalsLeavesThemAndAPutWithGoalsReplacesThemWhole()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2600, Goals = Split });

        // Every build before goals sends the whole row without them: a theme change on an
        // old phone, with a new calorie goal typed there too.
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2500, ThemeMode = "dark" });
        var kept = await StoredGoalsAsync();
        Assert.Equal(2500, kept.TrainingDay.Calories);
        Assert.Equal(170, kept.TrainingDay.ProteinG);
        Assert.Equal(2100, kept.RestDay!.Calories);
        Assert.Equal(180, kept.RestDay.CarbsG);

        // Present, the object is the whole set: what it leaves out is cleared.
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto
        {
            DailyCalorieGoal = 2400,
            Goals = new NutritionTargetsDto { TrainingDay = new DayTargetsDto { Calories = 2400, FatG = 70 } },
        });
        var replaced = await StoredGoalsAsync();
        Assert.Equal(2400, replaced.TrainingDay.Calories);
        Assert.Null(replaced.TrainingDay.ProteinG);
        Assert.Equal(70, replaced.TrainingDay.FatG);
        Assert.Null(replaced.RestDay);
    }

    [Fact]
    public async Task WithNoTrainerTargetsTheConsoleMeasuresARestDayAgainstTheClientsOwnRestDayGoals()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2600, Goals = Split });
        var workout = _fx.AddWorkout(_clientId);
        _fx.AddWorkoutExercise(workout.Id, Guid.NewGuid());
        _fx.AddSession(workout.Id, Stored(21));

        var nutrition = new TrainerClientNutritionService(
            new ActiveRelationshipStub(_trainerId, _clientId),
            new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new MealService(new MealRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new FoodItemService(new FoodItemRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            Settings,
            new TrainerNutrientPinRepository(_fx.Db),
            new MealTemplateService(new MealTemplateRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)));

        var summary = await nutrition.GetClientNutritionSummaryAsync(_trainerId, _clientId, new DateTime(2026, 8, 20));

        Assert.False(summary!.IsTrainingDay);
        Assert.Equal(2100, summary.DayTargets.Calories);
        Assert.Equal(180, summary.DayTargets.CarbsG);
        Assert.Null(summary.Targets);
        var goals = summary.SevenDayTrend.ToDictionary(d => d.Date.Day, d => d.Goal);
        Assert.Equal(2100, goals[20]);
        // The 21st is outside a window ending on the 20th; the 19th is a rest day too.
        Assert.Equal(2100, goals[19]);
    }
}
