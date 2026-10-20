import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/own_plan_run_out_banner.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The Gym tab's banner for the user's own Cycle. The plan comes from the database, so these
/// run against a real one: what is on the calendar decides what the banner says.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() async {
    await db.close();
  });

  DateTime inDays(int days) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + days);
  }

  /// An own Cycle of one workout, with a session every day from [startedDaysAgo] days ago
  /// until [endsInDays] days from now.
  Future<int> ownCycle({required int endsInDays, bool trainer = false, bool free = false, int startedDaysAgo = 20}) async {
    final start = inDays(-startedDaysAgo);
    final id = await db.into(db.workoutPlanTable).insert(
      WorkoutPlanTableCompanion.insert(
        name: 'Summer block',
        startDate: start,
        cyclePatternJson: '["Push"]',
        isActive: const Value(true),
        isFreeChoice: Value(free),
        assignedByTrainer: Value(trainer),
        durationDays: Value(startedDaysAgo + endsInDays + 1),
        syncStatus: const Value(1),
      ),
    );
    final workout = await db.into(db.workoutTable).insert(WorkoutTableCompanion.insert(name: 'Push', difficulty: 1));
    await db.into(db.workoutPlanWorkoutTable).insert(WorkoutPlanWorkoutTableCompanion.insert(planId: id, workoutId: workout));
    for (var i = -startedDaysAgo; i <= endsInDays; i++) {
      await db.into(db.scheduledWorkoutTable).insert(
        ScheduledWorkoutTableCompanion.insert(workoutId: workout, scheduledDate: inDays(i), workoutPlanId: Value(id), syncStatus: const Value(1)),
      );
    }
    return id;
  }

  Future<void> pump(WidgetTester tester, {bool premium = false}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(value: AccessProvider.withState(isPremium: premium)),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: OwnPlanRunOutBanner()),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Takes the banner down and lets the stream's close-up timer run. Drift cancels a
  /// query stream with a zero-length timer, which a widget test counts as pending work if
  /// the tree is only torn down after the test.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('says how long is left, in the words of the user\'s own plan', (tester) async {
    await ownCycle(endsInDays: 3);

    await pump(tester);

    expect(find.text('Your plan ends in 3 days'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Extend'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('says "ended" once the last session is behind us', (tester) async {
    await ownCycle(endsInDays: -2);

    await pump(tester);

    expect(find.text('Your plan has ended'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('says nothing with a month left, for a trainer\'s plan, or for Free choice', (tester) async {
    for (final plan in [
      () => ownCycle(endsInDays: 30),
      () => ownCycle(endsInDays: 2, trainer: true),
      () => ownCycle(endsInDays: 2, free: true),
    ]) {
      await plan();
      await pump(tester);
      expect(find.textContaining('Your plan'), findsNothing);
      await unmount(tester);
      await db.customStatement('DELETE FROM scheduled_workout_table');
      await db.customStatement('DELETE FROM workout_plan_workout_table');
      await db.customStatement('DELETE FROM workout_plan_table');
      await db.customStatement('DELETE FROM workout_table');
    }
  });

  testWidgets('Extend lays the weeks the user picks and the banner clears', (tester) async {
    final id = await ownCycle(endsInDays: 3);
    await pump(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Extend'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 weeks'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Extend'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    final sessions = await (db.select(db.scheduledWorkoutTable)..where((s) => s.workoutPlanId.equals(id))).get();
    final last = sessions.map((s) => s.scheduledDate).reduce((a, b) => a.isAfter(b) ? a : b);
    expect(last, inDays(3 + 56));
    expect(find.text('Your plan ends in 3 days'), findsNothing);
    expect(find.text('Plan extended by 8 weeks'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a free user sees the longest lengths locked, a Premium user does not', (tester) async {
    await ownCycle(endsInDays: 3);
    await pump(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Extend'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock), findsNWidgets(2));
    // Extending itself is free: the button is there and enabled.
    expect(find.widgetWithText(FilledButton, 'Extend'), findsOneWidget);

    await unmount(tester);
    await pump(tester, premium: true);
    await tester.tap(find.widgetWithText(TextButton, 'Extend'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock), findsNothing);
    await unmount(tester);
  });
}
