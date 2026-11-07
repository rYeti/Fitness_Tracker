// `show Value`: drift's own `isNull` collides with flutter_test's matcher.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// `ScheduledWorkoutDao.isTrainingDay`: which of a trainer's targets — the
/// training day's or the rest day's — the diary measures a day against. The
/// same rule as the server's `GetTrainingDaysAsync`, which the trainer's
/// console uses for the same day; the cases mirror
/// FitTracker.Api.Tests/TrainerNutritionTargetTests.cs. See
/// docs/trainer-nutrition-targets.md.
void main() {
  late AppDatabase db;
  late int exerciseId;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    exerciseId = await db
        .into(db.exerciseTable)
        .insert(
          ExerciseTableCompanion.insert(
            name: 'Bench Press',
            type: 0,
            targetMuscleGroups: 'Chest',
          ),
        );
  });
  tearDown(() => db.close());

  Future<int> workout(String name, {int exercises = 1, int status = 1}) async {
    final id = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: name, difficulty: 2));
    for (var i = 0; i < exercises; i++) {
      await db
          .into(db.workoutExerciseTable)
          .insert(
            WorkoutExerciseTableCompanion.insert(
              workoutId: id,
              exerciseId: exerciseId,
              orderPosition: i,
              syncStatus: Value(status),
            ),
          );
    }
    return id;
  }

  Future<void> schedule(
    int workoutId,
    DateTime day, {
    int? planId,
    bool skipped = false,
  }) => db
      .into(db.scheduledWorkoutTable)
      .insert(
        ScheduledWorkoutTableCompanion.insert(
          workoutId: workoutId,
          scheduledDate: day,
          workoutPlanId: Value(planId),
          isSkipped: Value(skipped),
        ),
      );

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

  final day = DateTime(2026, 8, 21);

  test('a workout with an exercise makes a training day', () async {
    await schedule(await workout('Push A'), day);

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isTrue);
    expect(
      await db.scheduledWorkoutDao.isTrainingDay(DateTime(2026, 8, 21, 19)),
      isTrue,
    );
    expect(
      await db.scheduledWorkoutDao.isTrainingDay(DateTime(2026, 8, 22)),
      isFalse,
    );
  });

  test('a cycle plan\'s "Rest Day" — a workout with no exercises — is a rest '
      'day', () async {
    await schedule(await workout('Rest Day', exercises: 0), day);

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
  });

  test('a workout whose only exercise is retired is a rest day', () async {
    await schedule(await workout('Old legs', status: 4), day);

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
  });

  test(
    'a date left from a plan the user moved off is not their programme',
    () async {
      await schedule(
        await workout('Push A'),
        day,
        planId: await plan(active: false),
      );

      expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
    },
  );

  test('the active plan\'s day counts, skipped or not', () async {
    final push = await workout('Push A');
    await schedule(push, day, planId: await plan(active: true));
    await schedule(push, DateTime(2026, 8, 22), skipped: true);

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isTrue);
    expect(
      await db.scheduledWorkoutDao.isTrainingDay(DateTime(2026, 8, 22)),
      isTrue,
    );
  });

  test(
    'a plan id with no plan row behind it is not the current programme',
    () async {
      // Foreign keys aren't enforced here, so this can be stored. The server's
      // is ON DELETE SET NULL, and a plan's deletion nulls it here: only a
      // dangling reference is left, which the server's IsActive wouldn't count.
      await schedule(await workout('Push A'), day, planId: 9999);

      expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
    },
  );

  test('a session deleted here and not yet pushed is ignored — the one '
      'difference from the server, which cannot know of it', () async {
    final push = await workout('Push A');
    await schedule(push, day);
    await db.customStatement(
      'UPDATE scheduled_workout_table SET sync_status = 3',
    );

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
  });

  test('trainingSessionIdsOn names only the sessions that make the day a '
      'training day — what the dashboard card picks from (D7)', () async {
    final push = await workout('Push A');
    final rest = await workout('Rest Day', exercises: 0);
    // A completed session whose workout has no exercises on this device (a
    // fresh sign-in after its exercises never synced): done, yet a rest day.
    final emptied = await workout('Full Body A', exercises: 0);
    await schedule(rest, day);
    await schedule(push, day);
    await schedule(emptied, DateTime(2026, 8, 22));
    await db.customStatement(
      'UPDATE scheduled_workout_table SET is_completed = 1 '
      'WHERE workout_id = $emptied',
    );

    final ids = await db.scheduledWorkoutDao.trainingSessionIdsOn(day);
    final sessions = await db.scheduledWorkoutDao.getForDate(day);
    expect(ids, {sessions.singleWhere((s) => s.workoutId == push).id});
    expect(
      await db.scheduledWorkoutDao.trainingSessionIdsOn(DateTime(2026, 8, 22)),
      isEmpty,
    );
  });

  test('trainingDaysIn answers a whole range with one set of days', () async {
    final push = await workout('Push A');
    final rest = await workout('Rest Day', exercises: 0);
    await schedule(push, DateTime(2026, 8, 17));
    await schedule(rest, DateTime(2026, 8, 18));
    await schedule(push, DateTime(2026, 8, 19, 18)); // a time of day
    await schedule(push, DateTime(2026, 8, 25)); // outside the range

    final days = await db.scheduledWorkoutDao.trainingDaysIn(
      DateTime(2026, 8, 17),
      DateTime(2026, 8, 24),
    );

    expect(days, {DateTime(2026, 8, 17), DateTime(2026, 8, 19)});
  });
}
