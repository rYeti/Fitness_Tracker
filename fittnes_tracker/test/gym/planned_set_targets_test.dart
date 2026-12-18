import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';

import 'active_workout_harness.dart';

/// A planned set's reps and weight are offered to the active workout, never
/// logged by it: a field with text is a logged set, so the plan's values sit
/// in the empty fields as hints and a tap on a field takes them.
/// docs/planned-set-targets.md §3.
void main() {
  late AppDatabase db;

  /// A phone, as the inputs are laid out for (above the action panel).
  void onAPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<List<WorkoutSetTableData>> loggedSets(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    return (await tester.runAsync(() => db.select(db.workoutSetTable).get()))!;
  }

  Future<void> letTheDebounceRunOut(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }

  testWidgets('a planned set logs nothing until its fields are tapped', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(
          () => givenAWorkout(db, sets: 3, targetWeight: 82.5),
        ))!;
    onAPhone(tester);
    await pumpActiveWorkout(tester, db, scheduled);

    // Set 1 left as the plan offered it.
    await tester.tap(find.text('Next Set'));
    expect(await loggedSets(tester), isEmpty);

    // Set 2: a tap on each field takes the plan's value.
    final inputs = find.byType(TextField);
    await tester.tap(inputs.at(0));
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(inputs.at(1));
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(find.text('Next Set'));

    final sets = await loggedSets(tester);
    expect(sets.map((s) => (s.setNumber, s.weight, s.reps)), [(2, 82.5, 8)]);

    await letTheDebounceRunOut(tester);
  });

  testWidgets('with no planned weight, set 2 offers the weight of set 1', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkout(db, sets: 2)))!;
    onAPhone(tester);
    await pumpActiveWorkout(tester, db, scheduled);

    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), '100');
    await tester.enterText(inputs.at(1), '5');
    await tester.tap(find.text('Next Set'));
    await loggedSets(tester);

    await tester.tap(inputs.at(0));
    await tester.pump(kDoubleTapTimeout);

    expect(tester.widget<TextField>(inputs.at(0)).controller!.text, '100');

    await letTheDebounceRunOut(tester);
  });
}
