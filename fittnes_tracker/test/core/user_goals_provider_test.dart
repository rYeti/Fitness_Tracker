import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';

/// What the provider shows once the row it was reading is gone, and when it
/// asks the database about training days. See docs/trainer-nutrition-targets.md.
void main() {
  late _Counter counter;
  late AppDatabase db;

  setUp(() {
    counter = _Counter();
    db = AppDatabase.test(NativeDatabase.memory().interceptWith(counter));
  });
  tearDown(() => db.close());

  const everyDay = NutritionTargets(trainingDay: DayTargets(calories: 2600));
  const withRestDay = NutritionTargets(
    trainingDay: DayTargets(calories: 2800, proteinG: 180),
    restDay: DayTargets(calories: 2200),
  );

  Future<void> storeSettings({
    int goal = 2100,
    String name = 'Jonas',
    NutritionTargets? targets,
  }) async {
    await db.customStatement('DELETE FROM user_settings');
    await db
        .into(db.userSettings)
        .insert(
          UserSettingsCompanion.insert(
            dailyCalorieGoal: Value(goal),
            name: Value(name),
            trainerTargetsJson: Value(targets?.encode()),
          ),
        );
  }

  test('signing out leaves the next account none of the last one\'s targets, '
      'goal or name', () async {
    await storeSettings(targets: withRestDay);
    final goals = UserGoalsProvider(db);
    await goals.reload();
    expect(goals.targetsSetByTrainer, isTrue);
    expect(goals.calorieGoal, 2100);
    expect(goals.name, 'Jonas');

    // What sign-out does, then what it awaits.
    await db.clearAllUserData();
    await goals.reload();

    expect(goals.trainerTargets, isNull);
    expect(goals.targetsSetByTrainer, isFalse);
    expect(goals.calorieGoal, 2000);
    expect(goals.name, '');
  });

  test('the day kind is looked up only when rest days have their own '
      'targets', () async {
    final goals = UserGoalsProvider(db);

    // No targets: true, without a query.
    expect(await goals.isTrainingDay(DateTime(2026, 8, 21)), isTrue);

    await storeSettings(targets: everyDay);
    await goals.reload();
    // Every day the same: still true, still without a query.
    expect(await goals.isTrainingDay(DateTime(2026, 8, 21)), isTrue);
    expect(counter.trainingDayQueries, 0);

    await storeSettings(targets: withRestDay);
    await goals.reload();
    // Separate rest-day targets and nothing scheduled: a rest day, asked.
    expect(await goals.isTrainingDay(DateTime(2026, 8, 21)), isFalse);
    expect(counter.trainingDayQueries, 1);
  });
}

/// Counts the statements `ScheduledWorkoutDao.isTrainingDay` runs.
class _Counter extends QueryInterceptor {
  int trainingDayQueries = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    // The text of ScheduledWorkoutDao._trainingSessions' select: change it
    // there and here together, or this counts nothing and fails.
    if (statement.contains('SELECT sw.id, sw.scheduled_date')) {
      trainingDayQueries++;
    }
    return super.runSelect(executor, statement, args);
  }
}
