import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';

import 'active_workout_harness.dart';

/// Leaving a set saves it now, not on the 800 ms debounce, with whatever was
/// typed. The plain next-set step and a tap on another set's row were the
/// only exits that left the save to the debounce, and swapped the inputs'
/// controllers under a focused field. docs/test-phone-findings-2026-10.md
/// §8.2, which also explains why the browser's "lost reps" that led here
/// turned out to be the test harness rather than this.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  testWidgets('reps typed just before "Next set" are saved at once', (
    tester,
  ) async {
    final scheduled = (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;

    await pumpActiveWorkout(tester, db, scheduled);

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

  testWidgets('"Next set" tapped twice in a row logs each set once', (
    tester,
  ) async {
    // Each tap starts a save that deletes the exercise's sets and inserts
    // them again. Overlapping, they ran delete, delete, insert, insert and
    // logged set 1 twice; the push sent both. Saves now queue, each inside a
    // transaction.
    final scheduled =
        (await tester.runAsync(() => givenAWorkout(db, sets: 3)))!;
    await pumpActiveWorkout(tester, db, scheduled);

    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), '100');
    await tester.enterText(inputs.at(1), '5');
    // Two taps inside one frame: both saves wait for that frame, then run
    // side by side. (With a frame between them, an in-memory database
    // finishes the first before the second starts, and nothing overlaps.)
    await tester.tap(find.text('Next Set'));
    await tester.tap(find.text('Next Set'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }

    final sets =
        (await tester.runAsync(() => db.select(db.workoutSetTable).get()))!;
    expect(sets.map((s) => s.setNumber), [1]);

    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
