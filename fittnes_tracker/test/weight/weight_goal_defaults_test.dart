import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/weight_tracking/presentation/widgets/weight_progress_card.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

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

  Future<void> pumpCard(
    WidgetTester tester, {
    double? current,
    double? start,
    double? goal,
    double? progress,
  }) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: WeightProgressCard(
          currentWeight: current,
          startingWeight: start,
          goalWeight: goal,
          progress: progress,
        ),
      ),
    ),
  );

  testWidgets('the card says what is missing instead of filling it in', (
    tester,
  ) async {
    await pumpCard(tester);
    expect(find.text('No weight records yet'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await pumpCard(tester, current: 68.4);
    expect(find.text('No goal set yet. Tap edit to add one.'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('Starting'), findsNothing);

    await pumpCard(tester, current: 68.4, start: 70, goal: 65, progress: 0.32);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
