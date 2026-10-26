using System.Reflection;
using FitTracker.Api.Controllers;
using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using Microsoft.AspNetCore.Mvc;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Nutrition targets a trainer sets for a client, and meal templates a trainer sends one.
/// See docs/trainer-nutrition-targets.md.
///
/// The targets live beside the client's own calorie goal on their settings row, and the
/// client's PUT of that row is a whole-row replace sent by every device with any unsent
/// edit. Nothing in the compiler stops that PUT from copying a field it shouldn't, or a
/// relationship from ending with the targets still locking the client's goal — both
/// compile, answer 200 and look right until the client next changes their theme.
/// </summary>
public class TrainerNutritionTargetTests : IDisposable
{
    /// <summary>A day marker as a client in Berlin stores it: local midnight, in UTC.</summary>
    private static DateTime Stored(int day) => new(2026, 8, day - 1, 22, 0, 0, DateTimeKind.Utc);
    private static readonly DateTime TheTwentyFirst = new(2026, 8, 21);

    private readonly DbFixture _fx = new();
    private readonly TrainerClientNutritionService _nutrition;
    private readonly Guid _trainerId;
    private readonly Guid _clientId;

    private static NutritionTargetsDto EveryDay => new()
    {
        TrainingDay = new DayTargetsDto { Calories = 2600, ProteinG = 180, CarbsG = 300, FatG = 75 },
    };

    private static NutritionTargetsDto TrainingAndRest => new()
    {
        TrainingDay = new DayTargetsDto { Calories = 2800, ProteinG = 180, CarbsG = 340, FatG = 75 },
        RestDay = new DayTargetsDto { Calories = 2200, ProteinG = 180, CarbsG = 200 },
    };

    public TrainerNutritionTargetTests()
    {
        _trainerId = _fx.AddUser("Dana", "Whitfield").Id;
        _clientId = _fx.AddUser("Marco", "Fenn").Id;
        _fx.AddRelationship(_trainerId, _clientId, TrainerClientStatus.Active);

        _nutrition = new TrainerClientNutritionService(
            new ActiveRelationshipStub(_trainerId, _clientId),
            new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new MealService(new MealRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            new FoodItemService(new FoodItemRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
            Settings,
            new TrainerNutrientPinRepository(_fx.Db),
            Templates);
    }

    public void Dispose() => _fx.Dispose();

    private UserSettingsService Settings => new(new UserSettingsRepository(_fx.Db));
    private MealTemplateService Templates => new(new MealTemplateRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));

    private async Task<UserSettingsResponseDto> ClientSettingsAsync()
    {
        _fx.Db.ChangeTracker.Clear();
        return (await Settings.GetSettingsAsync(_clientId))!;
    }

    // ── Setting and clearing ─────────────────────────────────────────────────

    [Fact]
    public async Task TheTrainersTargetsReachTheClientsSettings()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });

        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, TrainingAndRest);

        var settings = await ClientSettingsAsync();
        Assert.Equal(2800, settings.TrainerTargets!.TrainingDay.Calories);
        Assert.Equal(2200, settings.TrainerTargets.RestDay!.Calories);
        Assert.Null(settings.TrainerTargets.RestDay.FatG);
        // Beside the client's own goal, not over it.
        Assert.Equal(2100, settings.DailyCalorieGoal);
    }

    [Fact]
    public async Task AClientWhoNeverSavedSettingsGetsARow()
    {
        var result = await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        Assert.Equal(2600, result!.TrainingDay.Calories);
        var settings = await ClientSettingsAsync();
        Assert.Equal(2600, settings.TrainerTargets!.TrainingDay.Calories);
        // The defaults every reader already assumes for a missing row.
        Assert.Equal(UserSettings.DefaultDailyCalorieGoal, settings.DailyCalorieGoal);
        // But no weights: a default there was shown to the client as their own progress
        // (docs/weight-goal-defaults.md).
        Assert.Null(settings.StartingWeight);
        Assert.Null(settings.GoalWeight);
    }

    [Fact]
    public async Task TheClientsOwnSaveLeavesTheTargetsAlone()
    {
        // The settings PUT is a whole-row replace, sent by any device with an unsent edit —
        // a theme switch is enough. Were it to copy the targets, it would wipe the trainer's
        // with whatever the client's app last had.
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { ThemeMode = "dark", DailyCalorieGoal = 1900 });

        var settings = await ClientSettingsAsync();
        Assert.Equal(2600, settings.TrainerTargets!.TrainingDay.Calories);
        Assert.Equal(1900, settings.DailyCalorieGoal);
    }

    [Fact]
    public async Task SettingAgainWithoutARestDayMakesEveryDayTheSame()
    {
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, TrainingAndRest);

        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        Assert.Null((await ClientSettingsAsync()).TrainerTargets!.RestDay);
    }

    [Fact]
    public async Task ClearingHandsTheClientBackTheirOwnGoal()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        Assert.True(await _nutrition.ClearClientNutritionTargetsAsync(_trainerId, _clientId));

        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
        var summary = await _nutrition.GetClientNutritionSummaryAsync(_trainerId, _clientId, TheTwentyFirst);
        Assert.Equal(2100, summary!.CalorieGoal);
        Assert.Null(summary.DayTargets.ProteinG);
    }

    [Fact]
    public async Task ATrainerWhoIsntTheClientsCantSetOrClear()
    {
        var stranger = _fx.AddUser("Lena", "Brandt").Id;

        Assert.Null(await _nutrition.SetClientNutritionTargetsAsync(stranger, _clientId, EveryDay));
        Assert.False(await _nutrition.ClearClientNutritionTargetsAsync(stranger, _clientId));
        Assert.Null(await Settings.GetSettingsAsync(_clientId));
    }

    [Theory]
    [InlineData(nameof(TrainerConsoleController.SetClientNutritionTargets), true)]
    [InlineData(nameof(TrainerConsoleController.SendMealTemplate), true)]
    // A lapsed trainer can still let go of a client: the targets lock the client's own goal,
    // and the trainee app has no way for the client to end the relationship themselves.
    [InlineData(nameof(TrainerConsoleController.ClearClientNutritionTargets), false)]
    public void OnlyTheWritesThatGiveSomethingNeedALicence(string action, bool filtered)
    {
        var method = typeof(TrainerConsoleController).GetMethod(action)!;
        var hasFilter = method.GetCustomAttributes<ServiceFilterAttribute>()
            .Any(f => f.ServiceType == typeof(RequireEntitledLicenceFilter));

        Assert.Equal(filtered, hasFilter);
    }

    // ── What the console measures a day against ─────────────────────────────

    [Fact]
    public async Task TheSummaryMeasuresTheDayAgainstTheTrainersTargets()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        var summary = await _nutrition.GetClientNutritionSummaryAsync(_trainerId, _clientId, TheTwentyFirst);

        Assert.Equal(2600, summary!.CalorieGoal);
        Assert.Equal(180, summary.DayTargets.ProteinG);
        Assert.Equal(2600, summary.Targets!.TrainingDay.Calories);
        // Every day is the same, so which kind of day it was is never asked.
        Assert.Null(summary.IsTrainingDay);
        Assert.All(summary.SevenDayTrend, day => Assert.Equal(2600, day.Goal));
    }

    [Fact]
    public async Task ARestDayIsMeasuredAgainstTheRestDayTarget()
    {
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, TrainingAndRest);
        var exercise = Guid.NewGuid();

        // The 21st: a workout with an exercise — a training day, stored as Berlin's midnight
        // (the 20th, 22:00 UTC), which must still count for the 21st.
        var push = _fx.AddWorkout(_clientId);
        _fx.AddWorkoutExercise(push.Id, exercise);
        _fx.AddSession(push.Id, Stored(21));

        // The 20th: the trainee app's cycle plan schedules a "Rest Day" workout with no
        // exercises. A session, but not a training day.
        var rest = _fx.AddWorkout(_clientId, "Rest Day");
        _fx.AddSession(rest.Id, Stored(20));

        // The 19th: a session from a plan the client left and never touched — not their
        // programme any more (docs/trainer-session-review.md).
        var oldPlan = _fx.AddPlan(_clientId, "Last block", isActive: false);
        _fx.AddSession(push.Id, Stored(19), planId: oldPlan.Id);

        // The 18th: an exercise the workout no longer has.
        var retired = _fx.AddWorkout(_clientId, "Old legs");
        var gone = _fx.AddWorkoutExercise(retired.Id, exercise);
        gone.RemovedAt = DateTime.UtcNow;
        _fx.Db.SaveChanges();
        _fx.AddSession(retired.Id, Stored(18));

        // The 17th: a session the client skipped is still a training day — the plan sets
        // the target, not how the day went.
        _fx.AddSession(push.Id, Stored(17), skipped: true);

        var summary = await _nutrition.GetClientNutritionSummaryAsync(_trainerId, _clientId, TheTwentyFirst);

        Assert.True(summary!.IsTrainingDay);
        Assert.Equal(2800, summary.CalorieGoal);
        Assert.Equal(340, summary.DayTargets.CarbsG);
        var goals = summary.SevenDayTrend.ToDictionary(d => d.Date.Day, d => d.Goal);
        Assert.Equal(2800, goals[21]);
        Assert.Equal(2200, goals[20]);
        Assert.Equal(2200, goals[19]);
        Assert.Equal(2200, goals[18]);
        Assert.Equal(2800, goals[17]);
        Assert.Equal(2200, goals[15]);
    }

    [Fact]
    public async Task OnARestDayTheDayTargetsAreTheRestDays()
    {
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, TrainingAndRest);

        var summary = await _nutrition.GetClientNutritionSummaryAsync(_trainerId, _clientId, TheTwentyFirst);

        Assert.False(summary!.IsTrainingDay);
        Assert.Equal(2200, summary.CalorieGoal);
        Assert.Equal(200, summary.DayTargets.CarbsG);
        Assert.Null(summary.DayTargets.FatG);
    }

    // ── When the trainer stops being the trainer ─────────────────────────────

    [Fact]
    public async Task RemovingTheRelationshipClearsTheTargets()
    {
        var relationship = await _fx.Db.TrainerClients.SingleAsync(t => t.TrainerId == _trainerId);
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        Assert.NotNull(await new TrainerClientRepository(_fx.Db).RemoveRelationshipAsync(relationship.Id, _clientId));

        // Left set, they would lock the client's goal to someone who can no longer see them.
        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    [Fact]
    public async Task AcceptingANewTrainerClearsThePreviousTrainersTargets()
    {
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);
        var next = _fx.AddUser("Aiko", "Mori").Id;
        _fx.AddLicence(next);
        var invite = _fx.AddRelationship(next, null, TrainerClientStatus.Pending);

        var accepted = await new TrainerClientRepository(_fx.Db).AcceptInviteAsync(invite.InviteCode, _clientId, ConsentVersions.TrainerSharing);

        Assert.Equal(AcceptInviteStatus.Ok, accepted.Status);
        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    [Fact]
    public async Task DeletingTheTrainersAccountClearsTheTargets()
    {
        await _nutrition.SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);
        _fx.Db.ChangeTracker.Clear();

        await new UserRepository(_fx.Db).DeleteUserAsync(_trainerId);

        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    // ── A write and the end of the relationship, interleaved ─────────────────
    //
    // Each of these plays the other request committing between the call's reads and its
    // first write (InterleavedCommit). See docs/security-nutrition-target-race.md: the
    // trainer's write and the end of the relationship each read what the other writes, so
    // each must take the relationship row before it reads, and the write must ask whether
    // the relationship is Active in the statement that takes it.

    private static string RevokeSql(Guid relationshipId) =>
        $"UPDATE \"TrainerClients\" SET \"Status\" = {(int)TrainerClientStatus.Revoked} WHERE \"Id\" = {InterleavedCommit.Sql(relationshipId)}";

    private string TrainersTargetsSql(Guid trainerId) =>
        $"UPDATE \"UserSettings\" SET \"TrainerTargetsSetById\" = {InterleavedCommit.Sql(trainerId)}, \"TrainerCalorieTarget\" = 1800 WHERE \"UserId\" = {InterleavedCommit.Sql(_clientId)}";

    private TrainerClientNutritionService NutritionWritingThrough(AppDbContext db) => new(
        new ActiveRelationshipStub(_trainerId, _clientId),
        new ScheduledWorkoutService(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
        new MealService(new MealRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
        new FoodItemService(new FoodItemRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db)),
        new UserSettingsService(new UserSettingsRepository(db)),
        new TrainerNutrientPinRepository(_fx.Db),
        Templates);

    [Fact]
    public async Task ATargetsWriteTheRelationshipEndedUnderneathWritesNothing()
    {
        // The console's PUT passes its Active check; the client removes the trainer before
        // the PUT writes. The removal found no targets to clear, so whatever the PUT wrote
        // next stayed on the client, set by someone who is no longer their trainer.
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });
        var relationship = await _fx.Db.TrainerClients.SingleAsync(t => t.TrainerId == _trainerId);
        await using var db = _fx.NewContext(new InterleavedCommit(RevokeSql(relationship.Id)));

        var result = await NutritionWritingThrough(db).SetClientNutritionTargetsAsync(_trainerId, _clientId, EveryDay);

        Assert.Null(result);
        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    [Fact]
    public async Task RemovingTheRelationshipClearsTargetsCommittedAfterItsCheck()
    {
        // The other order: the trainer's write commits after the removal looked for targets
        // to clear and before it marked the relationship Revoked.
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });
        var relationship = await _fx.Db.TrainerClients.SingleAsync(t => t.TrainerId == _trainerId);
        await using var db = _fx.NewContext(new InterleavedCommit(TrainersTargetsSql(_trainerId)));

        Assert.NotNull(await new TrainerClientRepository(db).RemoveRelationshipAsync(relationship.Id, _clientId));

        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    [Fact]
    public async Task AcceptingANewTrainerClearsTargetsCommittedAfterItsCheck()
    {
        await Settings.UpsertSettingsAsync(_clientId, new UserSettingsRequestDto { DailyCalorieGoal = 2100 });
        var next = _fx.AddUser("Aiko", "Mori").Id;
        _fx.AddLicence(next);
        var invite = _fx.AddRelationship(next, null, TrainerClientStatus.Pending);
        await using var db = _fx.NewContext(new InterleavedCommit(TrainersTargetsSql(_trainerId)));

        var accepted = await new TrainerClientRepository(db).AcceptInviteAsync(invite.InviteCode, _clientId, ConsentVersions.TrainerSharing);

        Assert.Equal(AcceptInviteStatus.Ok, accepted.Status);
        Assert.Null((await ClientSettingsAsync()).TrainerTargets);
    }

    // ── Sending a meal template ──────────────────────────────────────────────

    private async Task<MealTemplateResponseDto> TrainersTemplateAsync() =>
        await Templates.CreateAsync(new MealTemplateRequestDto
        {
            Name = "Overnight oats",
            Description = "Prep the night before",
            Category = "Breakfast",
            TotalWeightGrams = 420,
            Items =
            [
                new MealTemplateItemRequestDto
                {
                    FoodId = Guid.NewGuid(), FoodName = "Oats", Quantity = 80, Unit = "g",
                    Calories = 300, Protein = 11, Carbs = 50, Fat = 6,
                    ExtendedNutrientsJson = "{\"fibre\":0.008}",
                },
                new MealTemplateItemRequestDto
                {
                    FoodId = Guid.NewGuid(), FoodName = "Skyr", Quantity = 150, Unit = "g",
                    Calories = 95, Protein = 17, Carbs = 6, Fat = 0.3,
                },
            ],
        }, _trainerId);

    [Fact]
    public async Task ASentTemplateIsTheClientsCopy()
    {
        var source = await TrainersTemplateAsync();

        var copy = await _nutrition.SendMealTemplateAsync(_trainerId, _clientId,
            new SendMealTemplateRequestDto { TemplateId = source.Id, Id = Guid.NewGuid() });

        Assert.NotEqual(source.Id, copy!.Id);
        Assert.True(copy.SentByTrainer);
        Assert.Equal("Overnight oats", copy.Name);
        Assert.Equal("Prep the night before", copy.Description);
        Assert.Equal(420, copy.TotalWeightGrams);
        Assert.Equal(new[] { "Oats", "Skyr" }, copy.Items.Select(i => i.FoodName).OrderBy(n => n));
        // Copied as the opaque string it is, never parsed.
        Assert.Equal("{\"fibre\":0.008}", copy.Items.Single(i => i.FoodName == "Oats").ExtendedNutrientsJson);

        // In the client's templates — and the trainer's own is untouched, items and all.
        _fx.Db.ChangeTracker.Clear();
        Assert.Equal(copy.Id, Assert.Single(await Templates.GetAllAsync(_clientId)).Id);
        var stillTheTrainers = Assert.Single(await Templates.GetAllAsync(_trainerId));
        Assert.Equal(2, stillTheTrainers.Items.Count);
        Assert.False(stillTheTrainers.SentByTrainer);
    }

    [Fact]
    public async Task ATrainerCanOnlySendTheirOwnTemplates()
    {
        var someoneElses = await Templates.CreateAsync(new MealTemplateRequestDto { Name = "Not mine", Category = "Lunch" }, _clientId);

        var copy = await _nutrition.SendMealTemplateAsync(_trainerId, _clientId,
            new SendMealTemplateRequestDto { TemplateId = someoneElses.Id });

        Assert.Null(copy);
    }

    [Fact]
    public async Task ARetriedSendLeavesOneCopyAndKeepsTheClientsEdits()
    {
        var source = await TrainersTemplateAsync();
        var request = new SendMealTemplateRequestDto { TemplateId = source.Id, Id = Guid.NewGuid() };
        var first = await _nutrition.SendMealTemplateAsync(_trainerId, _clientId, request);
        await Templates.UpdateAsync(first!.Id, _clientId, new MealTemplateRequestDto { Name = "My oats", Category = "Breakfast" });
        _fx.Db.ChangeTracker.Clear();

        // The first answer was lost; the console sends the same request again.
        var retried = await _nutrition.SendMealTemplateAsync(_trainerId, _clientId, request);

        Assert.Equal(first.Id, retried!.Id);
        Assert.Equal("My oats", retried.Name);
        _fx.Db.ChangeTracker.Clear();
        Assert.Single(await Templates.GetAllAsync(_clientId));
    }

    [Fact]
    public async Task AClientsEditKeepsTheMarker()
    {
        var source = await TrainersTemplateAsync();
        var copy = await _nutrition.SendMealTemplateAsync(_trainerId, _clientId,
            new SendMealTemplateRequestDto { TemplateId = source.Id });

        var edited = await Templates.UpdateAsync(copy!.Id, _clientId, new MealTemplateRequestDto { Name = "My oats", Category = "Breakfast" });

        Assert.True(edited!.SentByTrainer);
    }

    [Fact]
    public async Task OnlyTheClientsActiveTrainerCanSend()
    {
        var stranger = _fx.AddUser("Lena", "Brandt").Id;
        var strangers = await Templates.CreateAsync(new MealTemplateRequestDto { Name = "Oats", Category = "Breakfast" }, stranger);

        Assert.Null(await _nutrition.SendMealTemplateAsync(stranger, _clientId,
            new SendMealTemplateRequestDto { TemplateId = strangers.Id }));
        _fx.Db.ChangeTracker.Clear();
        Assert.Empty(await Templates.GetAllAsync(_clientId));
    }
}
