import 'dart:ui' show AppLifecycleState;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';

import 'active_workout_harness.dart';

/// Issue #23: a completed workout opened with "View" scrolled to the bottom by
/// itself when the user switched apps. Not reproducible on today's screen; this
/// pins that leaving and coming back moves nothing.
/// See docs/gym-tab-and-plan-limit-fixes.md.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.test(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  testWidgets('switching apps leaves the completed workout where it was read', (
    tester,
  ) async {
    await pumpActiveWorkout(
      tester,
      db,
      await givenAWorkout(db, sets: 40),
      isReadOnly: true,
    );
    final position =
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    expect(position.maxScrollExtent, greaterThan(300));
    position.jumpTo(120);
    await tester.pump();

    // Swipe up from the bottom and come back: the lifecycle goes down and up
    // again, and the system bars change the insets on the way.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    tester.view.viewInsets = const FakeViewPadding(bottom: 48);
    await tester.pump();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    expect(position.pixels, 120);
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNot(isA<EditableText>()));
  });
}
