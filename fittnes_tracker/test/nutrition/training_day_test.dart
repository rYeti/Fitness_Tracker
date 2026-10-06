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

  test('a date left from a plan the user moved off is not their programme', () async {
    await schedule(
      await workout('Push A'),
      day,
      planId: await plan(active: false),
    );

    expect(await db.scheduledWorkoutDao.isTrainingDay(day), isFalse);
  });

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
}
