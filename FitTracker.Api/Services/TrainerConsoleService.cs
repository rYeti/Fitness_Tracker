using FitTracker.Api.CheckIns;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Nutrition;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

public class TrainerConsoleService(
    ITrainerClientService trainerClientService,
    IWeightTrackingService weightTrackingService,
    IWorkoutPlanService workoutPlanService,
    IScheduledWorkoutService scheduledWorkoutService,
    IMealService mealService,
    IUserSettingsService userSettingsService,
    IExerciseService exerciseService,
    IFoodItemService foodItemService,
    IWorkoutService workoutService,
    ITrainerNutrientPinRepository nutrientPins,
    IMealTemplateService mealTemplateService,
    IBodyMeasurementService bodyMeasurementService,
    IRevenueCatService revenueCat) : ITrainerConsoleService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IWeightTrackingService _weightTrackingService = weightTrackingService;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;
    private readonly IMealService _mealService = mealService;
    private readonly IUserSettingsService _userSettingsService = userSettingsService;
    private readonly IFoodItemService _foodItemService = foodItemService;
    private readonly IWorkoutService _workoutService = workoutService;
    private readonly ITrainerNutrientPinRepository _nutrientPins = nutrientPins;
    private readonly IMealTemplateService _mealTemplateService = mealTemplateService;
    private readonly IBodyMeasurementService _bodyMeasurementService = bodyMeasurementService;
    private readonly IRevenueCatService _revenueCat = revenueCat;

    private readonly IExerciseService _exerciseService = exerciseService;

    /// <summary>The Monday of the week containing <paramref name="today"/>.</summary>
    /// <remarks>The obvious spelling, <c>AddDays(-(int)DayOfWeek + 1)</c>, is wrong on Sunday:
    /// <see cref="DayOfWeek.Sunday"/> is 0, so it lands on tomorrow and the whole week reads as
    /// empty. Shifting by 6 first makes Monday the zero point.</remarks>
    private static DateTime WeekStartFor(DateTime today) =>
        today.Date.AddDays(-(((int)today.DayOfWeek + 6) % 7));

    /// <summary>Everything the Dashboard needs about a trainer's roster, gathered once.</summary>
    private sealed record RosterAggregate(
        List<TrainerRosterEntryDto> Roster,
        int CompletedThisWeek,
        double AvgAdherencePercent);

    /// <summary>Builds the roster rows and the KPI totals from one set of queries.</summary>
    /// <remarks>
    /// This used to be two <c>foreach</c> loops over the roster — one per endpoint — each doing
    /// two awaited round trips per client, each of which loaded every session that client had
    /// ever logged with every exercise and every set, so that a 28-day count and one MAX could be
    /// taken in memory. A dashboard paint cost 4N+2 queries and materialised the whole roster's
    /// training history twice. It is now four queries, whatever the roster's size, and the
    /// database does the counting.
    ///
    /// The two endpoints still exist separately (published clients call both, and the Dashboard
    /// wants them to resolve independently), but they are computed from one snapshot here so the
    /// two halves of one screen can never disagree about what "now" is.
    /// </remarks>
    private async Task<RosterAggregate> BuildRosterAggregateAsync(Guid trainerId)
    {
        var clients = await _trainerClientService.GetClientsAsync(trainerId);
        if (clients.Count == 0) return new RosterAggregate([], 0, 0);

        // Read the clock once. Two reads either side of midnight disagree, and the roster and
        // the KPIs beside it would then be measuring different weeks.
        var today = DateTime.UtcNow.Date;
        var weekStart = WeekStartFor(today);
        var weekEnd = weekStart.AddDays(7);
        // Trailing 4 weeks rather than the current week alone: a Monday-morning roster would
        // otherwise show every client at 0%.
        var windowStart = today.AddDays(-28);
        // Exclusive, and a day past today, so a session logged this afternoon still counts.
        var windowEnd = today.AddDays(1);

        var clientIds = clients.Select(c => c.ClientId).ToList();

        // A session's date is the client's local midnight stored as an instant, so each of
        // these calendar days is compared at the first instant that belongs to it. Handing
        // the repository the UTC midnights counted a Monday session in the week before it
        // for anyone east of UTC. See docs/trainer-console-session-dates.md.
        var stats = (await _scheduledWorkoutService.GetClientTrainingStatsAsync(
                clientIds,
                ClientDayWindow.StartOf(windowStart),
                ClientDayWindow.StartOf(windowEnd),
                ClientDayWindow.StartOf(weekStart),
                ClientDayWindow.StartOf(weekEnd)))
            .ToDictionary(s => s.ClientId);
        var lastSessions = await _scheduledWorkoutService.GetLastCompletedSessionDatesAsync(clientIds);
        var activePlans = await _workoutPlanService.GetActivePlansAsync(clientIds);

        var roster = clients.Select(client =>
        {
            // A client with nothing scheduled in the window has no row in `stats` at all.
            // That is the point: no scheduled sessions means "no data", not "0% adherent".
            var hasStats = stats.TryGetValue(client.ClientId, out var s);

            return new TrainerRosterEntryDto
            {
                ClientId = client.ClientId,
                ClientName = client.ClientName,
                ProgramLabel = activePlans.GetValueOrDefault(client.ClientId)?.Name,
                PlanEndsOn = activePlans.GetValueOrDefault(client.ClientId)?.LastSessionDate is { } endsOn
                    ? ClientDayWindow.DayOf(endsOn)
                    : null,
                AdherencePercent = hasStats && s.PlannedInWindow > 0
                    ? (double)s.CompletedInWindow / s.PlannedInWindow * 100
                    : null,
                LastSessionDate = lastSessions.TryGetValue(client.ClientId, out var last)
                    ? ClientDayWindow.DayOf(last)
                    : null,
            };
        }).ToList();

        var completedThisWeek = stats.Values.Sum(s => s.CompletedThisWeek);
        // Averaged over the clients who actually had something scheduled, so a client with an
        // empty week doesn't drag the number down as if they had skipped it.
        var scheduledThisWeek = stats.Values.Where(s => s.PlannedThisWeek > 0).ToList();
        var avgAdherence = scheduledThisWeek.Count > 0
            ? scheduledThisWeek.Average(s => (double)s.CompletedThisWeek / s.PlannedThisWeek) * 100
            : 0;

        return new RosterAggregate(roster, completedThisWeek, avgAdherence);
    }

    /// <inheritdoc/>
    public async Task<TrainerDashboardKpisDto> GetDashboardKpisAsync(Guid trainerId)
    {
        var aggregate = await BuildRosterAggregateAsync(trainerId);

        return new TrainerDashboardKpisDto
        {
            ActiveClientCount = aggregate.Roster.Count,
            SessionsThisWeek = aggregate.CompletedThisWeek,
            AvgAdherencePercent = aggregate.AvgAdherencePercent,
        };
    }

    /// <inheritdoc/>
    public async Task<List<TrainerRosterEntryDto>> GetRosterAsync(Guid trainerId) =>
        (await BuildRosterAggregateAsync(trainerId)).Roster;

    /// <inheritdoc/>
    public async Task<List<WeightTrackingResponseDto>?> GetClientWeightHistoryAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // A year of weigh-ins is more than the trend chart can usefully draw, and far less than
        // "every weigh-in this account has ever recorded", which is what this used to return.
        return await _weightTrackingService.GetWeightLogsSince(
            clientId, DateTime.UtcNow.Date.AddDays(-WeightHistoryDays));
    }

    /// <summary>How far back the Client Detail weight trend reaches.</summary>
    private const int WeightHistoryDays = 365;

    /// <inheritdoc/>
    public async Task<ClientMeasurementsDto?> GetClientMeasurementsAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // The CLIENT's entitlement decides, and it is decided here, not by the console hiding
        // a card (the console is a UX guard, never the boundary). Unlocked when the client
        // derives Pro from a paying trainer's licence or their own, or holds the app-store
        // entitlement themselves; the trainer needs no Pro of their own. The values are left
        // out of the answer when locked, not merely flagged. Reading is gated and writing is
        // not (BodyMeasurementController), for the reason in docs/trainer-body-measurements.md.
        var entitled = await _trainerClientService.DerivesProAsync(clientId)
            || await _revenueCat.IsEntitledAsync(clientId);
        if (!entitled) return new ClientMeasurementsDto { Locked = true };

        return new ClientMeasurementsDto
        {
            Entries = await _bodyMeasurementService.GetSinceAsync(
                clientId, DateTime.UtcNow.Date.AddDays(-WeightHistoryDays)),
        };
    }

    /// <summary>How many weeks of attendance the Client Detail screen shows.</summary>
    private const int AttendanceWeeks = 12;

    /// <inheritdoc/>
    public async Task<ClientWorkoutSummaryDto?> GetClientWorkoutSummaryAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        var today = DateTime.UtcNow.Date;
        var weekStart = WeekStartFor(today);
        // The screen reports 12 weeks, so read 12 weeks. This used to load the client's entire
        // training history — every session, exercise and set they had ever logged — and then
        // slice a quarter of a year out of it in memory.
        var rangeStart = weekStart.AddDays(-7 * (AttendanceWeeks - 1));
        var rangeEnd = weekStart.AddDays(7);

        var currentClientPlan = await _workoutPlanService.GetUserPlansAsync(clientId);
        // Read at the instants those calendar days start at, then bucketed by the day each
        // session is on: the stored value is a local midnight, not a UTC one.
        var scheduled = FilterToCurrentProgramme(
            await _scheduledWorkoutService.GetUserScheduledWorkoutsInRangeAsync(
                clientId, ClientDayWindow.StartOf(rangeStart), ClientDayWindow.StartOf(rangeEnd)),
            currentClientPlan);

        var attendanceWeek = new List<AttendanceWeekDto>();
        for (var i = 0; i < AttendanceWeeks; i++)
        {
            // Each iteration gets its own week window, shifted `i` weeks back from
            // the current week — i=0 is this week, i=1 is last week, etc. — instead
            // of one window that keeps growing (or, as it did briefly, has its end
            // fall before its start, making it always empty).
            var windowStart = weekStart.AddDays(-7 * i);
            var (planned, completed) = SessionsBetween(scheduled, windowStart, windowStart.AddDays(7));

            attendanceWeek.Add(new AttendanceWeekDto
            {
                CompletedSessions = completed,
                PlannedSessions = planned,
                WeekStart = windowStart,
            });
        }

        // Newest first, deterministically: `GetUserPlansAsync` has no ordering of its own, and
        // relying on whatever order the database happened to return picked a different
        // "current" plan on two otherwise-identical requests. `CurrentPlan` is the first plan
        // in that order that `IsActive` — normally just the one, since the server enforces at
        // most one active plan per user, but this reads whichever is newest if a legacy row
        // still holds more than one.
        var orderedPlans = currentClientPlan
            .OrderByDescending(p => p.CreatedAt)
            .ThenBy(p => p.Id)
            .ToList();
        var activePlan = orderedPlans.FirstOrDefault(p => p.IsActive);

        // Not x.Exercise.IsCompleted: that flag is set by exactly one endpoint
        // (PATCH .../exercises/{id}/complete), which no shipped client calls, so it
        // is false on every entry ever created and would empty this card outright.
        // What actually says the client did the work is the same thing Session
        // Review reads — a set's own IsCompleted — with a warm-up excluded because
        // it was never meant as the client's working weight.
        //
        // Two-argument SelectMany overloads carry the outer item along as you
        // flatten, instead of losing it — first flatten carries the session into
        // each exercise, second flatten carries the (exercise, session) pair into
        // each set.
        var exerciseSetPairs = scheduled
            .SelectMany(w => w.Exercises, (w, e) => new { Workout = w, Exercise = e })
            .SelectMany(
                x => x.Exercise.Sets,
                (x, set) => (
                    ExerciseId: x.Exercise.WorkoutExerciseId,
                    SessionId: x.Workout.Id,
                    date: ClientDayWindow.DayOf(x.Workout.ScheduledDate),
                    Set: set))
            .Where(p => p.Set.IsCompleted && p.Set.SetType != WorkoutSet.WarmUpSetType && p.Set.Weight is double)
            .ToList();

        var groupedByExercise = exerciseSetPairs.GroupBy(p => p.ExerciseId).ToList();

        // Keyed by WorkoutExercise id, because that is what a logged set is stamped against.
        // The old lookup was keyed by Exercise id and queried with a WorkoutExercise id, so it
        // never matched and every row on this chart was labelled with an empty string.
        var exerciseNamesById = await _exerciseService.GetNamesByWorkoutExerciseIdsAsync(
            [.. groupedByExercise.Select(g => g.Key)]);

        var strengthProgression = new List<StrengthProgressionDto>();
        foreach (var exercise in groupedByExercise)
        {
            // The heaviest working set of each session the client trained it, most
            // recent first. Comparing across sessions is what "progress" means;
            // comparing set 3 against set 2 of the same session — what the old code
            // did whenever two sets shared a date — compares a session against
            // itself and calls the difference progress.
            var topWeightBySession = exercise
                .GroupBy(p => p.SessionId)
                .Select(g => (Date: g.First().date, TopWeight: g.Max(p => p.Set.Weight!.Value)))
                .OrderByDescending(s => s.Date)
                .ToList();

            var lastWeight = topWeightBySession[0].TopWeight;
            var deltaFromPrevious = topWeightBySession.Count > 1
                ? lastWeight - topWeightBySession[1].TopWeight
                : 0;

            strengthProgression.Add(new StrengthProgressionDto
            {
                ExerciseId = exercise.Key,
                CurrentWeight = lastWeight,
                DeltaFromPrevious = deltaFromPrevious,
                ExerciseName = exerciseNamesById.GetValueOrDefault(exercise.Key, ""),
            });
        }

        // The same rule as the roster's, from the same read, so a client's row and their
        // detail never disagree about when the plan runs out.
        var activePlanEnd = activePlan == null
            ? null
            : (await _workoutPlanService.GetActivePlansAsync([clientId])).GetValueOrDefault(clientId)?.LastSessionDate;

        return new ClientWorkoutSummaryDto
        {
            CurrentPlan = activePlan,
            ActivePlanEndsOn = activePlanEnd is { } endsOn ? ClientDayWindow.DayOf(endsOn) : null,
            Plans = orderedPlans,
            Attendance = attendanceWeek,
            StrengthProgression = strengthProgression,
        };
    }

    /// <inheritdoc/>
    public async Task<ClientWorkoutHistoryDto?> GetClientWorkoutHistoryAsync(Guid trainerId, Guid clientId, DateTime date)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // One day asked for, one day read. This used to load every session the client had ever
        // logged and then pick the matching date out of the list.
        var (from, to) = ClientDayWindow.ForRange(date, date);
        var scheduled = await _scheduledWorkoutService.GetUserScheduledWorkoutsInRangeAsync(
            clientId, from, to);

        return new ClientWorkoutHistoryDto()
        {
            Date = date,
            ScheduledWorkout = scheduled.FirstOrDefault(),
        };
    }

    /// <inheritdoc/>
    public async Task<List<ClientSessionSummaryDto>?> GetClientSessionHistoryAsync(Guid trainerId, Guid clientId, int count)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // History means what's already happened — a workout scheduled for next week
        // has nothing logged against it yet and would otherwise sort to the top of a
        // newest-first list and read as an unlogged session.
        var today = DateTime.UtcNow.Date;

        // Read a bounded page, not the client's whole history: this used to load every
        // session they had ever had, build the full prescribed-vs-logged graph for each,
        // and then keep the newest ten.
        //
        // Twice `count`, because CollapseDuplicateSessions below folds sessions away and
        // a page that came back exactly `count` long would then be short. Two rows for one
        // slot is the shape duplication takes here — a repeated push, one twin per
        // device — so doubling refills the page in every case seen in production without
        // giving up the bound this path exists for.
        //
        // The cutoff is the first instant of tomorrow, not tomorrow's UTC midnight: a
        // session is stored as the client's local midnight, so for a client in UTC+2
        // tomorrow's session is already stored as 22:00Z today and would pass a UTC bound.
        var page = CollapseDuplicateSessions(
            await _scheduledWorkoutService.GetRecentSessionsAsync(
                clientId, ClientDayWindow.StartOf(today.AddDays(1)), count * 2))
            .Take(count)
            .ToList();
        if (page.Count == 0) return [];

        // Name and prescription lookups, fetched once for the page rather than per session.
        // WorkoutExercise entries are keyed by their own Id, which is what
        // ScheduledWorkoutExercise.WorkoutExerciseId points at.
        var workoutExerciseIds = page.SelectMany(w => w.Exercises).Select(e => e.WorkoutExerciseId).Distinct().ToList();
        var workoutNamesById = await _workoutService.GetNamesByIdsAsync(
            [.. page.Select(w => w.WorkoutId).Distinct()]);
        var workoutExercisesById = (await _workoutService.GetExercisesByIdsAsync(workoutExerciseIds))
            .ToDictionary(e => e.Id);

        // PR detection needs "best weight before this session", so walk oldest-first
        // and carry a running max per exercise.
        var chronological = page.OrderBy(w => w.ScheduledDate).ToList();

        // Seeded with the client's bests from before this page, so that reading ten sessions
        // still compares each lift against their whole career. Without it a bounded page would
        // report the first time an exercise appears *on the page* as a personal record.
        var bestWeightByExercise = await _scheduledWorkoutService.GetBestWeightsBeforeAsync(
            clientId, chronological[0].ScheduledDate);

        var effectiveExerciseIds = page
            .SelectMany(w => w.Exercises)
            .Select(e => e.OverrideExerciseId
                ?? (workoutExercisesById.TryGetValue(e.WorkoutExerciseId, out var t) ? t.ExerciseId : (Guid?)null))
            .Where(id => id.HasValue)
            .Select(id => id!.Value)
            .Distinct()
            .ToList();
        var exerciseNamesById = await _exerciseService.GetNamesByIdsAsync(effectiveExerciseIds);

        var sessions = new List<ClientSessionSummaryDto>();

        foreach (var workout in chronological)
        {
            var exerciseLogs = new List<SessionExerciseLogDto>();
            double totalVolume = 0;
            var rpes = new List<int>();
            var sessionHasPr = false;

            foreach (var scheduledExercise in CollapseDuplicateEntries(workout.Exercises, workoutExercisesById))
            {
                workoutExercisesById.TryGetValue(scheduledExercise.WorkoutExerciseId, out var exerciseTemplate);

                var loggedSets = scheduledExercise.Sets.OrderBy(s => s.SetNumber).ToList();

                // Whether this entry is still part of the workout the session was built
                // from. It stops being so when the exercise is retired out of the workout,
                // and when the scheduled workout is later pointed at a different workout —
                // neither of which clears the entries already stamped against it.
                var stillProgrammed = exerciseTemplate is not null
                    && exerciseTemplate.RemovedAt is null
                    && exerciseTemplate.WorkoutId == workout.WorkoutId;

                // An entry that is no longer programmed and that the client never logged
                // anything against describes nothing that ever happened. Reporting it as a
                // skipped exercise blamed the client for missing work that was not in
                // their workout. Where sets *were* logged it is real history and stays,
                // without a prescription, since there is no longer one to compare against.
                // A note is something that happened too: "skipped, shoulder flared up" on
                // an exercise since dropped from the workout is exactly what a trainer
                // needs to see.
                var clientNote = string.IsNullOrWhiteSpace(scheduledExercise.Notes)
                    ? null
                    : scheduledExercise.Notes;
                if (!stillProgrammed && loggedSets.Count == 0 && clientNote is null) continue;

                // A substituted exercise reports under what the client actually did,
                // not what was originally programmed.
                var exerciseId = scheduledExercise.OverrideExerciseId ?? exerciseTemplate?.ExerciseId;

                // One template per set number. Re-saving a workout used to append a fresh
                // copy of the whole prescription server-side instead of replacing it, so
                // the raw rows can hold several generations of the same three sets and
                // counting them reported an exercise as having nine.
                var setTemplates = new List<WorkoutSetTemplateResponseDto>();
                if (stillProgrammed)
                {
                    setTemplates = exerciseTemplate!.SetTemplates
                        .GroupBy(t => t.SetNumber)
                        .OrderBy(g => g.Key)
                        .Select(g => g.OrderBy(t => t.OrderPosition).First())
                        .ToList();
                }

                // Targets are per set, not per exercise — a 12/10/8 pyramid must compare
                // each logged set against its own target, not all of them against the first.
                var targetsBySetNumber = setTemplates.ToDictionary(t => t.SetNumber, t => t.TargetReps);

                var prescribed = stillProgrammed ? new PrescribedSetsDto
                {
                    SetCount = setTemplates.Count,
                    TargetRepsPerSet = [.. setTemplates.Select(t => t.TargetReps)],
                } : null;

                var setLogs = new List<SessionSetLogDto>();
                var exerciseHasPr = false;

                foreach (var set in loggedSets)
                {
                    var targetReps = ParseTargetRepsFloor(
                        targetsBySetNumber.GetValueOrDefault(set.SetNumber));

                    setLogs.Add(new SessionSetLogDto
                    {
                        SetNumber = set.SetNumber,
                        Reps = set.Reps,
                        Weight = set.Weight,
                        WeightUnit = set.WeightUnit,
                        Rpe = set.Rpe,
                        SetType = set.SetType,
                        Side = set.Side,
                        // No target, or an unparseable one, counts as hit — don't
                        // flag an unprogrammed exercise as a miss.
                        HitTarget = targetReps is null || set.Reps is null || set.Reps >= targetReps,
                    });

                    // A warm-up is listed with its tag but counts toward nothing: an
                    // easy 10 kg set would drag Avg RPE down and pad the volume, and
                    // the app's own volume and personal bests already skip them.
                    if (!set.IsCompleted || set.SetType == WorkoutSet.WarmUpSetType) continue;

                    totalVolume += (set.Reps ?? 0) * (set.Weight ?? 0);
                    if (set.Rpe is int rpe) rpes.Add(rpe);

                    if (exerciseId is Guid id && set.Weight is double weight)
                    {
                        var previousBest = bestWeightByExercise.GetValueOrDefault(id, 0);
                        if (weight > previousBest)
                        {
                            // Only counts as a PR if there was a prior baseline —
                            // the very first time an exercise is ever logged isn't one.
                            if (bestWeightByExercise.ContainsKey(id)) exerciseHasPr = true;
                            bestWeightByExercise[id] = weight;
                        }
                    }
                }

                if (exerciseHasPr) sessionHasPr = true;

                exerciseLogs.Add(new SessionExerciseLogDto
                {
                    WorkoutExerciseId = scheduledExercise.WorkoutExerciseId,
                    ExerciseName = exerciseId is Guid nameId
                        ? exerciseNamesById.GetValueOrDefault(nameId, "")
                        : "",
                    Prescribed = prescribed,
                    Skipped = loggedSets.Count == 0,
                    IsPr = exerciseHasPr,
                    ClientNote = clientNote,
                    Sets = setLogs,
                });
            }

            sessions.Add(new ClientSessionSummaryDto
            {
                ScheduledWorkoutId = workout.Id,
                // The calendar day the client trained, as a UTC midnight. The stored
                // instant is their local midnight, so printing it showed 30 Sept for a
                // session on 1 Oct. The console reads this value's fields as they are.
                Date = ClientDayWindow.DayOf(workout.ScheduledDate),
                WorkoutName = workoutNamesById.GetValueOrDefault(workout.WorkoutId, ""),
                Status = DeriveStatus(workout),
                IsPr = sessionHasPr,
                TotalVolume = totalVolume,
                AvgRpe = rpes.Count > 0 ? (double?)rpes.Average() : null,
                ClientNote = workout.Notes,
                Exercises = exerciseLogs,
            });
        }

        // The walk had to run oldest-first for the running personal-record max; the screen
        // lists newest-first.
        sessions.Reverse();
        return sessions;
    }

    /// <summary>Drops the meal rows in one day-and-category group that are re-pushes of a
    /// row already in it, so folding the group does not report the client eating
    /// everything twice.</summary>
    /// <remarks>Grouping the day's rows by category stopped the console listing two
    /// breakfasts, but it concatenated their food entries, so a client whose lunch had been
    /// pushed twice went from two lunches of five foods to one lunch of ten — and the
    /// calorie and macro totals, which are summed from the entries, doubled with it. The
    /// row count was the visible half of that defect; this is the other half.
    ///
    /// <para>The rule is exact, not a heuristic: a row is dropped only when its food items
    /// are, as a multiset, identical to those of a row already kept. Two rows listing the
    /// same foods in the same quantities for one category on one day are one meal that was
    /// sent twice — by a reconcile pass that cleared a <c>serverId</c> whose server row was
    /// never gone, by a response lost after the write committed, or by a second device
    /// pushing its own unlinked copy. Rows that differ in any item are kept and
    /// concatenated as before, because there they hold different food and the client really
    /// did eat all of it.</para>
    ///
    /// <para>What this deliberately does not do is de-duplicate <em>within</em> a row.
    /// <c>LoggedMealDto.Foods</c> documents that repeats are real — a client eating two
    /// portions of the same food logs it twice — so a repeated entry inside one meal is
    /// indistinguishable from an accident, and collapsing it would silently under-report
    /// what somebody ate. The place to stop that one is the push (see the sync client's
    /// <c>_syncNewMeal</c>, which now links its entries to the ones the server already
    /// holds before creating any).</para></remarks>
    private static List<MealResponseDto> CollapseRepushedMeals(List<MealResponseDto> sameCategory)
    {
        if (sameCategory.Count < 2) return sameCategory;

        var kept = new List<MealResponseDto>();
        var keptContents = new HashSet<string>();
        foreach (var meal in sameCategory)
        {
            // Ordered so that two rows holding the same foods match whatever order their
            // entries were written in, and counted so that "two portions" stays distinct
            // from "one portion".
            var contents = string.Join(
                ",", meal.FoodEntries.Select(e => e.FoodItemId).OrderBy(id => id));
            // An empty row carries nothing to duplicate; it is folded away regardless.
            if (keptContents.Add(contents) && contents.Length > 0) kept.Add(meal);
        }

        // Every row was empty, or every row was a repeat of the first — either way the
        // group still has to yield something for the category to render.
        return kept.Count > 0 ? kept : [sameCategory[0]];
    }

    /// <summary>Folds the repeated <c>ScheduledWorkout</c> rows a client's history has
    /// accumulated into one session per workout per day, so a trainer is shown the
    /// session the client trained rather than it and its empty twin.</summary>
    /// <remarks>Creating a session was idempotent on the client-supplied id alone, and the
    /// sync client does not supply one — so a push whose response was lost, and a second
    /// device pushing its own local row, each wrote another row for the same workout on the
    /// same day. The trainee app never showed them: its own de-duplication pass has always
    /// treated two rows for one workout and date as duplicates by definition, and merges
    /// them on the device. Nothing merged them on the server, and the console listed each
    /// one — one carrying the client's logged sets, its twins empty and so reading as a
    /// session where every exercise was skipped.
    ///
    /// <para>The entries of every row in a group are kept and handed to
    /// <see cref="CollapseDuplicateEntries"/>, rather than taking the winner's alone:
    /// which twin a set was logged against is an accident of which local row the device
    /// happened to have linked, and dropping the others would drop real training with
    /// them.</para></remarks>
    private static List<ScheduledWorkoutResponseDto> CollapseDuplicateSessions(
        List<ScheduledWorkoutResponseDto> sessions)
    {
        return sessions
            // The day, not the instant: a device writes a day as its local midnight and
            // plan generation writes it as a UTC one, so twins differ by the client's offset
            // and .Date would put them on either side of a UTC date.
            .GroupBy(sw => (sw.WorkoutId, ClientDayWindow.DayOf(sw.ScheduledDate)))
            // The group's order is the incoming order, so a fold preserves the
            // newest-first paging the caller relies on.
            .Select(group =>
            {
                var sameSession = group.ToList();
                if (sameSession.Count == 1) return sameSession[0];

                // The row the client actually used: most logged sets, then completed,
                // then the one created first, so the fold is stable between requests.
                var survivor = sameSession
                    .OrderByDescending(sw => sw.Exercises.Sum(e => e.Sets.Count))
                    .ThenByDescending(sw => sw.IsCompleted)
                    .ThenBy(sw => sw.CreatedAt)
                    .ThenBy(sw => sw.Id)
                    .First();

                return new ScheduledWorkoutResponseDto
                {
                    Id = survivor.Id,
                    WorkoutId = survivor.WorkoutId,
                    // A twin generated by a plan and one scheduled by hand are the same
                    // session; keeping the plan link means FilterToCurrentProgramme and
                    // the adherence reads still recognise it as programmed work.
                    WorkoutPlanId = survivor.WorkoutPlanId ?? sameSession.Select(sw => sw.WorkoutPlanId).FirstOrDefault(id => id is not null),
                    TemplateWorkoutId = survivor.TemplateWorkoutId,
                    ScheduledDate = survivor.ScheduledDate,
                    CreatedAt = sameSession.Min(sw => sw.CreatedAt),
                    Notes = sameSession.Select(sw => sw.Notes).FirstOrDefault(n => !string.IsNullOrWhiteSpace(n)),
                    // Completing or skipping one twin is completing or skipping the
                    // session: the flag lives on whichever row the device was holding.
                    IsCompleted = sameSession.Any(sw => sw.IsCompleted),
                    IsSkipped = sameSession.Any(sw => sw.IsSkipped) && !sameSession.Any(sw => sw.IsCompleted),
                    Exercises = [.. sameSession.SelectMany(sw => sw.Exercises)],
                };
            })
            .ToList();
    }

    /// <summary>Folds a session's exercise entries onto the workout slot each was stamped
    /// from, so a slot the workout holds twice is reported once.</summary>
    /// <remarks>Adding an exercise to a workout is idempotent per
    /// <c>(WorkoutId, ExerciseId, OrderPosition)</c> now, but every duplicate written
    /// before that is still in <c>WorkoutExercises</c>, and nothing will ever remove it:
    /// the sync client collapses duplicate exercises as it pulls a workout, so the trainee
    /// app renders the workout correctly and its user has no way to see, let alone delete,
    /// the second row. Sessions are stamped from the table, not from what the app renders,
    /// so each session carried both — the client logged against one, and the console
    /// reported the other as an exercise they skipped, prescription and all.
    ///
    /// <para>OrderPosition is part of the slot for the same reason it is part of the write
    /// path's key: a workout may legitimately hold the same movement twice — a superset
    /// pairing it with itself — and those instances differ only by position. Two entries
    /// sharing the exercise <em>and</em> the position cannot be anything but twins.</para>
    ///
    /// <para>Entries carrying logged sets are never folded away, even when several in one
    /// slot carry them. That case means the client logged against more than one twin, and
    /// there is no way to merge two sets of logs without inventing or destroying training
    /// history; showing the trainer both is the honest reading. Only the empty twins go,
    /// and only when a sibling in the same slot was actually trained.</para></remarks>
    private static List<ScheduledWorkoutExerciseResponseDto> CollapseDuplicateEntries(
        List<ScheduledWorkoutExerciseResponseDto> entries,
        Dictionary<Guid, WorkoutExerciseResponseDto> workoutExercisesById)
    {
        if (entries.Count < 2) return entries;

        // An entry whose template cannot be resolved is keyed by its own id, so it stands
        // alone rather than being folded into an unrelated slot.
        string SlotOf(ScheduledWorkoutExerciseResponseDto e) =>
            workoutExercisesById.TryGetValue(e.WorkoutExerciseId, out var template)
                ? $"{template.WorkoutId}|{template.ExerciseId}|{template.OrderPosition}"
                : e.Id.ToString();

        var keep = new HashSet<Guid>();
        foreach (var slot in entries.GroupBy(SlotOf))
        {
            var logged = slot.Where(e => e.Sets.Count > 0).ToList();
            List<ScheduledWorkoutExerciseResponseDto> kept;
            if (logged.Count > 0)
            {
                kept = logged;
            }
            else
            {
                // Among empty twins, the one the client wrote a note on is the one
                // they used.
                kept = [slot
                    .OrderByDescending(e => !string.IsNullOrWhiteSpace(e.Notes))
                    .ThenBy(e => e.Id)
                    .First()];
            }
            foreach (var e in kept) keep.Add(e.Id);

            // The note lives on whichever local row the device had linked when it was
            // pushed, which need not be the twin the sets went to. Folding the twin
            // away must not fold the note away with it.
            if (kept.All(e => string.IsNullOrWhiteSpace(e.Notes)))
            {
                var strayNote = slot.Select(e => e.Notes).FirstOrDefault(n => !string.IsNullOrWhiteSpace(n));
                if (strayNote is not null) kept[0].Notes = strayNote;
            }
        }

        return [.. entries.Where(e => keep.Contains(e.Id))];
    }

    /// <summary>Drops the sessions a client is no longer on the hook for, so that every
    /// trainer-facing count and list is drawn from the same set of sessions.</summary>
    /// <remarks>Moving a client onto a new plan only clears <c>IsActive</c> on the old one:
    /// every date that plan ever generated stays in ScheduledWorkouts, unstarted, forever.
    /// Counted as planned-and-not-completed they hold adherence down for work that was never
    /// asked of the client, and listed in Session Review they read as a client who stopped
    /// turning up. A session from a dead plan is only real if the client engaged with it
    /// while the plan was live; sessions scheduled by hand carry no plan and are always the
    /// client's current business.</remarks>
    private static List<ScheduledWorkoutResponseDto> FilterToCurrentProgramme(
        List<ScheduledWorkoutResponseDto> scheduled,
        List<WorkoutPlanResponseDto> plans)
    {
        var activePlanIds = plans.Where(p => p.IsActive).Select(p => p.Id).ToHashSet();

        return scheduled.Where(w =>
            w.WorkoutPlanId is not Guid planId
            || activePlanIds.Contains(planId)
            || w.IsCompleted
            || w.IsSkipped
            || w.Exercises.Any(e => e.Sets.Count > 0)).ToList();
    }

    /// <summary>Counts the sessions planned and completed on the days
    /// <c>[firstDay, endExclusive)</c>, bucketed by the day each is on.</summary>
    /// <remarks>The attendance chart and the weekly check-in both count with this, from a
    /// list already through <see cref="FilterToCurrentProgramme"/>, so the bar for a week and
    /// that week's check-in can't disagree.</remarks>
    private static (int Planned, int Completed) SessionsBetween(
        List<ScheduledWorkoutResponseDto> scheduled, DateTime firstDay, DateTime endExclusive)
    {
        var inWindow = scheduled
            .Where(w => ClientDayWindow.DayOf(w.ScheduledDate) >= firstDay
                     && ClientDayWindow.DayOf(w.ScheduledDate) < endExclusive)
            .ToList();
        return (inWindow.Count, inWindow.Count(w => w.IsCompleted));
    }

    /// <summary>Classifies a session for Session Review: an explicit skip, or a session
    /// with nothing logged at all, is <c>Missed</c>; one the client marked complete is
    /// <c>Done</c>; sets logged without a completion flag is <c>Partial</c>.</summary>
    /// <remarks>Callers must have already excluded future-dated workouts — this treats
    /// "nothing logged" as Missed, which is only true for a session whose day has passed.</remarks>
    private static SessionStatusDto DeriveStatus(ScheduledWorkoutResponseDto workout)
    {
        if (workout.IsSkipped) return SessionStatusDto.Missed;
        if (workout.IsCompleted) return SessionStatusDto.Done;

        var loggedAnything = workout.Exercises.Any(e => e.Sets.Count > 0);
        return loggedAnything ? SessionStatusDto.Partial : SessionStatusDto.Missed;
    }

    /// <summary>Reads the low end of a target-reps string — "10" gives 10, "8-12" gives 8 —
    /// so a logged set can be compared against it. Returns null when there's nothing
    /// parseable, which callers treat as "no target to miss".</summary>
    private static int? ParseTargetRepsFloor(string? targetReps)
    {
        if (string.IsNullOrWhiteSpace(targetReps)) return null;

        var low = targetReps.Split('-', StringSplitOptions.TrimEntries)[0];
        return int.TryParse(low, out var reps) ? (int?)reps : null;
    }

    /// <summary>A client's meals on the days <paramref name="firstDay"/> to
    /// <paramref name="lastDay"/>, bucketed by day, and the food items they reference.</summary>
    /// <remarks>
    /// One meal read and one food read for the whole window. <c>MealFoodEntryResponseDto</c>
    /// only carries a FoodItemId, not the nutrition values themselves, so the entries have to
    /// be resolved against the catalogue — fetched by id: this used to pull the client's
    /// entire food library to resolve seven days of meals.
    /// </remarks>
    private async Task<(Dictionary<DateTime, List<MealResponseDto>> MealsByDay, Dictionary<Guid, FoodItemResponseDto> FoodsById)>
        LoadIntakeAsync(Guid clientId, DateTime firstDay, DateTime lastDay)
    {
        var mealsByDay = (await _mealService.GetMealsInRangeAsync(clientId, firstDay, lastDay))
            .GroupBy(meal => ClientDayWindow.DayOf(meal.Date))
            .ToDictionary(group => group.Key, group => group.ToList());

        var referencedFoodIds = mealsByDay.Values
            .SelectMany(meals => meals)
            .SelectMany(meal => meal.FoodEntries)
            .Select(entry => entry.FoodItemId)
            .Distinct()
            .ToList();
        var foodItemsById = (await _foodItemService.GetFoodItemsByIdsAsync(clientId, referencedFoodIds))
            .ToDictionary(f => f.Id);

        return (mealsByDay, foodItemsById);
    }

    /// <summary>The foods a client ate across <paramref name="meals"/> (one day's), with
    /// meals pushed twice counted once.</summary>
    /// <remarks>Every day total the console shows — the nutrition trend and a check-in's
    /// averages — is a sum over this, never over the raw rows: a second traversal is how
    /// docs/trainer-nutrition-duplicate-meals.md happened.</remarks>
    private static IEnumerable<FoodItemResponseDto> FoodsEaten(
        List<MealResponseDto> meals, Dictionary<Guid, FoodItemResponseDto> foodItemsById) =>
        meals
            .GroupBy(m => MealCategory.Key(m.Category))
            .SelectMany(sameCategory => FoodsInCategory(sameCategory, foodItemsById));

    /// <summary>The foods in one day's meals of one category, with meals pushed twice counted
    /// once.</summary>
    /// <remarks>The one fold under <see cref="FoodsEaten"/> and the Nutrition pane's
    /// per-meal list, so a meal's foods and the day's total can't be counted two ways.</remarks>
    private static IEnumerable<FoodItemResponseDto> FoodsInCategory(
        IEnumerable<MealResponseDto> sameCategory, Dictionary<Guid, FoodItemResponseDto> foodItemsById) =>
        CollapseRepushedMeals([.. sameCategory.OrderBy(m => m.Date)])
            .SelectMany(m => m.FoodEntries)
            .Select(entry => foodItemsById.GetValueOrDefault(entry.FoodItemId))
            .Where(food => food is not null)
            .Select(food => food!);

    /// <inheritdoc/>
    public async Task<CheckInWeekStatsDto> ComputeCheckInWeekAsync(Guid clientId, DateOnly weekEnding, string macro)
    {
        var lastDay = CheckInWeeks.MidnightOf(weekEnding);
        var firstDay = CheckInWeeks.MidnightOf(CheckInWeeks.FirstDay(weekEnding));
        var days = Enumerable.Range(0, 7).Select(i => firstDay.AddDays(i)).ToList();

        // Sessions: the attendance chart's count, for this one week.
        var plans = await _workoutPlanService.GetUserPlansAsync(clientId);
        var scheduled = FilterToCurrentProgramme(
            await _scheduledWorkoutService.GetUserScheduledWorkoutsInRangeAsync(
                clientId, ClientDayWindow.StartOf(firstDay), ClientDayWindow.StartOf(lastDay.AddDays(1))),
            plans);
        var (planned, completed) = SessionsBetween(scheduled, firstDay, lastDay.AddDays(1));

        // Nutrition: the same per-day fold and the same per-day targets as the Nutrition pane.
        var settings = await _userSettingsService.GetSettingsAsync(clientId);
        var trainingDays = settings?.TrainerTargets?.RestDay != null
            ? await _scheduledWorkoutService.GetTrainingDaysAsync(clientId, firstDay, lastDay)
            : null;
        DayTargetsDto TargetsOn(DateTime day) =>
            NutritionTargets.EffectiveFor(settings, trainingDays?.Contains(day) ?? true);
        int? MacroTarget(DayTargetsDto targets) => macro switch
        {
            CheckInMacros.Carbs => targets.CarbsG,
            CheckInMacros.Fat => targets.FatG,
            _ => targets.ProteinG,
        };
        double MacroOf(FoodItemResponseDto food) => macro switch
        {
            CheckInMacros.Carbs => food.Carbs,
            CheckInMacros.Fat => food.Fat,
            _ => food.Protein,
        };

        var (mealsByDay, foodItemsById) = await LoadIntakeAsync(clientId, firstDay, lastDay);
        // A day is logged when something was eaten on it, not when it has a meal row: the app
        // keeps a meal's row after its last food is removed, and that day is missing data,
        // not a day of eating nothing.
        var logged = days
            .Where(mealsByDay.ContainsKey)
            .Select(day => (Day: day, Foods: FoodsEaten(mealsByDay[day], foodItemsById).ToList()))
            .Where(d => d.Foods.Count > 0)
            .ToList();

        var macroTargets = days.Select(day => MacroTarget(TargetsOn(day))).ToList();
        var hasMacroTarget = macroTargets.Any(t => t is not null);
        int? macroDaysHit = hasMacroTarget
            ? logged.Count(d => MacroTarget(TargetsOn(d.Day)) is int target
                && CheckInWeeks.Hits(macro, d.Foods.Sum(MacroOf), target))
            : null;

        // Weight: a weigh-in's Date is the device's wall-clock time sent without an offset and
        // stored as UTC as it stands (body_sync.dart), so its own calendar fields are the
        // client's day. Not ClientDayWindow, which is for local midnights converted to UTC and
        // would move an evening weigh-in to the next day.
        var previousFirst = firstDay.AddDays(-7);
        var weights = (await _weightTrackingService.GetWeightLogsSince(clientId, previousFirst) ?? [])
            .Where(w => w.Date < lastDay.AddDays(1))
            .ToList();
        var thisWeek = weights.Where(w => w.Date >= firstDay).OrderBy(w => w.Date).ToList();
        var lastWeek = weights.Where(w => w.Date < firstDay).ToList();
        double? weekAverage = thisWeek.Count > 0 ? Math.Round(thisWeek.Average(w => w.Weight), 2) : null;
        double? previousAverage = lastWeek.Count > 0 ? Math.Round(lastWeek.Average(w => w.Weight), 2) : null;

        return new CheckInWeekStatsDto
        {
            FirstDay = CheckInWeeks.FirstDay(weekEnding),
            LastDay = weekEnding,
            SessionsPlanned = planned,
            SessionsCompleted = completed,
            DaysLogged = logged.Count,
            AverageCalories = logged.Count > 0
                ? (int)Math.Round(logged.Average(d => d.Foods.Sum(f => f.Calories)))
                : null,
            AverageCalorieTarget = (int)Math.Round(days.Average(day => TargetsOn(day).Calories)),
            Macro = macro,
            MacroDaysHit = macroDaysHit,
            AverageMacroTarget = hasMacroTarget
                ? (int)Math.Round(macroTargets.Where(t => t is not null).Average(t => t!.Value))
                : null,
            WeighIns = thisWeek.Count,
            LatestWeightKg = thisWeek.Count > 0 ? thisWeek[^1].Weight : null,
            WeekAverageWeightKg = weekAverage,
            PreviousWeekAverageWeightKg = previousAverage,
            WeightChangeKg = weekAverage is double a && previousAverage is double b ? Math.Round(a - b, 2) : null,
        };
    }

    /// <inheritdoc/>
    public async Task<ClientNutritionSummaryDto?> GetClientNutritionSummaryAsync(Guid trainerId, Guid clientId, DateTime date)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;

        // Entitlement is checked for BOTH parties and enforced here, not by the
        // console hiding the card: CLAUDE.md's rule that the console gate is a
        // UX guard, never the security boundary, applies to premium data the
        // same as to relationship data. A client of a paying trainer already
        // derives Pro from that trainer's own licence (see DerivesProAsync), so
        // in practice this only locks once the trainer's licence has lapsed —
        // device-side IAP premium is invisible here either way, since it never
        // reaches the server. See docs/trainer-console-micronutrients.md.
        var micronutrientsLocked =
            !await _trainerClientService.DerivesProAsync(trainerId) ||
            !await _trainerClientService.DerivesProAsync(clientId);

        var pinnedNutrients = await _nutrientPins.GetPinsAsync(trainerId, clientId);
        if (pinnedNutrients.Count == 0) pinnedNutrients = [.. NutrientKeys.Defaults];

        var settings = await _userSettingsService.GetSettingsAsync(clientId);

        // One round trip for the whole trend window, bucketed by day here — the
        // seven days used to be seven sequential queries.
        var requestedDay = ClientDayWindow.DayFor(date);
        var trendDays = Enumerable.Range(0, 7).Select(i => requestedDay.AddDays(-i)).ToList();

        // Each day is measured against its own target: the trainer's for a training or a
        // rest day, or the client's own goal (which falls back to the same default the
        // model and the Flutter client use — `?? 0` once made the console report "Target
        // 0 kcal" for someone whose own app showed 2000). Which kind of day it was is only
        // looked up when the answer changes the target, and then once for the whole window.
        var hasRestDayTargets = settings?.TrainerTargets?.RestDay != null;
        var trainingDays = hasRestDayTargets
            ? await _scheduledWorkoutService.GetTrainingDaysAsync(clientId, trendDays.Last(), requestedDay)
            : null;
        DayTargetsDto TargetsOn(DateTime day) =>
            NutritionTargets.EffectiveFor(settings, trainingDays?.Contains(day) ?? true);
        var dayTargets = TargetsOn(requestedDay);
        var (mealsByDay, foodItemsById) = await LoadIntakeAsync(clientId, trendDays.Last(), requestedDay);

        // Folded by category on the way in, exactly as the day's own total is below. The
        // trend bar for the requested day sits next to the calorie ring, and a day whose
        // meals were pushed twice used to have the ring corrected and the bar not — two
        // numbers for the same day, on the same screen, disagreeing by a factor of two.
        int TotalCalories(List<MealResponseDto> meals) =>
            FoodsEaten(meals, foodItemsById).Sum(food => food.Calories);

        var noMeals = new List<MealResponseDto>();
        var todaysMeals = mealsByDay.GetValueOrDefault(requestedDay, noMeals);

        // Resolve each meal against the catalogue here rather than shipping bare
        // food-item ids: the trainer has no route to the client's food catalogue,
        // so an unresolved id would be unrenderable on their side.
        //
        // Grouped by category, because a day can hold more than one row for the same
        // one and a client only ever ate one breakfast. The app writes at most one
        // row per day and category and reads the first of each, so a duplicate is
        // invisible there; this screen listed the rows raw and showed the trainer two
        // of every meal. Creating is idempotent now (see MealService.CreateMealAsync),
        // but rows written before that stay in the database, so the read folds them.
        // Micronutrients travel alongside each LoggedMealDto here as a parallel
        // `ExtendedNutrients?` — the *pre-DTO* value, kept null-preserving —
        // rather than being re-derived later. The day total below sums THESE
        // per-meal values, never a second pass over `todaysMeals`: that second
        // pass is exactly what re-introduced double-counting for calories once
        // (docs/trainer-nutrition-duplicate-meals.md), and a fresh traversal
        // here would risk the same drift for micronutrients — `foods` above is
        // already the CollapseRepushedMeals-cleaned list, so summing anything
        // else would silently disagree with it.
        (LoggedMealDto Dto, ExtendedNutrients? Nutrients) BuildLoggedMeal(
            IGrouping<string, MealResponseDto> sameCategory)
        {
            var meal = sameCategory.First();
            var foods = FoodsInCategory(sameCategory, foodItemsById).ToList();

            // Never parsed when locked: the values must be absent from the
            // payload, not merely unrendered client-side.
            var foodNutrients = micronutrientsLocked
                ? new List<ExtendedNutrients?>()
                : foods.Select(f => ExtendedNutrients.TryParse(f.ExtendedNutrientsJson)).ToList();
            var mealNutrients = foodNutrients.Count == 0
                ? null
                : ExtendedNutrients.Sum(foodNutrients.Where(n => n is not null).Select(n => n!)) is { HasAnyData: true } sum
                    ? sum
                    : null;

            var dto = new LoggedMealDto
            {
                MealId = meal.Id,
                Category = meal.Category,
                FoodNames = foods.Select(f => f.Name).ToList(),
                Foods = foods.Select((f, i) => new LoggedFoodDto
                {
                    FoodItemId = f.Id,
                    Name = f.Name,
                    Grams = f.Gramm,
                    Calories = f.Calories,
                    Macros = new MacroTotalsDto
                    {
                        Protein = f.Protein,
                        Carbs = f.Carbs,
                        Fat = f.Fat,
                    },
                    Micronutrients = foodNutrients.Count == 0 || foodNutrients[i] is null
                        ? null
                        : MicronutrientTotalsDto.From(foodNutrients[i]!),
                }).ToList(),
                Calories = foods.Sum(f => f.Calories),
                Macros = new MacroTotalsDto
                {
                    Protein = foods.Sum(f => f.Protein),
                    Carbs = foods.Sum(f => f.Carbs),
                    Fat = foods.Sum(f => f.Fat),
                },
                Micronutrients = mealNutrients is null ? null : MicronutrientTotalsDto.From(mealNutrients),
            };
            return (dto, mealNutrients);
        }

        var loggedMealResults = todaysMeals
            .GroupBy(meal => MealCategory.Key(meal.Category))
            .Select(BuildLoggedMeal)
            .ToList();
        var loggedMeals = loggedMealResults.Select(r => r.Dto).ToList();

        // The day total, folded from the per-meal values above — see the
        // remark on BuildLoggedMeal for why this must not re-scan the meals.
        var dayNutrientsRaw = loggedMealResults
            .Select(r => r.Nutrients)
            .Where(n => n is not null)
            .Select(n => n!)
            .ToList();
        var dayNutrients = dayNutrientsRaw.Count == 0 ? null : ExtendedNutrients.Sum(dayNutrientsRaw);

        // Days with nothing logged still get an entry, so the chart keeps seven bars.
        var sevenDayTrend = trendDays.Select(day => new DailyCalorieTotalDto
        {
            Date = day,
            TotalCalories = TotalCalories(mealsByDay.GetValueOrDefault(day, noMeals)),
            Goal = TargetsOn(day).Calories,
        }).ToList();

        // Oldest-first reads naturally as a left-to-right bar chart; trendDays
        // walks backwards from `date`.
        sevenDayTrend.Reverse();

        return new ClientNutritionSummaryDto
        {
            Date = date,
            Meals = todaysMeals,
            LoggedMeals = loggedMeals,
            TotalCalories = loggedMeals.Sum(m => m.Calories),
            Macros = new MacroTotalsDto
            {
                Protein = loggedMeals.Sum(m => m.Macros.Protein),
                Carbs = loggedMeals.Sum(m => m.Macros.Carbs),
                Fat = loggedMeals.Sum(m => m.Macros.Fat),
            },
            CalorieGoal = dayTargets.Calories,
            DayTargets = dayTargets,
            Targets = settings?.TrainerTargets,
            IsTrainingDay = trainingDays?.Contains(requestedDay),
            SevenDayTrend = sevenDayTrend,
            Micronutrients = dayNutrients is null ? null : MicronutrientTotalsDto.From(dayNutrients),
            MicronutrientsLocked = micronutrientsLocked,
            PinnedNutrients = pinnedNutrients,
        };
    }

    /// <inheritdoc/>
    public async Task<SetNutrientPinsResult> SetClientNutrientPinsAsync(
        Guid trainerId, Guid clientId, List<string> nutrientKeys)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer)
        {
            return new SetNutrientPinsResult { Status = SetNutrientPinsStatus.NotAuthorized };
        }

        if (nutrientKeys.Any(key => !NutrientKeys.IsValid(key)))
        {
            return new SetNutrientPinsResult { Status = SetNutrientPinsStatus.InvalidNutrientKey };
        }

        // Replaces the whole set rather than adding/removing individual rows —
        // see the remarks on TrainerNutrientPin for why a partial write here
        // isn't safe.
        await _nutrientPins.ReplacePinsAsync(trainerId, clientId, nutrientKeys);

        return new SetNutrientPinsResult
        {
            Status = SetNutrientPinsStatus.Ok,
            PinnedNutrients = nutrientKeys,
        };
    }

    /// <inheritdoc/>
    public async Task<NutritionTargetsDto?> SetClientNutritionTargetsAsync(Guid trainerId, Guid clientId, NutritionTargetsDto targets)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _userSettingsService.SetTrainerTargetsAsync(clientId, trainerId, targets);
    }

    /// <inheritdoc/>
    public async Task<bool> ClearClientNutritionTargetsAsync(Guid trainerId, Guid clientId)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return false;
        await _userSettingsService.SetTrainerTargetsAsync(clientId, trainerId, null);
        return true;
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> SendMealTemplateAsync(Guid trainerId, Guid clientId, SendMealTemplateRequestDto request)
    {
        var isTrainer = await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId);
        if (!isTrainer) return null;
        return await _mealTemplateService.SendCopyAsync(request.TemplateId, trainerId, clientId, request.Id);
    }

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
        return await _workoutPlanService.UpdatePlanAsync(planId, clientId, dto, actingAsTrainer: true);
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
    public async Task<TrainerPlanResult> SetClientPlanScheduleAsync(Guid trainerId, Guid clientId, Guid planId, SetPlanScheduleRequestDto dto)
    {
        var (status, plan) = await TrainerPlanAsync(trainerId, clientId, planId);
        if (status != TrainerWorkoutStatus.Ok) return new TrainerPlanResult(status);

        // A day, whatever instant the console sent for it; not before yesterday, which is as
        // far as a trainer west of UTC can be behind the server's date.
        var startDay = ClientDayWindow.DayFor(dto.StartDate);
        if (startDay < DateTime.UtcNow.Date.AddDays(-1)) return new TrainerPlanResult(TrainerWorkoutStatus.InvalidSchedule);

        var slots = dto.Slots ?? [];
        if (!dto.IsFreeChoice)
        {
            var planWorkouts = plan!.WorkoutIds.ToHashSet();
            var valid = dto.Weeks != null
                && slots.Any(s => s != null)
                && slots.All(s => s == null || planWorkouts.Contains(s.Value));
            if (!valid) return new TrainerPlanResult(TrainerWorkoutStatus.InvalidSchedule);
        }

        var updated = await _workoutPlanService.SetScheduleAsync(
            planId, clientId, dto.IsFreeChoice, startDay, slots, dto.IsFreeChoice ? null : dto.Weeks * 7);
        return updated == null ? new TrainerPlanResult(TrainerWorkoutStatus.NotFound) : new TrainerPlanResult(TrainerWorkoutStatus.Ok, updated);
    }

    /// <inheritdoc/>
    public async Task<TrainerPlanResult> ExtendClientPlanScheduleAsync(Guid trainerId, Guid clientId, Guid planId, int toDurationDays)
    {
        var (status, plan) = await TrainerPlanAsync(trainerId, clientId, planId);
        if (status != TrainerWorkoutStatus.Ok) return new TrainerPlanResult(status);
        if (plan!.IsFreeChoice || plan.DurationDays == null || CycleCalendar.Parse(plan.CyclePatternJson).Count == 0)
        {
            return new TrainerPlanResult(TrainerWorkoutStatus.InvalidSchedule);
        }

        var updated = await _workoutPlanService.ExtendScheduleAsync(planId, clientId, toDurationDays);
        return updated == null ? new TrainerPlanResult(TrainerWorkoutStatus.NotFound) : new TrainerPlanResult(TrainerWorkoutStatus.Ok, updated);
    }

    /// <summary>The client's plan, if the caller is their Active trainer and it is a plan a
    /// trainer gave them — a plan the client built has a schedule that is theirs.</summary>
    private async Task<(TrainerWorkoutStatus, WorkoutPlanResponseDto?)> TrainerPlanAsync(Guid trainerId, Guid clientId, Guid planId)
    {
        if (!await _trainerClientService.IsActiveTrainerOfAsync(trainerId, clientId)) return (TrainerWorkoutStatus.NotPermitted, null);
        var plan = await _workoutPlanService.GetPlanByIdAsync(planId, clientId);
        if (plan == null) return (TrainerWorkoutStatus.NotFound, null);
        return plan.AssignedByTrainer ? (TrainerWorkoutStatus.Ok, plan) : (TrainerWorkoutStatus.NotTrainerPlan, null);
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
    /// cref="CollapseDuplicateEntries"/> folds Session Review's sessions on — and drops any
    /// entry whose exercise definition no longer exists (absent from <paramref
    /// name="exerciseNames"/>; see <see cref="ExerciseNamesForAsync"/>).</summary>
    /// <remarks>Duplicate rows in one slot are residue from before adding an exercise became
    /// idempotent per slot (`docs/trainer-session-review.md` §2); nothing will ever delete
    /// them on its own, because this is a training log, not a table a migration gets to tidy.
    /// Every other reader of these tables already folds duplicates on read — the sync client
    /// as it pulls, Session Review as it reports — so the Workout Builder rendering the raw
    /// rows was the one place a trainer could ever see them.
    ///
    /// Unlike <see cref="CollapseDuplicateEntries"/>, this fold always keeps exactly one row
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
