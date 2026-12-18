import 'dart:convert';

import 'package:drift/drift.dart';
import '../../../core/utils/cycle_calendar.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_plan.dart';
import '../../app_database.dart';
import '../../workouts/workout_limits.dart';

part 'workout_plan_dao.g.dart';

/// The user's own active Cycle plan and when it runs out: the day of its last
/// session. [lastDay] is null for a plan with no sessions yet.
class OwnCyclePlanEnd {
  final int planId;
  final String name;
  final DateTime? lastDay;
  const OwnCyclePlanEnd({required this.planId, required this.name, required this.lastDay});
}

@DriftAccessor(tables: [WorkoutPlanTable, WorkoutPlanWorkoutTable])
class WorkoutPlanDao extends DatabaseAccessor<AppDatabase>
    with _$WorkoutPlanDaoMixin {
  WorkoutPlanDao(super.db);

  // Get all workout plans. Excludes pendingDelete (3): a delete now marks
  // rather than removes the row outright, so a plan the trainee just deleted
  // must stop appearing here well before the sync push actually reaches the
  // server — see WorkoutPlanDao.markPlanPendingDelete.
  Future<List<WorkoutPlanTableData>> getAllPlans() =>
      (select(workoutPlanTable)..where((p) => p.syncStatus.isNotValue(3))).get();

  // Get active workout plans
  Future<List<WorkoutPlanTableData>> getActivePlans() => (select(
    workoutPlanTable,
  )..where((p) => p.isActive.equals(true) & p.syncStatus.isNotValue(3))).get();

  /// Makes [planId] the one active plan: every other active plan is switched
  /// off and this one on, in one transaction, so no reader (nor a push) sees
  /// none active or two. A plan that is already active is left as it is, so
  /// choosing it again changes no row and pushes nothing.
  ///
  /// The server keeps at most one active plan per user as well, and the pull
  /// takes its `isActive` over a clean row (`plan_sync.dart`). This is the
  /// device's half of the rule, and its only copy: the plan editor, the
  /// workouts list, the plan wizard and the CSV import each used to type the
  /// two writes out themselves, outside a transaction
  /// (docs/codebase-architecture-review-2026-10.md §15.4).
  Future<void> setActivePlan(int planId) => transaction(() async {
    await (update(workoutPlanTable)..where(
      (p) => p.isActive.equals(true) & p.id.equals(planId).not(),
    )).write(const WorkoutPlanTableCompanion(isActive: Value(false)));
    await (update(workoutPlanTable)..where(
      (p) => p.id.equals(planId) & p.isActive.equals(false),
    )).write(const WorkoutPlanTableCompanion(isActive: Value(true)));
  });

  // The plan the user is training, when it is a Cycle they made themselves: the
  // one that can run out on their phone. A trainer's is the trainer's to extend
  // (`docs/trainer-plan-schedules.md` §9), and a Free-choice plan has no end.
  // A session being deleted (3) no longer counts.
  static const _ownCyclePlanEndSql = '''
    SELECT p.id AS plan_id, p.name AS name,
      (SELECT MAX(s.scheduled_date) FROM scheduled_workout_table s
        WHERE s.workout_plan_id = p.id AND s.sync_status != 3) AS last_day
    FROM workout_plan_table p
    WHERE p.is_active = 1 AND p.is_free_choice = 0 AND p.assigned_by_trainer = 0
      AND p.sync_status != 3
    ORDER BY p.created_at DESC, p.id DESC
    LIMIT 1''';

  OwnCyclePlanEnd _toOwnCyclePlanEnd(QueryRow row) => OwnCyclePlanEnd(
    planId: row.read<int>('plan_id'),
    name: row.read<String>('name'),
    lastDay: row.readNullable<DateTime>('last_day'),
  );

  Selectable<OwnCyclePlanEnd> _ownCyclePlanEnd() => customSelect(
    _ownCyclePlanEndSql,
    readsFrom: {workoutPlanTable, attachedDatabase.scheduledWorkoutTable},
  ).map(_toOwnCyclePlanEnd);

  Future<OwnCyclePlanEnd?> ownCyclePlanEnd() => _ownCyclePlanEnd().getSingleOrNull();

  Stream<OwnCyclePlanEnd?> watchOwnCyclePlanEnd() => _ownCyclePlanEnd().watchSingleOrNull();

  /// Lengthens the user's own Cycle plan [planId] by [weeks] weeks, laying the
  /// sessions its days put on the new dates, and returns how many it laid.
  ///
  /// The cycle carries on by calendar position from the plan's first day
  /// ([cycleDays]), so a postponed session keeps its new date and the pattern behind
  /// it does not move. A day that already holds a session of the plan is left alone,
  /// which also makes a repeat of the same extension add nothing for the days it
  /// already laid. The plan's length is written last and, being a pushed column,
  /// marks the plan for the next push.
  Future<int> extendCyclePlan(int planId, int weeks, {DateTime? now}) {
    return transaction(() async {
      final plan = await (select(workoutPlanTable)
        ..where((p) => p.id.equals(planId))).getSingleOrNull();
      if (plan == null) return 0;

      final decoded = _decodeSlots(plan.cyclePatternJson);
      if (decoded.isEmpty) return 0;

      final today = now ?? DateTime.now();
      final anchor = DateTime(plan.startDate.year, plan.startDate.month, plan.startDate.day);
      final sessions = await (select(attachedDatabase.scheduledWorkoutTable)
        ..where((s) => s.workoutPlanId.equals(planId) & s.syncStatus.isNotValue(3))).get();
      final laid = {for (final s in sessions) _dayKey(s.scheduledDate)};

      // A plan from before its length was kept reads it from its last session.
      final lastIndex = sessions.isEmpty
          ? -1
          : sessions
              .map((s) => calendarDaysBetween(anchor, s.scheduledDate))
              .reduce((a, b) => a > b ? a : b);
      final window = extensionWindow(
        durationDays: plan.durationDays ?? lastIndex + 1,
        daysSinceStart: calendarDaysBetween(anchor, today),
        weeks: weeks,
      );

      final added = await _lay(
        planId,
        cycleDays(anchor: anchor, slots: decoded, fromIndex: window.from, toIndex: window.to),
        laid,
      );

      await (update(workoutPlanTable)..where((p) => p.id.equals(planId)))
          .write(WorkoutPlanTableCompanion(durationDays: Value(window.to)));
      return added;
    });
  }

  /// The first workout the user's own plan [planId] would put on the calendar if it
  /// went from Free choice back to its Cycle now ([resumeCyclePlan]), so the switch can
  /// show it before anything changes. Null when the plan has no cycle to go back to: one
  /// made as Free choice is saved with no pattern.
  Future<({DateTime day, String name})?> cycleResumePreview(int planId, {DateTime? now}) async {
    final point = await _resumePoint(planId, now ?? DateTime.now());
    if (point == null) return null;
    for (final next in cycleDays(
      anchor: point.anchor,
      slots: point.slots,
      fromIndex: point.from,
      toIndex: point.from + point.slots.length,
    )) {
      if (next.name != 'Rest Day' && !point.laid.contains(_dayKey(next.day))) return next;
    }
    return null;
  }

  /// Takes the user's own plan [planId] from Free choice back to its Cycle for [weeks]
  /// weeks, and returns how many sessions it laid.
  ///
  /// The cycle carries on after the last workout the user did ([_resumePoint]), from the
  /// first day from today that holds no session of the plan. The plan's first day moves so
  /// the calendar-position rule ([cycleDays]) puts that slot on that day, which is what
  /// keeps Extend, the run-out banner and its reminder in step with these sessions.
  /// Switching to Free choice took the cycle's sessions away; this is the only thing that
  /// lays them again (`docs/trainer-plan-schedules.md` §14).
  Future<int> resumeCyclePlan(int planId, int weeks, {DateTime? now}) {
    return transaction(() async {
      final point = await _resumePoint(planId, now ?? DateTime.now());
      if (point == null) return 0;
      final to = point.from + weeks * 7;
      final added = await _lay(
        planId,
        cycleDays(anchor: point.anchor, slots: point.slots, fromIndex: point.from, toIndex: to),
        point.laid,
      );
      await (update(workoutPlanTable)..where((p) => p.id.equals(planId))).write(
        WorkoutPlanTableCompanion(
          isFreeChoice: const Value(false),
          startDate: Value(point.anchor),
          durationDays: Value(to),
        ),
      );
      return added;
    });
  }

  /// Where a plan's Cycle carries on when it leaves Free choice: the plan's new first day
  /// ([anchor]), the slot index of the first day to lay ([from]), the slots, and the days
  /// that already hold one of the plan's sessions. Null when the pattern names no workout.
  Future<({DateTime anchor, int from, List<String> slots, Set<String> laid})?> _resumePoint(
    int planId,
    DateTime now,
  ) async {
    final plan = await (select(workoutPlanTable)..where((p) => p.id.equals(planId))).getSingleOrNull();
    if (plan == null) return null;
    final slots = _decodeSlots(plan.cyclePatternJson);
    if (!slots.any((s) => s != 'Rest Day')) return null;

    final today = DateTime(now.year, now.month, now.day);
    final sessions = await (select(attachedDatabase.scheduledWorkoutTable)
      ..where((s) => s.workoutPlanId.equals(planId) & s.syncStatus.isNotValue(3))).get();
    final laid = {for (final s in sessions) _dayKey(s.scheduledDate)};
    var first = today;
    while (laid.contains(_dayKey(first))) {
      first = DateTime(first.year, first.month, first.day + 1);
    }

    // The last workout: the latest one done up to today, or today's even if not done
    // yet. A skipped session, a rest day or a workout the cycle doesn't name is passed over.
    final candidates = sessions.where((s) {
      final daysAgo = calendarDaysBetween(s.scheduledDate, today);
      return !s.isSkipped && daysAgo >= 0 && (s.isCompleted || daysAgo == 0);
    }).toList()
      ..sort((a, b) {
        final byDay = b.scheduledDate.compareTo(a.scheduledDate);
        return byDay != 0 ? byDay : b.id.compareTo(a.id);
      });
    final workouts = await (attachedDatabase.select(attachedDatabase.workoutTable)
      ..where((w) => w.id.isIn({for (final s in candidates) s.templateWorkoutId ?? s.workoutId}))).get();
    final nameOf = {for (final w in workouts) w.id: w.name};
    String? lastWorkout;
    var restDaysTaken = 0;
    for (final s in candidates) {
      final name = nameOf[s.templateWorkoutId ?? s.workoutId];
      if (name == null || name == 'Rest Day' || !slots.contains(name)) continue;
      lastWorkout = name;
      restDaysTaken = calendarDaysBetween(s.scheduledDate, first) - 1;
      break;
    }

    final from = resumeSlot(slots: slots, lastWorkout: lastWorkout, restDaysTaken: restDaysTaken);
    return (
      anchor: DateTime(first.year, first.month, first.day - from),
      from: from,
      slots: slots,
      laid: laid,
    );
  }

  /// The cycle of the user's own plan [planId] as its editor opens it
  /// (`docs/trainer-plan-schedules.md` §15): the day the edited cycle starts on
  /// ([_cycleFirstDay]), the days, and how many days from then the plan runs. A Cycle's
  /// days are turned round so the first is the one that day already holds, so saving them
  /// unchanged lays every workout on the day it was on. Null for a trainer's plan, whose
  /// schedule is the trainer's (§9).
  Future<({DateTime firstDay, List<String> slots, int days})?> cycleDraft(int planId, {DateTime? now}) async {
    final plan = await (select(workoutPlanTable)..where((p) => p.id.equals(planId))).getSingleOrNull();
    if (plan == null || plan.assignedByTrainer) return null;
    final firstDay = _cycleFirstDay(plan, await _sessionsOf(planId), now ?? DateTime.now());
    final slots = _decodeSlots(plan.cyclePatternJson);
    const newCycleDays = 12 * 7; // the create flow's default length
    // A Free-choice plan has no rhythm on the calendar to keep: its days read as stored.
    if (plan.isFreeChoice || slots.isEmpty) return (firstDay: firstDay, slots: slots, days: newCycleDays);

    final offset = calendarDaysBetween(plan.startDate, firstDay);
    final shift = offset % slots.length;
    final left = (plan.durationDays ?? 0) - offset;
    return (
      firstDay: firstDay,
      slots: [...slots.sublist(shift), ...slots.sublist(0, shift)],
      days: left > 0 ? left : newCycleDays,
    );
  }

  /// Gives the user's own plan [planId] the cycle [slots], run for [days] days from the
  /// day [cycleDraft] showed as Day 1, and returns how many sessions it laid.
  ///
  /// The cycle is the end state from that day on, as a trainer's schedule change is
  /// (§5): a session already on the day the new cycle puts the same workout on is kept
  /// under its id, an untrained one that doesn't match is removed, and a day left empty
  /// gets one. Today's session, the past and anything trained stay as they are. The plan
  /// starts on that day now ([WorkoutPlanTableData.startDate] is the anchor every reader
  /// counts slots from), and a plan on Free choice becomes a Cycle.
  Future<int> setOwnCycle(int planId, List<String> slots, int days, {DateTime? now}) {
    return transaction(() async {
      final plan = await (select(workoutPlanTable)..where((p) => p.id.equals(planId))).getSingleOrNull();
      if (plan == null || plan.assignedByTrainer || !slots.any((s) => s != 'Rest Day')) return 0;
      final firstDay = _cycleFirstDay(plan, await _sessionsOf(planId), now ?? DateTime.now());
      final wanted = cycleDays(anchor: firstDay, slots: slots, fromIndex: 0, toIndex: days);
      final idOf = {for (final name in slots.toSet()) name: await _workoutIdFor(planId, name)};
      final wantedOn = {for (final d in wanted) _dayKey(d.day): idOf[d.name]};

      await _removeUntrainedSessions(
        planId,
        from: firstDay,
        keep: (s) => wantedOn[_dayKey(s.scheduledDate)] == (s.templateWorkoutId ?? s.workoutId),
      );
      final laid = {for (final s in await _sessionsOf(planId)) _dayKey(s.scheduledDate)};
      final added = await _lay(planId, wanted, laid);

      await (update(workoutPlanTable)..where((p) => p.id.equals(planId))).write(
        WorkoutPlanTableCompanion(
          isFreeChoice: const Value(false),
          cyclePatternJson: Value(jsonEncode(slots)),
          startDate: Value(firstDay),
          durationDays: Value(days),
        ),
      );
      return added;
    });
  }

  /// The day an edited cycle starts on: today, unless today already holds a session of
  /// the plan (the workout of the day stays, whatever the edit), then tomorrow. A Cycle
  /// that hasn't started yet keeps its first day.
  DateTime _cycleFirstDay(WorkoutPlanTableData plan, List<ScheduledWorkoutTableData> sessions, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final first = sessions.any((s) => _dayKey(s.scheduledDate) == _dayKey(today))
        ? DateTime(today.year, today.month, today.day + 1)
        : today;
    final start = DateTime(plan.startDate.year, plan.startDate.month, plan.startDate.day);
    return !plan.isFreeChoice && start.isAfter(first) ? start : first;
  }

  Future<List<ScheduledWorkoutTableData>> _sessionsOf(int planId) =>
      (select(attachedDatabase.scheduledWorkoutTable)
        ..where((s) => s.workoutPlanId.equals(planId) & s.syncStatus.isNotValue(3))).get();

  /// Schedules each of [days] for plan [planId], except a day in [laid] (one that
  /// already holds a session of the plan); returns how many it laid.
  Future<int> _lay(int planId, List<({DateTime day, String name})> days, Set<String> laid) async {
    final workoutIds = <String, int?>{};
    var added = 0;
    for (final (:day, :name) in days) {
      if (laid.contains(_dayKey(day))) continue;
      final workoutId = workoutIds[name] ??= await _workoutIdFor(planId, name);
      if (workoutId == null) continue;
      await attachedDatabase.scheduledWorkoutDao.scheduleWorkout(
        ScheduledWorkoutTableCompanion.insert(
          workoutId: workoutId,
          templateWorkoutId: Value(workoutId),
          scheduledDate: day,
          workoutPlanId: Value(planId),
        ),
      );
      added++;
    }
    return added;
  }

  /// The names in a Cycle plan's pattern, or none when it isn't a list of names
  /// (a trainer's holds ids, and is never extended here).
  static List<String> _decodeSlots(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is List && decoded.every((s) => s is String)) return decoded.cast<String>();
    } on FormatException {
      // Not JSON: no slots.
    }
    return const [];
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// The workout a slot named [name] puts on the calendar. "Rest Day" is a workout of
  /// its own that the create flow makes once and every plan's rest days point at; any
  /// other name is one of the plan's own workouts.
  Future<int?> _workoutIdFor(int planId, String name) async {
    final workouts = attachedDatabase.workoutDao;
    if (name == 'Rest Day') {
      final existing = await workouts.getWorkoutByNameOrNull('Rest Day');
      if (existing != null) return existing.id;
      final id = await workouts.saveCompleteWorkout(
        Workout(
          name: 'Rest Day',
          isTemplate: true,
          exercises: [],
          difficulty: WorkoutDifficulty.beginner,
          // The API refuses 0 (docs/mobile-data-usage.md §11).
          estimatedDurationMinutes: WorkoutLimits.minDurationMinutes,
        ),
      );
      await (attachedDatabase.update(attachedDatabase.workoutTable)
        ..where((w) => w.id.equals(id))).write(const WorkoutTableCompanion(color: Value(0xFF9E9E9E)));
      return id;
    }
    final query = select(workoutPlanWorkoutTable).join([
      innerJoin(
        attachedDatabase.workoutTable,
        attachedDatabase.workoutTable.id.equalsExp(workoutPlanWorkoutTable.workoutId),
      ),
    ])
      ..where(workoutPlanWorkoutTable.planId.equals(planId) & attachedDatabase.workoutTable.name.equals(name))
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.read(attachedDatabase.workoutTable.id);
  }

  // Get a specific plan with its workouts
  Future<WorkoutPlan?> getCompletePlanById(int id) async {
    final planData =
        await (select(workoutPlanTable)
          ..where((p) => p.id.equals(id))).getSingleOrNull();

    if (planData == null) return null;

    // Get all workout IDs in this plan
    final workoutLinks =
        await (select(workoutPlanWorkoutTable)
          ..where((link) => link.planId.equals(id))).get();

    final workoutIds = workoutLinks.map((link) => link.workoutId).toList();

    // Get all workouts
    final workouts = <Workout>[];
    final workoutDao = db.workoutDao;

    for (final workoutId in workoutIds) {
      final workout = await workoutDao.getCompleteWorkoutById(workoutId);
      if (workout != null) {
        workouts.add(workout);
      }
    }

    // Create and return the complete plan
    return WorkoutPlan(
      id: planData.id,
      name: planData.name,
      description: planData.description,
      startDate: planData.startDate,
      workouts: workouts,
      isActive: planData.isActive,
      isFreeChoice: planData.isFreeChoice,
      assignedByTrainer: planData.assignedByTrainer,
    );
  }

  // Save a workout plan with its workouts
  Future<int> saveWorkoutPlan(WorkoutPlan plan) async {
    return transaction(() async {
      // 1. Save the plan
      final planCompanion = WorkoutPlanTableCompanion(
        id: plan.id == null ? const Value.absent() : Value(plan.id!),
        name: Value(plan.name),
        description: Value(plan.description),
        startDate: Value(plan.startDate),
        isActive: Value(plan.isActive),
      );

      // Update in place rather than INSERT OR REPLACE, which deletes the row
      // and inserts a fresh one — losing its server id, its sync status and
      // every column this companion doesn't set.
      final int planId;
      if (plan.id == null) {
        planId = await into(workoutPlanTable).insert(planCompanion);
      } else {
        planId = plan.id!;
        await (update(workoutPlanTable)
          ..where((p) => p.id.equals(planId))).write(planCompanion);
      }

      // If updating, delete old workout links
      if (plan.id != null) {
        await (delete(workoutPlanWorkoutTable)
          ..where((link) => link.planId.equals(plan.id!))).go();
      }

      // 2. Save each workout in the plan
      final workoutDao = db.workoutDao;

      for (final workout in plan.workouts) {
        // Save the workout
        final workoutId = await workoutDao.saveCompleteWorkout(workout);

        // Create link between plan and workout
        await into(workoutPlanWorkoutTable).insert(
          WorkoutPlanWorkoutTableCompanion(
            planId: Value(planId),
            workoutId: Value(workoutId),
          ),
        );
      }

      return planId;
    });
  }

  // Delete a workout plan and unlink its workouts
  Future<bool> deleteWorkoutPlan(int id) {
    return transaction(() async {
      // Delete links to workouts
      await (delete(workoutPlanWorkoutTable)
        ..where((link) => link.planId.equals(id))).go();

      // Sessions scheduled from it outlive it, detached — the server's
      // ON DELETE SET NULL on the same column. Foreign keys aren't enforced
      // here, so nothing else would clear it, and a session left pointing at a
      // deleted plan's id would be grouped under a plan that no longer exists.
      await (update(attachedDatabase.scheduledWorkoutTable)
        ..where((sw) => sw.workoutPlanId.equals(id))).write(
        const ScheduledWorkoutTableCompanion(workoutPlanId: Value(null)),
      );

      // Delete plan
      final rowsDeleted =
          await (delete(workoutPlanTable)..where((p) => p.id.equals(id))).go();

      return rowsDeleted > 0;
    });
  }

  /// Deletes a plan the way the user means it: the plan goes, and so do the
  /// sessions it scheduled that were never trained — but every session the
  /// user actually did stays, with its logged sets.
  ///
  /// A session counts as trained if it has any logged set or was marked
  /// complete. The plan itself is marked `pendingDelete` so the push can tell
  /// the server; once it has, [deleteWorkoutPlan] detaches the sessions that
  /// were kept. The untrained ones are deleted outright, which the database
  /// records as server DELETEs — for every one with an id, pushed or not, since
  /// a lost create answer can leave one on the server
  /// (`lib/core/sync/sync_triggers.dart`) — and which takes them off the
  /// calendar at once rather than after the next sync.
  ///
  /// The workouts list used to mark *every* session of the plan for deletion,
  /// logged ones included, and the server then deleted that training history
  /// for good. The plan editor did the opposite and left even the future,
  /// never-trained sessions behind on the calendar. Both call this now.
  Future<void> deletePlanKeepingHistory(int planId) {
    return transaction(() async {
      await _removeUntrainedSessions(planId);
      await markPlanPendingDelete(planId);
    });
  }

  /// Takes a plan's untrained sessions on or after [from] off the calendar,
  /// by the same rule as [deletePlanKeepingHistory]: a session that was
  /// completed or has a logged set stays, and the rest go with their exercise
  /// rows. Switching a plan to free choice calls this for its future sessions.
  ///
  /// That switch used to delete every session from tomorrow on with a query of
  /// its own: one the user had started and then postponed went with its logged
  /// sets, on the device and, through the recorded DELETE, on the server, and
  /// every deleted session's exercise rows were left behind, since foreign
  /// keys are not enforced here (docs/codebase-architecture-review-2026-10.md
  /// §15.3).
  Future<void> removeUntrainedSessions(int planId, {required DateTime from}) =>
      transaction(() => _removeUntrainedSessions(planId, from: from));

  /// [keep] spares a session the caller still wants where it is.
  Future<void> _removeUntrainedSessions(
    int planId, {
    DateTime? from,
    bool Function(ScheduledWorkoutTableData session)? keep,
  }) async {
    final db = attachedDatabase;
    final sessions =
        await (select(db.scheduledWorkoutTable)..where(
          (sw) =>
              sw.workoutPlanId.equals(planId) &
              (from == null
                  ? const Constant(true)
                  : sw.scheduledDate.isBiggerOrEqualValue(from)),
        )).get();
    for (final session in sessions) {
      if (session.isCompleted || (keep?.call(session) ?? false)) continue;
      final exercises =
          await (select(db.scheduledWorkoutExerciseTable)
            ..where((se) => se.scheduledWorkoutId.equals(session.id))).get();
      final logged =
          exercises.isEmpty
              ? null
              : await (select(db.workoutSetTable)
                    ..where(
                      (s) => s.scheduledWorkoutExerciseId.isIn(
                        exercises.map((e) => e.id),
                      ),
                    )
                    ..limit(1))
                  .getSingleOrNull();
      if (logged != null) continue;

      await (delete(db.scheduledWorkoutExerciseTable)
        ..where((se) => se.scheduledWorkoutId.equals(session.id))).go();
      await (delete(db.scheduledWorkoutTable)
        ..where((sw) => sw.id.equals(session.id))).go();
    }
  }

  // Remove a workout from a plan (delete the relationship, not the workout)
  Future<bool> removeWorkoutFromPlan(int planId, int workoutId) async {
    final rowsDeleted =
        await (delete(workoutPlanWorkoutTable)..where(
          (link) =>
              link.planId.equals(planId) & link.workoutId.equals(workoutId),
        )).go();

    return rowsDeleted > 0;
  }

  // ── Sync helpers ─────────────────────────────────────────────────────────────

  Future<List<WorkoutPlanTableData>> getUnsyncedPlans() =>
      (select(workoutPlanTable)
        ..where((p) => p.syncStatus.isNotValue(1))).get();

  Future<void> markPlanSynced(int localId, String serverId) =>
      (update(workoutPlanTable)..where((p) => p.id.equals(localId))).write(
        WorkoutPlanTableCompanion(
          syncStatus: const Value(1),
          serverId: Value(serverId),
        ),
      );

  Future<void> markPlanPendingUpdate(int id) => (update(workoutPlanTable)
    ..where(
      (p) => p.id.equals(id),
    )).write(const WorkoutPlanTableCompanion(syncStatus: Value(2)));

  Future<void> markPlanPendingDelete(int id) => (update(workoutPlanTable)
    ..where(
      (p) => p.id.equals(id),
    )).write(const WorkoutPlanTableCompanion(syncStatus: Value(3)));

  Future<List<WorkoutPlanWorkoutTableData>> getPlanWorkoutsForPlan(
    int planId,
  ) =>
      (select(workoutPlanWorkoutTable)
        ..where((pw) => pw.planId.equals(planId))).get();

  Future<List<WorkoutPlanWorkoutTableData>> getUnsyncedPlanWorkouts() =>
      (select(workoutPlanWorkoutTable)
        ..where((pw) => pw.syncStatus.isNotValue(1))).get();

  Future<WorkoutPlanTableData?> getPlanByServerId(String serverId) =>
      (select(workoutPlanTable)
            ..where((p) => p.serverId.equals(serverId))
            ..limit(1))
          .getSingleOrNull();
}
