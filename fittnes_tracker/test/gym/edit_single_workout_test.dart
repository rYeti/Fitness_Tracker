import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/workouts/edit_single_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Issue #24: on the day editor, "add a set", "remove a set" and "remove the
/// exercise" hit every exercise added since the last save. They were matched by
/// id, and nothing on this screen has an id until it is saved, so null matched
/// null. See docs/gym-tab-and-plan-limit-fixes.md.
void main() {
  late AppDatabase db;
  late int workoutId;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    await sl.reset();
    sl.registerSingleton<AppDatabase>(db);
    workoutId = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: 'Lower 2', difficulty: 1));
    for (final name in ['Back Squat', 'Leg Curl']) {
      await db
          .into(db.exerciseTable)
          .insert(
            ExerciseTableCompanion.insert(
              name: name,
              type: 0,
              targetMuscleGroups: '0',
            ),
          );
    }
  });

  tearDown(() async {
    await sl.reset();
    await db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  /// Picks [name] from the exercise sheet: it joins the day with no id.
  Future<void> addExercise(WidgetTester tester, String name) async {
    await tester.tap(find.text('Add Exercise'));
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .descendant(of: find.byType(GridView), matching: find.byType(InkWell))
          .first,
    );
    await settle(tester);
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  /// The card of the exercise called [name].
  Finder card(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(Card));

  Finder inCard(String name, Finder what) =>
      find.descendant(of: card(name), matching: what);

  testWidgets('a set or an exercise changed on one new exercise leaves the other alone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      Provider<AppDatabase>.value(
        value: db,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EditSingleWorkoutView(workoutId: workoutId),
        ),
      ),
    );
    await settle(tester);
    await addExercise(tester, 'Back Squat');
    await addExercise(tester, 'Leg Curl');
    expect(inCard('Back Squat', find.text('1 Sets')), findsOneWidget);
    expect(inCard('Leg Curl', find.text('1 Sets')), findsOneWidget);

    // Add a set to one.
    await tester.tap(inCard('Back Squat', find.byTooltip('Add Set')));
    await tester.pump();
    expect(inCard('Back Squat', find.text('2 Sets')), findsOneWidget);
    expect(inCard('Leg Curl', find.text('1 Sets')), findsOneWidget);

    // Remove a set from one: both now hold a new set, which has no id either.
    await tester.tap(inCard('Leg Curl', find.byTooltip('Add Set')));
    await tester.pump();
    await tester.tap(inCard('Back Squat', find.byTooltip('Delete')).last);
    await tester.pump();
    expect(inCard('Back Squat', find.text('1 Sets')), findsOneWidget);
    expect(inCard('Leg Curl', find.text('2 Sets')), findsOneWidget);

    // Remove one exercise: the first Delete in a card is the exercise's own.
    await tester.tap(inCard('Back Squat', find.byTooltip('Delete')).first);
    await tester.pump();
    expect(find.text('Back Squat'), findsNothing);
    expect(inCard('Leg Curl', find.text('2 Sets')), findsOneWidget);
  });
}
