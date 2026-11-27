// `show Value`: drift's own `isNull` collides with flutter_test's matcher.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// Which sessions the Gym tab's calendar and day list show (issue #153): a
/// session the user trained stays where they look for it after its plan is
/// deleted or left. See docs/gym-tab-and-plan-limit-fixes.md.
void main() {
  late AppDatabase db;
  late int workoutId;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    workoutId = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: 'Lower 2', difficulty: 2));
  });
  tearDown(() => db.close());

  Future<int> plan({required bool active}) => db
      .into(db.workoutPlanTable)
      .insert(
        WorkoutPlanTableCompanion.insert(
          name: active ? 'Block 2' : 'Block 1',
          startDate: DateTime(2026, 8, 1),
          cyclePatternJson: '[]',
          isActive: Value(active),
        ),
      );

  Future<int> session(DateTime day, {int? planId, bool completed = false}) => db
      .into(db.scheduledWorkoutTable)
      .insert(
        ScheduledWorkoutTableCompanion.insert(
          workoutId: workoutId,
          scheduledDate: day,
          workoutPlanId: Value(planId),
          isCompleted: Value(completed),
        ),
      );

  final day = DateTime(2026, 8, 21);

  Future<List<int>> dayList() async =>
      (await db.scheduledWorkoutDao.watchScheduledWithDetailsForDate(day).first)
          .map((s) => s.scheduled.id)
          .toList();

  Future<bool> onCalendar() async => (await db.scheduledWorkoutDao
      .getWorkoutColorSummariesForMonth(day)).containsKey(day);

  test('a logged session stays listed after its plan is deleted', () async {
    await plan(active: true);
    final old = await plan(active: false);
    final done = await session(day, planId: old, completed: true);
    await session(day, planId: old);

    // Deleted here, the push still to come: the kept session points at a plan
    // marked for deletion.
    await db.workoutPlanDao.deletePlanKeepingHistory(old);
    expect(await dayList(), [done]);
    expect(await onCalendar(), isTrue);

    // After the push: the plan row is gone and the session is detached.
    await db.workoutPlanDao.deleteWorkoutPlan(old);
    expect(await dayList(), [done]);
    expect(await onCalendar(), isTrue);
  });

  test('switching to free choice takes only untrained sessions from the day on', () async {
    // docs/codebase-architecture-review-2026-10.md §15.3: the switch used to
    // delete every future session, a started-then-postponed one with its sets.
    final planId = await plan(active: true);
    final tomorrow = DateTime(2026, 8, 22);
    final today = await session(day, planId: planId);
    final untrained = await session(tomorrow, planId: planId);
    final postponed = await session(tomorrow, planId: planId);

    // Foreign keys are not enforced on the device; the slot id is never read.
    Future<int> slot(int sessionId) => db
        .into(db.scheduledWorkoutExerciseTable)
        .insert(
          ScheduledWorkoutExerciseTableCompanion.insert(
            scheduledWorkoutId: sessionId,
            workoutExerciseId: 1,
          ),
        );
    await slot(untrained);
    final loggedSlot = await slot(postponed);
    await db
        .into(db.workoutSetTable)
        .insert(
          WorkoutSetTableCompanion.insert(
            scheduledWorkoutExerciseId: loggedSlot,
            setNumber: 1,
          ),
        );

    await db.workoutPlanDao.removeUntrainedSessions(planId, from: tomorrow);

    final sessions = await db.select(db.scheduledWorkoutTable).get();
    expect(sessions.map((s) => s.id), unorderedEquals([today, postponed]));
    final slots = await db.select(db.scheduledWorkoutExerciseTable).get();
    expect(slots.map((s) => s.scheduledWorkoutId), [postponed]);
    expect(await db.select(db.workoutSetTable).get(), hasLength(1));
  });

  test('a logged session of a plan the user left stays listed', () async {
    await plan(active: true);
    final left = await plan(active: false);
    final done = await session(day, planId: left, completed: true);

    expect(await dayList(), [done]);
    expect(await onCalendar(), isTrue);
  });

  test('an untrained session of a plan the user left stays hidden', () async {
    await plan(active: true);
    await session(day, planId: await plan(active: false));

    expect(await dayList(), isEmpty);
    expect(await onCalendar(), isFalse);
  });

  test("the active plan's sessions are listed, trained or not", () async {
    final planned = await session(day, planId: await plan(active: true));

    expect(await dayList(), [planned]);
    expect(await onCalendar(), isTrue);
  });

  test('with no active plan every session is listed, as before', () async {
    final planned = await session(day, planId: await plan(active: false));

    expect(await dayList(), [planned]);
    expect(await onCalendar(), isTrue);
  });

  test('logging a set refreshes the day list it now decides', () async {
    await plan(active: true);
    final left = await session(day, planId: await plan(active: false));
    final lists = db.scheduledWorkoutDao
        .watchScheduledWithDetailsForDate(day)
        .map((l) => l.map((s) => s.scheduled.id).toList());
    final seen = expectLater(lists, emitsInOrder([isEmpty, [left]]));

    await Future<void>.delayed(const Duration(milliseconds: 300));
    // Foreign keys are not enforced on the device; the slot id is never read.
    final slot = await db
        .into(db.scheduledWorkoutExerciseTable)
        .insert(
          ScheduledWorkoutExerciseTableCompanion.insert(
            scheduledWorkoutId: left,
            workoutExerciseId: 1,
          ),
        );
    await db
        .into(db.workoutSetTable)
        .insert(
          WorkoutSetTableCompanion.insert(
            scheduledWorkoutExerciseId: slot,
            setNumber: 1,
          ),
        );
    await seen;
  });

  test('a session marked deleted is not listed', () async {
    final gone = await session(day, planId: await plan(active: true));
    await (db.update(db.scheduledWorkoutTable)
          ..where((t) => t.id.equals(gone)))
        .write(const ScheduledWorkoutTableCompanion(syncStatus: Value(3)));

    expect(await dayList(), isEmpty);
    expect(await onCalendar(), isFalse);
  });

  test('a rest day is a workout with no live exercise, never a name', () async {
    Future<int> workout(String name, {required int exerciseStatus}) async {
      final id = await db
          .into(db.workoutTable)
          .insert(WorkoutTableCompanion.insert(name: name, difficulty: 2));
      await db
          .into(db.workoutExerciseTable)
          .insert(
            WorkoutExerciseTableCompanion.insert(
              workoutId: id,
              exerciseId: 1,
              orderPosition: 0,
              syncStatus: Value(exerciseStatus),
            ),
          );
      return id;
    }

    final named = await db
        .into(db.scheduledWorkoutTable)
        .insert(
          ScheduledWorkoutTableCompanion.insert(
            workoutId: await workout('Rest Day', exerciseStatus: 1),
            scheduledDate: day,
          ),
        );
    // Its only exercise is retired.
    final recovery = await db
        .into(db.scheduledWorkoutTable)
        .insert(
          ScheduledWorkoutTableCompanion.insert(
            workoutId: await workout('Recovery', exerciseStatus: 4),
            scheduledDate: day,
          ),
        );
    final empty = await session(day);

    final listed = await db.scheduledWorkoutDao
        .watchScheduledWithDetailsForDate(day)
        .first;
    expect(
      {for (final s in listed) s.scheduled.id: s.hasLiveExercise},
      {named: true, recovery: false, empty: false},
    );
  });
}
