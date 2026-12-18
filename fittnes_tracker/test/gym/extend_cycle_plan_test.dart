import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/utils/cycle_calendar.dart';

/// Extending a user's own Cycle plan (docs/trainer-plan-schedules.md). The sessions
/// are valid rows whichever way they are laid; what these pin is *which* days get one:
/// the cycle by calendar position, nothing in the past, nothing twice.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  final start = DateTime(2026, 10, 19); // a Monday

  DateTime day(int i) => DateTime(start.year, start.month, start.day + i);

  /// A plan like the create flow makes: Push, rest, Pull, rest, repeating, [weeks]
  /// weeks of it already scheduled, its two workouts linked to it.
  Future<int> ownCycle({int weeks = 2, bool trainer = false, bool free = false, int syncStatus = 1}) async {
    final planId = await db.into(db.workoutPlanTable).insert(
      WorkoutPlanTableCompanion.insert(
        name: 'Block',
        startDate: start,
        cyclePatternJson: '["Push","Rest Day","Pull","Rest Day"]',
        isActive: const Value(true),
        isFreeChoice: Value(free),
        durationDays: Value(weeks * 7),
        assignedByTrainer: Value(trainer),
        syncStatus: Value(syncStatus),
      ),
    );
    final ids = <String, int>{};
    for (final name in ['Push', 'Pull', 'Rest Day']) {
      ids[name] = await db.into(db.workoutTable).insert(
        WorkoutTableCompanion.insert(name: name, difficulty: 1, isTemplate: const Value(true)),
      );
      if (name != 'Rest Day') {
        await db.into(db.workoutPlanWorkoutTable).insert(
          WorkoutPlanWorkoutTableCompanion.insert(planId: planId, workoutId: ids[name]!),
        );
      }
    }
    for (final (:day, :name) in cycleDays(
      anchor: start,
      slots: ['Push', 'Rest Day', 'Pull', 'Rest Day'],
      fromIndex: 0,
      toIndex: weeks * 7,
    )) {
      await db.into(db.scheduledWorkoutTable).insert(
        ScheduledWorkoutTableCompanion.insert(
          workoutId: ids[name]!,
          scheduledDate: day,
          workoutPlanId: Value(planId),
          syncStatus: const Value(1),
        ),
      );
    }
    return planId;
  }

  Future<List<ScheduledWorkoutTableData>> sessions(int planId) =>
      (db.select(db.scheduledWorkoutTable)
            ..where((s) => s.workoutPlanId.equals(planId))
            ..orderBy([(s) => OrderingTerm.asc(s.scheduledDate)]))
          .get();

  Future<String> workoutName(int id) async =>
      (await (db.select(db.workoutTable)..where((w) => w.id.equals(id))).getSingle()).name;

  test('the cycle carries on where the calendar says, not after the last session', () async {
    final planId = await ownCycle(weeks: 2);
    // The user moved Monday week 2's Push to the Tuesday after it.
    final before = await sessions(planId);
    await (db.update(db.scheduledWorkoutTable)..where((s) => s.id.equals(before[7].id)))
        .write(ScheduledWorkoutTableCompanion(scheduledDate: Value(day(8))));

    final added = await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(10));

    expect(added, 7);
    final extension = (await sessions(planId)).where((s) => !s.scheduledDate.isBefore(day(14))).toList();
    // Day 14 of a four-day cycle is slot 14 % 4 = 2: the cycle carries on from where the
    // calendar is, it does not start over at Push because the plan was extended.
    expect([for (final s in extension) await workoutName(s.workoutId)],
        ['Pull', 'Rest Day', 'Push', 'Rest Day', 'Pull', 'Rest Day', 'Push']);
    expect([for (final s in extension) s.scheduledDate], [for (var i = 14; i < 21; i++) day(i)]);
    expect((await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle()).durationDays, 21);
  });

  test('a plan that ran out is extended from today, with nothing laid in the past', () async {
    final planId = await ownCycle(weeks: 2);
    final today = day(40);

    await db.workoutPlanDao.extendCyclePlan(planId, 2, now: today);

    final extension = (await sessions(planId)).where((s) => !s.scheduledDate.isBefore(day(14))).toList();
    expect(extension.first.scheduledDate, day(40));
    expect(extension.length, 14);
    expect((await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle()).durationDays, 54);
  });

  test('a day that already holds a session of the plan gets no second one', () async {
    final planId = await ownCycle(weeks: 2);
    final pull = (await (db.select(db.workoutTable)..where((w) => w.name.equals('Pull'))).getSingle()).id;
    await db.into(db.scheduledWorkoutTable).insert(
      ScheduledWorkoutTableCompanion.insert(
        workoutId: pull,
        scheduledDate: day(16),
        workoutPlanId: Value(planId),
        syncStatus: const Value(1),
      ),
    );

    final added = await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(10));

    expect(added, 6);
    expect((await sessions(planId)).where((s) => s.scheduledDate == day(16)), hasLength(1));
  });

  test('every extended day is a local midnight, across a clock change', () async {
    final planId = await ownCycle(weeks: 1);

    await db.workoutPlanDao.extendCyclePlan(planId, 12, now: day(3));

    for (final s in await sessions(planId)) {
      expect([s.scheduledDate.hour, s.scheduledDate.minute], [0, 0], reason: '${s.scheduledDate}');
    }
  });

  test('it marks the plan and the new sessions to be sent', () async {
    final planId = await ownCycle(weeks: 2);

    await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(10));

    final plan = await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle();
    expect(SyncStatus.fromDb(plan.syncStatus), SyncStatus.pendingUpdate);
    final added = (await sessions(planId)).where((s) => !s.scheduledDate.isBefore(day(14)));
    expect(added.every((s) => SyncStatus.fromDb(s.syncStatus) == SyncStatus.pending), isTrue);
  });

  test('a trainer\'s plan, or one with no list of names, is not extended here', () async {
    final planId = await ownCycle(weeks: 2, trainer: true);
    await (db.update(db.workoutPlanTable)..where((p) => p.id.equals(planId)))
        .write(const WorkoutPlanTableCompanion(cyclePatternJson: Value('["8b7c4c3e-0000-4000-8000-000000000001",null]')));

    expect(await db.workoutPlanDao.extendCyclePlan(planId, 4, now: day(10)), 0);
  });

  group('going back from Free choice to the cycle', () {
    Future<int> workoutId(String name) async =>
        (await (db.select(db.workoutTable)..where((w) => w.name.equals(name))).getSingle()).id;

    /// The user switched [planId] to Free choice on [on]: the switch keeps that day's
    /// session and takes the untrained ones after it away.
    Future<void> freeChoiceFrom(int planId, int on) async {
      await db.workoutPlanDao.removeUntrainedSessions(planId, from: day(on + 1));
      await (db.update(db.workoutPlanTable)..where((p) => p.id.equals(planId)))
          .write(const WorkoutPlanTableCompanion(isFreeChoice: Value(true)));
    }

    Future<void> picked(int planId, String name, int on, {bool done = true}) async {
      await db.into(db.scheduledWorkoutTable).insert(
        ScheduledWorkoutTableCompanion.insert(
          workoutId: await workoutId(name),
          scheduledDate: day(on),
          workoutPlanId: Value(planId),
          isCompleted: Value(done),
        ),
      );
    }

    Future<List<String>> namesFrom(int planId, int from) async => [
      for (final s in (await sessions(planId)).where((s) => !s.scheduledDate.isBefore(day(from))))
        await workoutName(s.workoutId),
    ];

    test('the cycle carries on after the last workout, counting the rest days already taken', () async {
      final planId = await ownCycle(weeks: 4);
      await freeChoiceFrom(planId, 3);
      await picked(planId, 'Push', 6);

      final next = await db.workoutPlanDao.cycleResumePreview(planId, now: day(9));
      await db.workoutPlanDao.resumeCyclePlan(planId, 1, now: day(9));

      // Push, then two days off: the cycle's rest day after Push is already taken.
      expect(next, (day: day(9), name: 'Pull'));
      expect(await namesFrom(planId, 9), ['Pull', 'Rest Day', 'Push', 'Rest Day', 'Pull', 'Rest Day', 'Push']);
      final plan = await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle();
      expect(plan.isFreeChoice, isFalse);

      // The plan's first day moved with it, so Extend carries on in the same step.
      await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(10));
      expect((await namesFrom(planId, 16)).take(2), ['Rest Day', 'Pull']);
    });

    test('today\'s workout counts even before it is done, and keeps its day', () async {
      final planId = await ownCycle(weeks: 4);
      await freeChoiceFrom(planId, 3);
      await picked(planId, 'Push', 4);
      await picked(planId, 'Pull', 6, done: false);

      await db.workoutPlanDao.resumeCyclePlan(planId, 1, now: day(6));

      expect(await namesFrom(planId, 6), ['Pull', 'Rest Day', 'Push', 'Rest Day', 'Pull', 'Rest Day', 'Push', 'Rest Day']);
    });

    test('with no workout done in the plan, the cycle starts at its first slot', () async {
      final planId = await ownCycle(weeks: 4);
      await freeChoiceFrom(planId, -1);

      await db.workoutPlanDao.resumeCyclePlan(planId, 1, now: day(5));

      expect((await namesFrom(planId, 5)).take(3), ['Push', 'Rest Day', 'Pull']);
    });

    test('a plan made as Free choice has no cycle to go back to', () async {
      final planId = await ownCycle(weeks: 0, free: true);
      await (db.update(db.workoutPlanTable)..where((p) => p.id.equals(planId)))
          .write(const WorkoutPlanTableCompanion(cyclePatternJson: Value('[]')));

      expect(await db.workoutPlanDao.cycleResumePreview(planId, now: day(5)), isNull);
      expect(await db.workoutPlanDao.resumeCyclePlan(planId, 4, now: day(5)), 0);
      final plan = await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle();
      expect(plan.isFreeChoice, isTrue);
    });
  });

  group('editing the cycle of your own plan', () {
    Future<List<(DateTime, String)>> laidFrom(int planId, int from) async => [
      for (final s in (await sessions(planId)).where((s) => !s.scheduledDate.isBefore(day(from))))
        (s.scheduledDate, await workoutName(s.workoutId)),
    ];

    test('a new cycle replaces the untrained days from Day 1, and Extend carries on its rhythm', () async {
      final planId = await ownCycle(weeks: 2);
      final before = await sessions(planId);
      // Day 8's Push was already done; nothing may take it away.
      await (db.update(db.scheduledWorkoutTable)..where((s) => s.id.equals(before[8].id)))
          .write(const ScheduledWorkoutTableCompanion(isCompleted: Value(true)));

      // Today (day 5) holds a session, so Day 1 is tomorrow.
      await db.workoutPlanDao.setOwnCycle(planId, ['Pull', 'Push', 'Rest Day'], 7, now: day(5));

      final after = await sessions(planId);
      expect([for (final s in after.take(7)) s.id], [for (final s in before.take(7)) s.id],
          reason: 'the past, today and a day that already had the wanted workout keep their rows');
      expect(await laidFrom(planId, 6), [
        (day(6), 'Pull'), (day(7), 'Push'), (day(8), 'Push'), // the done Push stays, no rest laid beside it
        (day(9), 'Pull'), (day(10), 'Push'), (day(11), 'Rest Day'), (day(12), 'Pull'),
      ]);
      final plan = await (db.select(db.workoutPlanTable)..where((p) => p.id.equals(planId))).getSingle();
      expect((plan.startDate, plan.durationDays, plan.cyclePatternJson), (day(6), 7, '["Pull","Push","Rest Day"]'));

      // The anchor moved with the pattern, so Extend continues the new rhythm.
      await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(6));
      expect([for (final (_, name) in await laidFrom(planId, 13)) name],
          ['Push', 'Rest Day', 'Pull', 'Push', 'Rest Day', 'Pull', 'Push']);
    });

    test('saving a running cycle as the editor opens it changes no session', () async {
      final planId = await ownCycle(weeks: 2);
      final before = await sessions(planId);

      final draft = await db.workoutPlanDao.cycleDraft(planId, now: day(5));
      await db.workoutPlanDao.setOwnCycle(planId, draft!.slots, draft.days, now: day(5));

      // Day 6 is slot 2 of the old cycle, so the editor's Day 1 is Pull.
      expect(draft.slots, ['Pull', 'Rest Day', 'Push', 'Rest Day']);
      expect([for (final s in await sessions(planId)) (s.id, s.scheduledDate, s.workoutId)],
          [for (final s in before) (s.id, s.scheduledDate, s.workoutId)]);
    });
  });

  group('the plan that can run out', () {
    test('is the user\'s own active Cycle, with the day of its last session', () async {
      final planId = await ownCycle(weeks: 2);

      final end = await db.workoutPlanDao.ownCyclePlanEnd();

      expect(end!.planId, planId);
      expect(end.lastDay, day(13));
    });

    test('is none for a trainer\'s plan, a Free-choice plan, or none at all', () async {
      expect(await db.workoutPlanDao.ownCyclePlanEnd(), isNull);
      await ownCycle(trainer: true);
      expect(await db.workoutPlanDao.ownCyclePlanEnd(), isNull);
    });

    test('ignores a session that is being deleted', () async {
      final planId = await ownCycle(weeks: 1);
      final last = (await sessions(planId)).last;
      await db.customStatement('UPDATE scheduled_workout_table SET sync_status = 3 WHERE id = ${last.id}');

      expect((await db.workoutPlanDao.ownCyclePlanEnd())!.lastDay, day(5));
    });

    test('moves when the plan is extended', () async {
      final planId = await ownCycle(weeks: 1);
      final updates = db.workoutPlanDao.watchOwnCyclePlanEnd().map((e) => e?.lastDay);

      final expectation = expectLater(updates, emitsThrough(day(13)));
      await db.workoutPlanDao.extendCyclePlan(planId, 1, now: day(0));
      await expectation;
    });
  });
}
