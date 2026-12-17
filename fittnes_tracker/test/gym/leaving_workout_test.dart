import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/workouts/active_workout_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'active_workout_harness.dart';

/// Leaving an active workout (#248): Back with the keyboard up only closes
/// the keyboard; Back without it saves what was typed and leaves the workout,
/// and only the workout; and the workout reopens where this session was left,
/// never where another session was.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  /// The Gym list, with the workout opened on top of it.
  Future<void> openFromGymList(
    WidgetTester tester,
    ScheduledWorkoutWithDetails scheduled,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider(create: (_) => AccessProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider(db)),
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
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed:
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder:
                                (_) => ActiveWorkoutScreen(
                                  scheduledWorkout: scheduled,
                                  scheduledDate: DateTime(2026, 10, 5),
                                ),
                          ),
                        ),
                    child: const Text('Gym list'),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Gym list'));
    for (var i = 0; i < 20 && find.text('Next Set').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(find.text('Next Set'), findsOneWidget);
  }

  /// Lets saves (which run outside fake time) and route transitions finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
  }

  testWidgets('Back with the keyboard up closes it and stays', (tester) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    await openFromGymList(tester, scheduled);

    await tester.enterText(find.byType(TextField).at(1), '8');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();

    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.pumpAndSettle();

    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Gym list'), findsNothing);
    expect(find.text('Next Set'), findsOneWidget);
    expect(find.text('8'), findsWidgets);

    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  });

  testWidgets('Back saves the focused field and leaves only the workout, '
      'however often it is pressed', (tester) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    await openFromGymList(tester, scheduled);

    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), '60');
    await tester.enterText(inputs.at(1), '8');
    // Twice before the first save has finished.
    await tester.binding.handlePopRoute();
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.pumpAndSettle();

    expect(find.text('Gym list'), findsOneWidget);
    final sets =
        (await tester.runAsync(() => db.select(db.workoutSetTable).get()))!;
    expect(sets.map((s) => (s.weight, s.reps)), [(60.0, 8)]);
  });

  testWidgets('a workout reopens at its own position, never another\'s', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkout(db, sets: 3)))!;
    final thisSession = {
      'active_workout_scheduled_id': scheduled.scheduled.id,
      'active_workout_scheduled_date': DateTime(2026, 10, 5).toIso8601String(),
    };
    const atSetTwo = {
      'active_workout_exercise_index': 0,
      'active_workout_set_index': 1,
    };

    // Left at set 2 of another session: this one starts at set 1.
    SharedPreferences.setMockInitialValues({
      'rest_timer_enabled': false,
      'active_workout_scheduled_id': scheduled.scheduled.id + 1,
      'active_workout_scheduled_date': DateTime(2026, 10, 5).toIso8601String(),
      ...atSetTwo,
    });
    await pumpActiveWorkout(tester, db, scheduled);
    expect(find.text('Step 1 of 3'), findsOneWidget);

    // Left at set 2 of this session: it resumes there.
    await tester.pumpWidget(const SizedBox());
    SharedPreferences.setMockInitialValues({
      'rest_timer_enabled': false,
      ...thisSession,
      ...atSetTwo,
    });
    await pumpActiveWorkout(tester, db, scheduled);
    expect(find.text('Step 2 of 3'), findsOneWidget);
  });
}
