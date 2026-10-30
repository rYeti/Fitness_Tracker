using System.ComponentModel.DataAnnotations;
using System.Reflection;
using FitTracker.Api.CheckIns;
using FitTracker.Api.Controllers;
using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The weekly check-in: a week's figures computed from the client's own logs, the client's
/// three answers, and the trainer's review. See docs/trainer-weekly-check-in.md.
///
/// Every date in here is seeded the way the phone writes it. Sessions and meals are a day
/// stored as a Berlin midnight (22:00 UTC the evening before), which a fixture seeded at UTC
/// midnight could never tell apart from the right answer; weigh-ins are wall-clock times
/// stored as UTC as they stand, which ClientDayWindow would move to the wrong day.
/// </summary>
public class WeeklyCheckInTests : IDisposable
{
    // The week under test: Monday 17 to Sunday 23 August 2026, check-in day Sunday.
    private static readonly DateOnly Sunday23 = new(2026, 8, 23);
    private static readonly DateOnly Sunday16 = new(2026, 8, 16);

    /// <summary>A day marker as a client in Berlin stores it: local midnight, in UTC.</summary>
    private static DateTime Stored(int day) => new DateTime(2026, 8, day, 0, 0, 0, DateTimeKind.Utc).AddHours(-2);

    private readonly DbFixture _fx = new();
    private readonly FakeClock _clock = new(new DateTime(2026, 8, 23, 12, 0, 0, DateTimeKind.Utc));
    private readonly User _trainer;
    private readonly User _client;
    private readonly TrainerClient _relationship;

    public WeeklyCheckInTests()
    {
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _client = _fx.AddUser("Marco", "Fenn");
        _relationship = _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);
        _relationship.AcceptedAt = new DateTime(2026, 8, 1, 9, 0, 0, DateTimeKind.Utc);
        _relationship.CheckInDay = 7;
        _fx.Db.SaveChanges();
        _fx.Db.ChangeTracker.Clear();
    }

    public void Dispose() => _fx.Dispose();

    private UserSettingsService Settings => new(new UserSettingsRepository(_fx.Db));

    private CheckInWeekCalculator Calculator(AppDbContext? db = null)
    {
        db ??= _fx.Db;
        return new CheckInWeekCalculator(
            new WeightTrackingService(new WeightTrackingRepository(db), new SyncTombstoneRepository(db)),
            new WorkoutPlanService(new WorkoutPlanRepository(db), new SyncTombstoneRepository(db)),
            new ScheduledWorkoutService(new ScheduledWorkoutRepository(db), new SyncTombstoneRepository(db)),
            new MealService(new MealRepository(db), new SyncTombstoneRepository(db)),
            new FoodItemService(new FoodItemRepository(db), new SyncTombstoneRepository(db)),
            new UserSettingsService(new UserSettingsRepository(db)));
    }

    private CheckInService Service(AppDbContext? db = null)
    {
        db ??= _fx.Db;
        return new CheckInService(new TrainerClientRepository(db), new WeeklyCheckInRepository(db), Calculator(db), _clock);
    }

    private Task<CheckInWeekStatsDto> WeekAsync(string macro = CheckInMacros.Protein) =>
        Calculator().ComputeAsync(_client.Id, Sunday23, macro);

    private static SubmitCheckInRequestDto Answers(DateOnly week) =>
        new() { WeekEnding = week, Energy = 4, Sleep = 3, Note = "  Knee felt better on Thursday.  " };

    private void SetCheckIn(int? day, string macro = CheckInMacros.Protein)
    {
        _fx.Db.TrainerClients.Where(r => r.Id == _relationship.Id)
            .ExecuteUpdate(s => s.SetProperty(r => r.CheckInDay, day).SetProperty(r => r.CheckInMacro, macro));
        _fx.Db.ChangeTracker.Clear();
    }

    private void LogDay(int day, int calories, int protein, int carbs = 0, int fat = 0, string category = "lunch")
    {
        var food = _fx.AddFoodItem(_client.Id, $"Food {day} {category}", calories, protein, carbs, fat);
        var meal = _fx.AddMeal(_client.Id, Stored(day), category);
        _fx.AddFoodToMeal(meal.Id, food.Id);
    }

    private void Weigh(DateTime wallClock, double kg)
    {
        _fx.Db.WeightTrackings.Add(new WeightTracking { Id = Guid.NewGuid(), UserId = _client.Id, Date = wallClock, Weight = kg });
        _fx.Db.SaveChanges();
    }

    // ── The week rules ───────────────────────────────────────────────────────

    [Fact]
    public void SundayIsIsoSevenNotDayOfWeekZero()
    {
        Assert.Equal(7, CheckInWeeks.IsoWeekday(Sunday23));
        Assert.Equal(1, CheckInWeeks.IsoWeekday(new DateOnly(2026, 8, 17)));
        // On the check-in day itself, that day's week is the open one.
        Assert.Equal(Sunday23, CheckInWeeks.WeekEndingOnOrBefore(Sunday23, 7));
        // The day after, it still is: a week stays open until the next check-in day.
        Assert.Equal(Sunday23, CheckInWeeks.WeekEndingOnOrBefore(new DateOnly(2026, 8, 24), 7));
        Assert.Equal(Sunday16, CheckInWeeks.WeekEndingOnOrBefore(new DateOnly(2026, 8, 22), 7));
    }

    [Theory]
    [InlineData(CheckInMacros.Protein, 160, 150, true)]
    [InlineData(CheckInMacros.Protein, 220, 150, true)]   // over a protein floor is not a miss
    [InlineData(CheckInMacros.Protein, 149, 150, false)]
    [InlineData(CheckInMacros.Carbs, 280, 300, true)]
    [InlineData(CheckInMacros.Carbs, 330, 300, true)]
    [InlineData(CheckInMacros.Carbs, 340, 300, false)]    // overshooting carbs is a miss
    [InlineData(CheckInMacros.Fat, 60, 75, false)]
    public void ADayIsOnTargetByTheMacrosOwnRule(string macro, double actual, int target, bool hits) =>
        Assert.Equal(hits, CheckInWeeks.Hits(macro, actual, target));

    // ── The week's figures ───────────────────────────────────────────────────

    [Fact]
    public async Task SessionsAreCountedOnTheClientsDaysInTheCurrentProgramme()
    {
        var workout = _fx.AddWorkout(_client.Id);
        _fx.AddSession(workout.Id, Stored(17), completed: true);
        _fx.AddSession(workout.Id, Stored(19));
        _fx.AddSession(workout.Id, Stored(23), completed: true);
        // Monday the 24th, stored on the evening of the 23rd UTC: next week, not this one.
        _fx.AddSession(workout.Id, Stored(24));
        // A plan the client has moved off: its untouched dates are nobody's business now.
        var oldPlan = _fx.AddPlan(_client.Id, "Old block", isActive: false);
        _fx.AddSession(workout.Id, Stored(21), planId: oldPlan.Id);

        var week = await WeekAsync();

        Assert.Equal(3, week.SessionsPlanned);
        Assert.Equal(2, week.SessionsCompleted);
        Assert.Equal(new DateOnly(2026, 8, 17), week.FirstDay);
    }

    [Fact]
    public async Task CaloriesAverageTheLoggedDaysAndCountARepushedMealOnce()
    {
        var oats = _fx.AddFoodItem(_client.Id, "Oats", calories: 500, protein: 20);
        var first = _fx.AddMeal(_client.Id, Stored(18), "breakfast");
        var repushed = _fx.AddMeal(_client.Id, Stored(18), "breakfast");
        _fx.AddFoodToMeal(first.Id, oats.Id);
        _fx.AddFoodToMeal(repushed.Id, oats.Id);
        LogDay(20, calories: 1500, protein: 90);

        var week = await WeekAsync();

        Assert.Equal(2, week.DaysLogged);
        // (500 + 1500) / 2 — not (1000 + 1500) / 2, and not divided by seven.
        Assert.Equal(1000, week.AverageCalories);
        Assert.Equal(UserSettings.DefaultDailyCalorieGoal, week.AverageCalorieTarget);
    }

    [Fact]
    public async Task WithoutAMacroTargetThereIsNothingToCountRatherThanZeroDays()
    {
        LogDay(18, calories: 2000, protein: 160);

        var week = await WeekAsync();

        Assert.Null(week.MacroDaysHit);
        Assert.Null(week.AverageMacroTarget);
        Assert.Equal(2000, week.AverageCalories);
    }

    [Fact]
    public async Task MacroDaysAreCountedAgainstTheTrainersTarget()
    {
        await Settings.SetTrainerTargetsAsync(_client.Id, _trainer.Id, new NutritionTargetsDto
        {
            TrainingDay = new DayTargetsDto { Calories = 2500, ProteinG = 150, CarbsG = 300, FatG = 70 },
        });
        LogDay(17, calories: 2400, protein: 160, carbs: 280);
        LogDay(18, calories: 2600, protein: 100, carbs: 340);
        LogDay(19, calories: 2500, protein: 150, carbs: 300);

        var protein = await WeekAsync(CheckInMacros.Protein);
        var carbs = await WeekAsync(CheckInMacros.Carbs);

        Assert.Equal(2, protein.MacroDaysHit);
        Assert.Equal(150, protein.AverageMacroTarget);
        Assert.Equal(2, carbs.MacroDaysHit);
        Assert.Equal(CheckInMacros.Carbs, carbs.Macro);
        Assert.Equal(2500, protein.AverageCalorieTarget);
    }

    [Fact]
    public async Task ARestDayIsMeasuredAgainstTheRestDayTarget()
    {
        await Settings.SetTrainerTargetsAsync(_client.Id, _trainer.Id, new NutritionTargetsDto
        {
            TrainingDay = new DayTargetsDto { Calories = 2800, ProteinG = 180 },
            RestDay = new DayTargetsDto { Calories = 2200, ProteinG = 120 },
        });
        var push = _fx.AddWorkout(_client.Id);
        _fx.AddWorkoutExercise(push.Id, Guid.NewGuid());
        _fx.AddSession(push.Id, Stored(17));
        LogDay(17, calories: 2800, protein: 130); // training day: short of 180
        LogDay(18, calories: 2200, protein: 130); // rest day: over 120

        var week = await WeekAsync();

        Assert.Equal(1, week.MacroDaysHit);
        // One training day and six rest days.
        Assert.Equal((int)Math.Round((2800 + 6 * 2200) / 7.0), week.AverageCalorieTarget);
    }

    [Fact]
    public async Task WeightIsTheWeeksAverageAgainstLastWeeksOnTheClientsOwnDays()
    {
        Weigh(new DateTime(2026, 8, 11, 7, 0, 0, DateTimeKind.Utc), 82.0);
        Weigh(new DateTime(2026, 8, 14, 7, 0, 0, DateTimeKind.Utc), 81.6);
        Weigh(new DateTime(2026, 8, 18, 7, 0, 0, DateTimeKind.Utc), 81.4);
        // An evening weigh-in on Sunday: the wall-clock time stored as it stands. Read through
        // ClientDayWindow it would round to Monday and drop out of this week.
        Weigh(new DateTime(2026, 8, 23, 21, 30, 0, DateTimeKind.Utc), 81.0);
        Weigh(new DateTime(2026, 8, 24, 7, 0, 0, DateTimeKind.Utc), 79.0);

        var week = await WeekAsync();

        Assert.Equal(2, week.WeighIns);
        Assert.Equal(81.0, week.LatestWeightKg);
        Assert.Equal(81.2, week.WeekAverageWeightKg);
        Assert.Equal(81.8, week.PreviousWeekAverageWeightKg);
        Assert.Equal(-0.6, week.WeightChangeKg);
    }

    // ── The client's half ────────────────────────────────────────────────────

    [Fact]
    public async Task TheOpenWeekShowsLiveFiguresUntilItIsAnswered()
    {
        LogDay(18, calories: 1800, protein: 120);

        var (outcome, mine) = await Service().GetMyCurrentAsync(_client.Id, Sunday23);

        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Due, mine!.Status);
        Assert.Equal(Sunday23, mine.WeekEnding);
        Assert.Equal(new DateOnly(2026, 8, 30), mine.NextCheckIn);
        Assert.Equal(1800, mine.Stats!.AverageCalories);
        Assert.Equal("Dana Whitfield", mine.TrainerName);
        Assert.Null(mine.Submission);
    }

    [Fact]
    public async Task ADateNoClientCouldBeOnIsRefused()
    {
        var (outcome, _) = await Service().GetMyCurrentAsync(_client.Id, Sunday23.AddDays(3));

        Assert.Equal(CheckInOutcome.ImplausibleToday, outcome);
    }

    [Fact]
    public async Task WithNoCheckInDayTheClientSeesCheckInsOff()
    {
        SetCheckIn(null);

        var (_, mine) = await Service().GetMyCurrentAsync(_client.Id, Sunday23);

        Assert.Equal(CheckInStatuses.NotScheduled, mine!.Status);
        Assert.Null(mine.WeekEnding);
        Assert.Null(mine.Stats);
    }

    [Fact]
    public async Task AWeekThatEndedBeforeTheClientJoinedIsNeverOffered()
    {
        _fx.Db.TrainerClients.Where(r => r.Id == _relationship.Id)
            .ExecuteUpdate(s => s.SetProperty(r => r.AcceptedAt, new DateTime(2026, 8, 24, 9, 0, 0, DateTimeKind.Utc)));
        _clock.Now = new DateTime(2026, 8, 25, 12, 0, 0, DateTimeKind.Utc);

        var (_, mine) = await Service().GetMyCurrentAsync(_client.Id, new DateOnly(2026, 8, 25));

        Assert.Equal(CheckInStatuses.Upcoming, mine!.Status);
        Assert.Equal(new DateOnly(2026, 8, 30), mine.NextCheckIn);
        var (submitted, _) = await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        Assert.Equal(CheckInOutcome.WeekNotOpen, submitted);
    }

    [Fact]
    public async Task SubmittingStoresTheAnswersWithTheWeekFrozenBesideThem()
    {
        LogDay(18, calories: 1800, protein: 120);

        var (outcome, mine) = await Service().SubmitAsync(_client.Id, Answers(Sunday23));

        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Submitted, mine!.Status);
        Assert.Equal(4, mine.Submission!.Energy);
        Assert.Equal("Knee felt better on Thursday.", mine.Submission.Note);

        // A meal logged afterwards, and a different macro chosen afterwards, change the live
        // week but not the one the client answered against.
        LogDay(20, calories: 3000, protein: 200);
        SetCheckIn(7, CheckInMacros.Carbs);
        var (_, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, Sunday23);
        Assert.Equal(1800, detail!.Stats!.AverageCalories);
        Assert.Equal(CheckInMacros.Protein, detail.Stats.Macro);
        Assert.Equal(2400, (await WeekAsync()).AverageCalories);
    }

    [Fact]
    public async Task AWeekIsAnsweredOnce()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));

        var (outcome, _) = await Service().SubmitAsync(_client.Id, Answers(Sunday23));

        Assert.Equal(CheckInOutcome.AlreadySubmitted, outcome);
        Assert.Single(_fx.Db.WeeklyCheckIns.AsNoTracking());
    }

    [Fact]
    public async Task OnlyTheOpenWeekOnTheCheckInDayCanBeAnswered()
    {
        // Not a Sunday.
        Assert.Equal(CheckInOutcome.WeekNotOpen, (await Service().SubmitAsync(_client.Id, Answers(new DateOnly(2026, 8, 22)))).Outcome);
        // Last week, now that this week's check-in day has come everywhere.
        _clock.Now = new DateTime(2026, 8, 25, 12, 0, 0, DateTimeKind.Utc);
        Assert.Equal(CheckInOutcome.WeekNotOpen, (await Service().SubmitAsync(_client.Id, Answers(Sunday16))).Outcome);
        // Next week.
        Assert.Equal(CheckInOutcome.WeekNotOpen, (await Service().SubmitAsync(_client.Id, Answers(new DateOnly(2026, 8, 30)))).Outcome);
        // A client a day ahead of UTC may already be on Sunday while the server is on Saturday.
        _clock.Now = new DateTime(2026, 8, 22, 23, 0, 0, DateTimeKind.Utc);
        Assert.Equal(CheckInOutcome.Ok, (await Service().SubmitAsync(_client.Id, Answers(Sunday23))).Outcome);
    }

    [Fact]
    public async Task WithCheckInsOffOrNoTrainerNothingCanBeSubmitted()
    {
        var stranger = _fx.AddUser("Noor", "Haddad");
        Assert.Equal(CheckInOutcome.NotFound, (await Service().SubmitAsync(stranger.Id, Answers(Sunday23))).Outcome);
        Assert.Equal(CheckInOutcome.NotFound, (await Service().GetMyCurrentAsync(stranger.Id, Sunday23)).Outcome);

        SetCheckIn(null);
        Assert.Equal(CheckInOutcome.NotScheduled, (await Service().SubmitAsync(_client.Id, Answers(Sunday23))).Outcome);
    }

    [Theory]
    [InlineData(0, 3, null, false)]
    [InlineData(6, 3, null, false)]
    [InlineData(5, 1, null, true)]
    [InlineData(3, 3, 1001, false)]
    public void AnswersAreValidatedBeforeTheyReachTheService(int energy, int sleep, int? noteLength, bool valid)
    {
        var request = new SubmitCheckInRequestDto
        {
            WeekEnding = Sunday23,
            Energy = energy,
            Sleep = sleep,
            Note = noteLength is int n ? new string('x', n) : null,
        };

        var ok = Validator.TryValidateObject(request, new ValidationContext(request), [], validateAllProperties: true);

        Assert.Equal(valid, ok);
    }

    // ── The trainer's half ───────────────────────────────────────────────────

    [Fact]
    public async Task TheInboxHasOneRowPerClientInAFixedNumberOfQueries()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        var unscheduled = _fx.AddUser("Priya", "Nair");
        _fx.AddRelationship(_trainer.Id, unscheduled.Id, TrainerClientStatus.Active);
        _fx.Db.ChangeTracker.Clear();

        _fx.Queries.Reset();
        var rows = await Service().GetInboxAsync(_trainer.Id);
        var queriesForTwo = _fx.Queries.Count;

        Assert.Equal(2, rows.Count);
        var marco = rows.Single(r => r.ClientId == _client.Id);
        Assert.Equal(CheckInStatuses.Submitted, marco.Status);
        Assert.Equal(Sunday23, marco.WeekEnding);
        Assert.Equal("Marco Fenn", marco.ClientName);
        Assert.Equal(CheckInStatuses.NotScheduled, rows.Single(r => r.ClientId == unscheduled.Id).Status);

        for (var i = 0; i < 5; i++)
        {
            var more = _fx.AddUser($"Client{i}");
            var rel = _fx.AddRelationship(_trainer.Id, more.Id, TrainerClientStatus.Active);
            rel.CheckInDay = 3;
        }
        _fx.Db.SaveChanges();
        _fx.Db.ChangeTracker.Clear();
        _fx.Queries.Reset();
        Assert.Equal(7, (await Service().GetInboxAsync(_trainer.Id)).Count);
        Assert.Equal(queriesForTwo, _fx.Queries.Count);
    }

    [Fact]
    public async Task APastWeekNobodyAnsweredIsMissedWithItsFiguresStillShown()
    {
        LogDay(12, calories: 2100, protein: 100);

        var (outcome, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, Sunday16);

        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Missed, detail!.Status);
        Assert.Equal(2100, detail.Stats!.AverageCalories);
        Assert.Equal(Sunday23, detail.NextWeekEnding);
        Assert.Equal(new DateOnly(2026, 8, 9), detail.PreviousWeekEnding);
        // The client joined on Saturday the 1st, so Sunday the 2nd was their first check-in
        // day and there is nothing before it to step back to.
        var (_, second) = await Service().GetDetailAsync(_trainer.Id, _client.Id, new DateOnly(2026, 8, 2));
        Assert.Equal(CheckInStatuses.Missed, second!.Status);
        Assert.Null(second.PreviousWeekEnding);
    }

    [Fact]
    public async Task TheCurrentWeekIsTheDefaultAndAFutureWeekIsRefused()
    {
        var (_, current) = await Service().GetDetailAsync(_trainer.Id, _client.Id, null);
        Assert.Equal(CheckInStatuses.Due, current!.Status);
        Assert.Equal(Sunday23, current.WeekEnding);
        Assert.Null(current.NextWeekEnding);

        var (outcome, _) = await Service().GetDetailAsync(_trainer.Id, _client.Id, new DateOnly(2026, 8, 30));
        Assert.Equal(CheckInOutcome.WeekNotOpen, outcome);
    }

    [Fact]
    public async Task AnotherTrainersClientIsNotFound()
    {
        var other = _fx.AddUser("Rival", "Coach");

        Assert.Equal(CheckInOutcome.NotFound, (await Service().GetDetailAsync(other.Id, _client.Id, null)).Outcome);
        Assert.Equal(CheckInOutcome.NotFound, (await Service().MarkReviewedAsync(other.Id, _client.Id, Sunday23)).Outcome);
        Assert.Equal(CheckInOutcome.NotFound, (await Service().SetSettingsAsync(other.Id, _client.Id, new CheckInSettingsDto { Day = 1 })).Outcome);
        Assert.Empty(await Service().GetInboxAsync(other.Id));
    }

    [Fact]
    public async Task ReviewingKeepsTheFirstTimeAndEmptiesTheCount()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        var checkIns = new WeeklyCheckInRepository(_fx.Db);
        Assert.Single(await checkIns.GetAwaitingReviewAsync(_trainer.Id));

        var (outcome, first) = await Service().MarkReviewedAsync(_trainer.Id, _client.Id, Sunday23);
        _fx.Db.ChangeTracker.Clear();
        var (_, again) = await Service().MarkReviewedAsync(_trainer.Id, _client.Id, Sunday23);

        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Reviewed, first!.Status);
        Assert.Equal(first.Submission!.ReviewedAt, again!.Submission!.ReviewedAt);
        Assert.Empty(await checkIns.GetAwaitingReviewAsync(_trainer.Id));
        Assert.Equal(CheckInOutcome.NoCheckIn, (await Service().MarkReviewedAsync(_trainer.Id, _client.Id, Sunday16)).Outcome);
    }

    [Fact]
    public async Task AnAnswerNobodyReviewedStaysInTheInboxAfterTheNextCheckInDayComesRound()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        // The next Sunday: the current week is now the 30th, and nobody has answered it.
        _clock.Now = new DateTime(2026, 8, 31, 12, 0, 0, DateTimeKind.Utc);

        var row = Assert.Single(await Service().GetInboxAsync(_trainer.Id));

        Assert.Equal(CheckInStatuses.Submitted, row.Status);
        Assert.Equal(Sunday23, row.WeekEnding);

        await Service().MarkReviewedAsync(_trainer.Id, _client.Id, Sunday23);
        _fx.Db.ChangeTracker.Clear();
        var after = Assert.Single(await Service().GetInboxAsync(_trainer.Id));
        Assert.Equal(CheckInStatuses.Due, after.Status);
        Assert.Equal(new DateOnly(2026, 8, 30), after.WeekEnding);
    }

    [Fact]
    public async Task ACheckInFromAClientWhoHasLeftIsNotWaitingForReview()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        Assert.Single(await new WeeklyCheckInRepository(_fx.Db).GetAwaitingReviewAsync(_trainer.Id));

        _fx.Db.TrainerClients.Where(r => r.Id == _relationship.Id)
            .ExecuteUpdate(s => s.SetProperty(r => r.Status, TrainerClientStatus.Revoked));

        Assert.Empty(await new WeeklyCheckInRepository(_fx.Db).GetAwaitingReviewAsync(_trainer.Id));
    }

    [Fact]
    public async Task SettingsReplaceTheDayAndMacroAndRefuseNonsense()
    {
        var (outcome, saved) = await Service().SetSettingsAsync(_trainer.Id, _client.Id,
            new CheckInSettingsDto { Day = 3, Macro = CheckInMacros.Fat });
        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(3, saved!.Day);
        var stored = _fx.Db.TrainerClients.AsNoTracking().Single(r => r.Id == _relationship.Id);
        Assert.Equal((3, CheckInMacros.Fat), (stored.CheckInDay, stored.CheckInMacro));

        Assert.Equal(CheckInOutcome.InvalidSettings,
            (await Service().SetSettingsAsync(_trainer.Id, _client.Id, new CheckInSettingsDto { Day = 1, Macro = "fibre" })).Outcome);
        Assert.Equal(CheckInOutcome.InvalidSettings,
            (await Service().SetSettingsAsync(_trainer.Id, _client.Id, new CheckInSettingsDto { Day = 0 })).Outcome);
        Assert.Equal(CheckInOutcome.Ok,
            (await Service().SetSettingsAsync(_trainer.Id, _client.Id, new CheckInSettingsDto { Day = null })).Outcome);
    }

    [Theory]
    [InlineData(nameof(TrainerConsoleController.SetClientCheckInSettings), true)]
    [InlineData(nameof(TrainerConsoleController.MarkCheckInReviewed), true)]
    [InlineData(nameof(TrainerConsoleController.SetCheckInQuestions), true)]
    [InlineData(nameof(TrainerConsoleController.SetClientCheckInQuestions), true)]
    [InlineData(nameof(TrainerConsoleController.GetCheckInQuestions), false)]
    [InlineData(nameof(TrainerConsoleController.GetCheckInInbox), false)]
    [InlineData(nameof(TrainerConsoleController.GetClientCheckIn), false)]
    public void ATrainersCheckInWritesNeedAnEntitledLicence(string action, bool filtered)
    {
        var method = typeof(TrainerConsoleController).GetMethod(action)!;
        var hasFilter = method.GetCustomAttributes<ServiceFilterAttribute>()
            .Any(f => f.ServiceType == typeof(RequireEntitledLicenceFilter));

        Assert.Equal(filtered, hasFilter);
    }

    [Fact]
    public async Task AWeekAClientAheadOfUtcAnsweredCanBeOpenedAndReviewed()
    {
        // Sunday 22:00 UTC is Monday morning in Sydney, so a Monday client there is already in
        // the week ending Monday the 24th, a day before the server's date reaches it.
        SetCheckIn(1);
        _clock.Now = new DateTime(2026, 8, 23, 22, 0, 0, DateTimeKind.Utc);
        var monday24 = new DateOnly(2026, 8, 24);
        Assert.Equal(CheckInOutcome.Ok, (await Service().SubmitAsync(_client.Id, Answers(monday24))).Outcome);

        var row = Assert.Single(await Service().GetInboxAsync(_trainer.Id));
        Assert.Equal((monday24, CheckInStatuses.Submitted), (row.WeekEnding, row.Status));
        var (_, previous) = await Service().GetDetailAsync(_trainer.Id, _client.Id, new DateOnly(2026, 8, 17));
        Assert.Equal(monday24, previous!.NextWeekEnding);

        var (outcome, reviewed) = await Service().MarkReviewedAsync(_trainer.Id, _client.Id, monday24);
        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Reviewed, reviewed!.Status);
        // The review takes the service's clock, as the submission did.
        Assert.Equal(_clock.Now, reviewed.Submission!.ReviewedAt);
        // Reviewed, it is still the client's week in the inbox, not the server's Monday before.
        _fx.Db.ChangeTracker.Clear();
        var after = Assert.Single(await Service().GetInboxAsync(_trainer.Id));
        Assert.Equal((monday24, CheckInStatuses.Reviewed), (after.WeekEnding, after.Status));
    }

    [Fact]
    public async Task ADayThatIsNotTheCheckInDayIsNoWeekAtAll()
    {
        var thursday = new DateOnly(2026, 8, 20);

        Assert.Equal(CheckInOutcome.NoCheckIn, (await Service().GetDetailAsync(_trainer.Id, _client.Id, thursday)).Outcome);
    }

    [Fact]
    public async Task ACheckInLeftOnAnOldCheckInDayCanStillBeOpenedAndCleared()
    {
        await Service().SubmitAsync(_client.Id, Answers(Sunday23));
        SetCheckIn(1);

        // The inbox lists it at its own Sunday, and that Sunday opens although the client's
        // weeks end on Mondays now; it steps back onto a Monday.
        var row = Assert.Single(await Service().GetInboxAsync(_trainer.Id));
        Assert.Equal((Sunday23, CheckInStatuses.Submitted), (row.WeekEnding, row.Status));
        var (outcome, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, Sunday23);
        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal(CheckInStatuses.Submitted, detail!.Status);
        Assert.Equal(new DateOnly(2026, 8, 17), detail.PreviousWeekEnding);

        Assert.Equal(CheckInOutcome.Ok, (await Service().MarkReviewedAsync(_trainer.Id, _client.Id, Sunday23)).Outcome);
        _fx.Db.ChangeTracker.Clear();
        Assert.Empty(await new WeeklyCheckInRepository(_fx.Db).GetAwaitingReviewAsync(_trainer.Id));
    }

    [Fact]
    public async Task AMealWhoseFoodsWereAllRemovedIsNotALoggedDay()
    {
        LogDay(18, calories: 2000, protein: 150);
        // A snack logged and deleted again: the app keeps the meal row.
        _fx.AddMeal(_client.Id, Stored(19), "snack");

        var week = await WeekAsync();

        Assert.Equal(1, week.DaysLogged);
        Assert.Equal(2000, week.AverageCalories);
    }

    // ── The trainer's own questions ──────────────────────────────────────────

    private static CheckInQuestionDto Ask(string kind, string text, string? id = null) =>
        new() { Id = id, Kind = kind, Text = text };

    private static CheckInQuestionDto BuiltIn(string key) =>
        CheckInQuestions.BuiltIns().Single(q => q.BuiltIn == key);

    private static SubmitCheckInRequestDto Answering(DateOnly week, params CheckInAnswerInputDto[] answers) =>
        new() { WeekEnding = week, Answers = [.. answers] };

    [Fact]
    public async Task ATrainerWhoNeverEditedAsksTheBuiltInThree()
    {
        var (_, mine) = await Service().GetMyCurrentAsync(_client.Id, Sunday23);

        Assert.Equal([CheckInQuestions.Energy, CheckInQuestions.Sleep, CheckInQuestions.Note], mine!.Questions!.Select(q => q.Id));
        Assert.All(mine.Questions!, q => Assert.Null(q.Text));
        var (_, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, null);
        Assert.False(detail!.HasCustomQuestions);
    }

    [Fact]
    public async Task TheStandardSetReachesEveryClientAndAClientsOwnSetWins()
    {
        var (_, standard) = await Service().SetStandardQuestionsAsync(_trainer.Id,
            [Ask(CheckInQuestions.YesNo, "Did you hit 8k steps every day?"), BuiltIn(CheckInQuestions.Note)]);
        var (_, mine) = await Service().GetMyCurrentAsync(_client.Id, Sunday23);
        Assert.Equal(standard!.Questions!.Select(q => q.Id), mine!.Questions!.Select(q => q.Id));
        Assert.Equal("Did you hit 8k steps every day?", mine.Questions![0].Text);

        var (outcome, detail) = await Service().SetClientQuestionsAsync(_trainer.Id, _client.Id,
            [Ask(CheckInQuestions.Rating, "How did your knee feel?")]);
        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.True(detail!.HasCustomQuestions);
        (_, mine) = await Service().GetMyCurrentAsync(_client.Id, Sunday23);
        Assert.Equal("How did your knee feel?", Assert.Single(mine!.Questions!).Text);

        // Null puts the client back on the standard set.
        (_, detail) = await Service().SetClientQuestionsAsync(_trainer.Id, _client.Id, null);
        Assert.False(detail!.HasCustomQuestions);
        Assert.Equal(standard.Questions!.Select(q => q.Id), detail.Questions.Select(q => q.Id));
    }

    [Fact]
    public async Task AQuestionKeepsItsIdOnlyWhileItsWordingStaysTheSame()
    {
        var (_, first) = await Service().SetStandardQuestionsAsync(_trainer.Id,
            [Ask(CheckInQuestions.Rating, "Stress this week?"), Ask(CheckInQuestions.Text, "Wins?")]);
        var stress = first!.Questions![0].Id!;
        var wins = first.Questions[1].Id!;

        var (_, second) = await Service().SetStandardQuestionsAsync(_trainer.Id,
            [Ask(CheckInQuestions.Rating, "Stress this week?", stress), Ask(CheckInQuestions.Text, "Biggest win?", wins)]);

        Assert.Equal(stress, second!.Questions![0].Id);
        Assert.NotEqual(wins, second.Questions[1].Id);

        // Copied unchanged into a client's own set, a standard question keeps its id there too;
        // an id the server never minted is replaced, and so is a reworded built-in.
        var (_, detail) = await Service().SetClientQuestionsAsync(_trainer.Id, _client.Id,
            [Ask(CheckInQuestions.Rating, "Stress this week?", stress),
             Ask(CheckInQuestions.Rating, "Sleep quality?", "made-up"),
             Ask(CheckInQuestions.Rating, "How rested were you?", CheckInQuestions.Sleep)]);
        Assert.Equal(stress, detail!.Questions[0].Id);
        Assert.NotEqual("made-up", detail.Questions[1].Id);
        Assert.NotEqual(CheckInQuestions.Sleep, detail.Questions[2].Id);
        Assert.Null(detail.Questions[2].BuiltIn);
    }

    [Theory]
    [InlineData(0, "rating", "ok", null)]           // no questions
    [InlineData(11, "rating", "ok", null)]          // too many
    [InlineData(1, "scale", "ok", null)]            // unknown kind
    [InlineData(1, "text", "   ", null)]            // blank
    [InlineData(1, "rating", null, "mood")]         // unknown built-in
    [InlineData(1, "text", null, "energy")]         // a built-in of the wrong kind
    public async Task AQuestionSetThatCantBeAskedIsRefused(int count, string kind, string? text, string? builtIn)
    {
        var questions = Enumerable.Range(0, count)
            .Select(_ => new CheckInQuestionDto { Kind = kind, Text = text, BuiltIn = builtIn }).ToList();

        Assert.Equal(CheckInOutcome.InvalidQuestions, (await Service().SetStandardQuestionsAsync(_trainer.Id, questions)).Outcome);
        Assert.Equal(CheckInOutcome.InvalidQuestions, (await Service().SetClientQuestionsAsync(_trainer.Id, _client.Id, questions)).Outcome);
        Assert.Equal(CheckInOutcome.InvalidQuestions, (await Service().SetStandardQuestionsAsync(_trainer.Id,
            [BuiltIn(CheckInQuestions.Energy), BuiltIn(CheckInQuestions.Energy)])).Outcome);
    }

    [Fact]
    public async Task AnswersAreFrozenWithTheQuestionAsItWasAsked()
    {
        var (_, set) = await Service().SetStandardQuestionsAsync(_trainer.Id,
            [Ask(CheckInQuestions.YesNo, "Hit your steps?"), BuiltIn(CheckInQuestions.Energy), Ask(CheckInQuestions.Text, "Anything else?")]);
        var ids = set!.Questions!.Select(q => q.Id!).ToList();

        var (outcome, _) = await Service().SubmitAsync(_client.Id, Answering(Sunday23,
            new() { QuestionId = ids[0], Yes = false },
            new() { QuestionId = ids[1], Rating = 2 },
            new() { QuestionId = ids[2], Text = "   " }));
        Assert.Equal(CheckInOutcome.Ok, outcome);

        // Reworded afterwards: the answered week still says what the client was asked.
        await Service().SetStandardQuestionsAsync(_trainer.Id, [Ask(CheckInQuestions.YesNo, "Hit 10k steps?")]);
        var (_, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, Sunday23);
        var answers = detail!.Submission!.Answers;
        Assert.Equal(("Hit your steps?", (bool?)false), (answers[0].Question.Text, answers[0].Yes));
        Assert.Equal((CheckInQuestions.Energy, (int?)2), (answers[1].Question.BuiltIn, answers[1].Rating));
        Assert.Null(answers[2].Text);
        // A build from before custom questions still finds the built-ins it knows.
        Assert.Equal(2, detail.Submission.Energy);
        Assert.Null(detail.Submission.Sleep);
    }

    [Fact]
    public async Task AnswersToQuestionsTheTrainerHasSinceChangedAreRefusedAsChanged()
    {
        var (_, set) = await Service().SetStandardQuestionsAsync(_trainer.Id, [Ask(CheckInQuestions.Rating, "Stress?")]);
        var shown = set!.Questions![0].Id!;
        await Service().SetStandardQuestionsAsync(_trainer.Id, [Ask(CheckInQuestions.Rating, "Stress at work?", shown)]);

        var (outcome, _) = await Service().SubmitAsync(_client.Id, Answering(Sunday23, new CheckInAnswerInputDto { QuestionId = shown, Rating = 3 }));

        Assert.Equal(CheckInOutcome.QuestionsChanged, outcome);
        Assert.Empty(_fx.Db.WeeklyCheckIns.AsNoTracking());
    }

    [Fact]
    public async Task ARatingOrYesNoLeftUnansweredIsRefused()
    {
        var (_, set) = await Service().SetStandardQuestionsAsync(_trainer.Id,
            [Ask(CheckInQuestions.Rating, "Stress?"), Ask(CheckInQuestions.YesNo, "Steps?")]);
        var (stress, steps) = (set!.Questions![0].Id!, set.Questions[1].Id!);

        Assert.Equal(CheckInOutcome.InvalidAnswers, (await Service().SubmitAsync(_client.Id, Answering(Sunday23,
            new() { QuestionId = stress, Rating = 3 }, new() { QuestionId = steps }))).Outcome);
        Assert.Equal(CheckInOutcome.InvalidAnswers, (await Service().SubmitAsync(_client.Id, Answering(Sunday23,
            new() { QuestionId = stress, Yes = true }, new() { QuestionId = steps, Yes = true }))).Outcome);
        Assert.Equal(CheckInOutcome.InvalidAnswers, (await Service().SubmitAsync(_client.Id, Answering(Sunday23,
            new() { QuestionId = stress, Rating = 3 }, new() { QuestionId = stress, Rating = 3 }, new() { QuestionId = steps, Yes = true }))).Outcome);
        Assert.Equal(CheckInOutcome.InvalidAnswers, (await Service().SubmitAsync(_client.Id, new SubmitCheckInRequestDto { WeekEnding = Sunday23 })).Outcome);
        Assert.Empty(_fx.Db.WeeklyCheckIns.AsNoTracking());
    }

    [Fact]
    public async Task AnAppFromBeforeCustomQuestionsIsStoredAgainstWhatItAsked()
    {
        await Service().SetClientQuestionsAsync(_trainer.Id, _client.Id, [Ask(CheckInQuestions.YesNo, "Steps?")]);

        // A shipped app shows the built-in three whatever the trainer set, and sends those.
        var (outcome, mine) = await Service().SubmitAsync(_client.Id, Answers(Sunday23));

        Assert.Equal(CheckInOutcome.Ok, outcome);
        Assert.Equal([CheckInQuestions.Energy, CheckInQuestions.Sleep, CheckInQuestions.Note],
            mine!.Submission!.Answers.Select(a => a.Question.BuiltIn));
        Assert.Equal("Knee felt better on Thursday.", mine.Submission.Answers[2].Text);
    }

    [Fact]
    public async Task ACheckInStoredBeforeCustomQuestionsReadsBackAsTheBuiltInThree()
    {
        _fx.Db.WeeklyCheckIns.Add(new WeeklyCheckIn
        {
            TrainerId = _trainer.Id, ClientId = _client.Id, WeekEnding = Sunday23,
            Energy = 5, Sleep = 2, Note = "Travelled.", SubmittedAt = _clock.Now,
        });
        _fx.Db.SaveChanges();

        var (_, detail) = await Service().GetDetailAsync(_trainer.Id, _client.Id, Sunday23);

        var answers = detail!.Submission!.Answers;
        Assert.Equal([(int?)5, 2, null], answers.Select(a => a.Rating));
        Assert.Equal("Travelled.", answers[2].Text);
    }

    [Fact]
    public async Task AnotherTrainersClientsQuestionsCantBeSet()
    {
        var other = _fx.AddUser("Lena", "Brandt");

        Assert.Equal(CheckInOutcome.NotFound, (await Service().SetClientQuestionsAsync(other.Id, _client.Id,
            [Ask(CheckInQuestions.Text, "Hi?")])).Outcome);
        Assert.Null(_fx.Db.TrainerClients.AsNoTracking().Single(r => r.Id == _relationship.Id).CheckInQuestionsJson);
    }

    // ── Live updates ─────────────────────────────────────────────────────────

    [Fact]
    public async Task ASubmissionTellsTheTrainerAndAReviewTellsNobody()
    {
        var log = new ChangedDataLog();
        using var db = _fx.NewContext(log);

        await Service(db).SubmitAsync(_client.Id, Answers(Sunday23));
        Assert.Contains(new ChangedData(_client.Id, DataAreas.CheckIns), log.TakeCommitted());

        await Service(db).MarkReviewedAsync(_trainer.Id, _client.Id, Sunday23);
        Assert.DoesNotContain(log.TakeCommitted(), c => c.Area == DataAreas.CheckIns);
    }

    private sealed class FakeClock(DateTime now) : TimeProvider
    {
        public DateTime Now { get; set; } = now;
        public override DateTimeOffset GetUtcNow() => new(Now, TimeSpan.Zero);
    }
}
