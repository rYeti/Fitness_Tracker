import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';

/// A user who skipped the questionnaire was shown a starting weight of 90 kg
/// and a goal of 80 the app had made up, so their first real weigh-in of
/// 68.4 kg read as 21.6 kg lost and the goal 100% reached.
/// docs/weight-goal-defaults.md.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('one weigh-in and no goal is a weight, not progress', () async {
    final goals = UserGoalsProvider(db);
    await goals.weightRepo.addWeightRecord(
      date: DateTime(2026, 10, 20),
      weight: 68.4,
    );
    await goals.reload();

    expect(goals.currentWeight, 68.4);
    expect(goals.startingWeight, isNull);
    expect(goals.goalWeight, isNull);
    expect(goals.getWeightProgress(), isNull);
    expect(await goals.getProjectedCompletionDate(), isNull);
  });

  test('nothing logged is no weight at all', () async {
    final goals = UserGoalsProvider(db);
    await goals.reload();
    expect(goals.currentWeight, isNull);
  });

}
