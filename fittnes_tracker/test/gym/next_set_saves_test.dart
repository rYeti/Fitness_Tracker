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

/// Reps typed just before "Next set" reached the server empty from a browser:
/// the plain next-set step saved nothing itself, and switched the one pair of
/// inputs to the next set's controllers while the reps field still had focus,
/// leaving the typed text to an 800 ms debounce. Every other way out of a set
/// saved first. docs/test-phone-findings-2026-10.md §8.2.
///
/// The browser's half — text still in the input when the controller changes —
/// can't happen on the VM, where `enterText` writes the controller at once;
/// `e2e/tests/test-phone-findings.spec.ts` check 6 is what sees that. This
/// pins the rule that fixes it: leaving a set saves it now, well inside the
/// debounce, with whatever was typed.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<ScheduledWorkoutWithDetails> givenAWorkoutOfTwoSets() async {
    final exerciseId = await db
        .into(db.exerciseTable)
        .insert(
          ExerciseTableCompanion.insert(
            name: 'Back Squat',
            type: 0,
            targetMuscleGroups: '[]',
          ),
        );
    final workoutId = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: 'Legs', difficulty: 1));
    final weId = await db
        .into(db.workoutExerciseTable)
        .insert(
          WorkoutExerciseTableCompanion.insert(
            workoutId: workoutId,
            exerciseId: exerciseId,
            orderPosition: 0,
          ),
        );
    for (final n in [1, 2]) {
      await db
          .into(db.workoutSetTemplateTable)
          .insert(
            WorkoutSetTemplateTableCompanion.insert(
              workoutExerciseId: weId,
              setNumber: n,
              targetReps: '8',
              orderPosition: n - 1,
            ),
          );
    }
    final scheduledId = await db
        .into(db.scheduledWorkoutTable)
        .insert(
          ScheduledWorkoutTableCompanion.insert(
            workoutId: workoutId,
            scheduledDate: DateTime(2026, 10, 5),
          ),
        );
    return ScheduledWorkoutWithDetails(
      scheduled:
          await (db.select(db.scheduledWorkoutTable)
            ..where((t) => t.id.equals(scheduledId))).getSingle(),
      workout:
          await (db.select(db.workoutTable)
            ..where((t) => t.id.equals(workoutId))).getSingle(),
    );
  }

  testWidgets('reps typed just before "Next set" are saved at once', (
    tester,
  ) async {
    final scheduled = (await tester.runAsync(givenAWorkoutOfTwoSets))!;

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
          home: ActiveWorkoutScreen(
            scheduledWorkout: scheduled,
            scheduledDate: DateTime(2026, 10, 5),
          ),
        ),
      ),
    );
    // The screen loads from the database, which runs outside fake time.
    for (var i = 0; i < 20 && find.text('Next Set').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(find.text('Next Set'), findsOneWidget);

    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), '82.5');
    await tester.enterText(inputs.at(1), '8');
    await tester.tap(find.text('Next Set'));
    // Well inside the 800 ms debounce: only a save made on leaving the set
    // can have stored anything by now.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    final sets =
        (await tester.runAsync(() => db.select(db.workoutSetTable).get()))!;
    expect(sets, hasLength(1));
    expect(sets.single.setNumber, 1);
    expect(sets.single.reps, 8);
    expect(sets.single.weight, 82.5);

    // Let the debounce the typing scheduled run out before the test ends.
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
