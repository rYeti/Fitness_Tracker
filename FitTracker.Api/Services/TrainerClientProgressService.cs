using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ITrainerClientProgressService"/>.</summary>
public class TrainerClientProgressService(
    ITrainerClientService trainerClientService,
    IWeightTrackingService weightTrackingService,
    IWorkoutPlanService workoutPlanService,
    IScheduledWorkoutService scheduledWorkoutService,
    IExerciseService exerciseService,
    IWorkoutService workoutService,
    IBodyMeasurementService bodyMeasurementService,
    IRevenueCatService revenueCat) : ITrainerClientProgressService
{
    private readonly ITrainerClientService _trainerClientService = trainerClientService;
    private readonly IWeightTrackingService _weightTrackingService = weightTrackingService;
    private readonly IWorkoutPlanService _workoutPlanService = workoutPlanService;
    private readonly IScheduledWorkoutService _scheduledWorkoutService = scheduledWorkoutService;
    private readonly IExerciseService _exerciseService = exerciseService;
    private readonly IWorkoutService _workoutService = workoutService;
    private readonly IBodyMeasurementService _bodyMeasurementService = bodyMeasurementService;
    private readonly IRevenueCatService _revenueCat = revenueCat;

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
        var weekStart = ClientTrainingFolds.WeekStartFor(today);
        // The screen reports 12 weeks, so read 12 weeks. This used to load the client's entire
        // training history — every session, exercise and set they had ever logged — and then
        // slice a quarter of a year out of it in memory.
        var rangeStart = weekStart.AddDays(-7 * (AttendanceWeeks - 1));
        var rangeEnd = weekStart.AddDays(7);

        var currentClientPlan = await _workoutPlanService.GetUserPlansAsync(clientId);
        // Read at the instants those calendar days start at, then bucketed by the day each
        // session is on: the stored value is a local midnight, not a UTC one.
        var scheduled = ClientTrainingFolds.FilterToCurrentProgramme(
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
            var (planned, completed) = ClientTrainingFolds.SessionsBetween(scheduled, windowStart, windowStart.AddDays(7));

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
                ExerciseName = exerciseNamesById.TryGetValue(exercise.Key, out var n) ? n.Name : "",
                ExerciseNameDe = n?.NameDe,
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
        var now = DateTime.UtcNow;
        var today = now.Date;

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

                var names = exerciseId is Guid nameId ? exerciseNamesById.GetValueOrDefault(nameId) : null;
                exerciseLogs.Add(new SessionExerciseLogDto
                {
                    WorkoutExerciseId = scheduledExercise.WorkoutExerciseId,
                    ExerciseName = names?.Name ?? "",
                    ExerciseNameDe = names?.NameDe,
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
                Status = DeriveStatus(workout, now),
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

    /// <summary>Classifies a session for Session Review: an explicit skip, or a session
    /// with nothing logged at all, is <c>Missed</c>; one the client marked complete is
    /// <c>Done</c>; sets logged without a completion flag is <c>Partial</c>.</summary>
    /// <remarks>Callers must have already excluded future-dated workouts. "Nothing logged" is
    /// Missed only once the session's day is over; until then it is <c>Planned</c>, because the
    /// client can still train later that day.</remarks>
    private static SessionStatusDto DeriveStatus(ScheduledWorkoutResponseDto workout, DateTime now)
    {
        if (workout.IsSkipped) return SessionStatusDto.Missed;
        if (workout.IsCompleted) return SessionStatusDto.Done;

        var loggedAnything = workout.Exercises.Any(e => e.Sets.Count > 0);
        if (loggedAnything) return SessionStatusDto.Partial;
        // shortcut: the client's zone is unknown, so a day counts as over only once it is over
        // in UTC-12. A UTC or European client's yesterday reads Planned until 12:00 UTC, never a
        // wrong Missed. Revisit if the client's zone is ever stored (docs/console-pre-launch-fixes.md §2).
        return ClientDayWindow.HasEnded(ClientDayWindow.DayOf(workout.ScheduledDate), now)
            ? SessionStatusDto.Missed
            : SessionStatusDto.Planned;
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
}
