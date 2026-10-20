import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// Client Detail's plan card says what the roster's row says: the end comes from
/// the same server rule, so the two cannot disagree about when a plan runs out.
void main() {
  DateTime inDays(int days) {
    final now = DateTime.now();
    return DateTime.utc(now.year, now.month, now.day + days);
  }

  Future<void> pump(WidgetTester tester, {required WorkoutPlanSummary plan, DateTime? endsOn}) async {
    tester.view.physicalSize = const Size(412, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ClientDetailScreen(
          clientId: 'c1',
          clientName: 'Maya Chen',
          repository: FakeTrainerConsoleRepository(
            workoutSummary: ClientWorkoutSummary(
              currentPlan: plan,
              activePlanEndsOn: endsOn,
              attendance: const [],
              strengthProgression: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  WorkoutPlanSummary plan({bool trainer = true, bool free = false}) => WorkoutPlanSummary(
    id: 'p1',
    name: 'Block 1',
    isActive: true,
    startDate: inDays(-20),
    isFreeChoice: free,
    durationDays: free ? null : 84,
    assignedByTrainer: trainer,
  );

  testWidgets('a trainer Cycle running out says so on the plan card', (tester) async {
    await pump(tester, plan: plan(), endsOn: inDays(4));

    expect(find.text('Plan ends in 4 days'), findsOneWidget);
  });

  testWidgets('and reads "ended" once it is over', (tester) async {
    await pump(tester, plan: plan(), endsOn: inDays(-3));

    expect(find.text('Plan ended'), findsOneWidget);
  });

  testWidgets('a plan with a month left, Free choice, or the client\'s own says nothing', (tester) async {
    for (final (p, endsOn) in [
      (plan(), inDays(30)),
      (plan(free: true), inDays(2)),
      (plan(trainer: false), inDays(2)),
    ]) {
      await pump(tester, plan: p, endsOn: endsOn);
      expect(find.textContaining('Plan end'), findsNothing);
    }
  });
}
