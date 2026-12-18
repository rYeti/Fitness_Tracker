import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/workouts/active_workout_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// One exercise (Back Squat) with two planned sets, scheduled for a day.
Future<ScheduledWorkoutWithDetails> givenAWorkoutOfTwoSets(AppDatabase db) =>
    givenAWorkout(db, sets: 2);

/// One exercise (Back Squat) with [sets] planned sets of 8 reps, at
/// [targetWeight] kg if given, scheduled for a day.
Future<ScheduledWorkoutWithDetails> givenAWorkout(
  AppDatabase db, {
  required int sets,
  double? targetWeight,
}) async {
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
  for (var n = 1; n <= sets; n++) {
    await db
        .into(db.workoutSetTemplateTable)
        .insert(
          WorkoutSetTemplateTableCompanion.insert(
            workoutExerciseId: weId,
            setNumber: n,
            targetReps: '8',
            orderPosition: n - 1,
            targetWeight: Value(targetWeight),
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

/// The real [ActiveWorkoutScreen] over [db], in English, once its load from
/// the database (which runs outside fake time) has finished.
Future<void> pumpActiveWorkout(
  WidgetTester tester,
  AppDatabase db,
  ScheduledWorkoutWithDetails scheduled, {
  ThemeData? theme,
  ClientDemoProvider? demos,
  bool isReadOnly = false,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        if (demos != null)
          ChangeNotifierProvider<ClientDemoProvider>.value(value: demos),
        ChangeNotifierProvider(create: (_) => AccessProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider(db)),
      ],
      child: MaterialApp(
        theme: theme,
        // Switching themes between two pumps otherwise animates, and a test
        // reading colours right after reads the old theme.
        themeAnimationDuration: Duration.zero,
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
          isReadOnly: isReadOnly,
        ),
      ),
    ),
  );
  // A read-only review has no "Next Set"; it is loaded when the exercise's
  // name is on screen.
  final loaded = isReadOnly ? find.text('Back Squat') : find.text('Next Set');
  for (var i = 0; i < 20 && loaded.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(loaded, findsOneWidget);
}
