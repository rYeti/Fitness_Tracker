import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';

import '../exercise_demo/demo_fakes.dart';
import 'active_workout_harness.dart';

/// Where the trainee finds their trainer's demo while training, and that the
/// button costs the screen nothing when there is none.
void main() {
  late AppDatabase db;
  late ThemeProvider themes;
  late FakeExerciseDemoApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
    themes = ThemeProvider(db);
    api = FakeExerciseDemoApi();
  });

  tearDown(() => db.close());

  /// The seeded Back Squat's server id, which is what a demo is filed under.
  Future<ClientDemoProvider> demosForTheSquat({bool listed = true}) async {
    final squat = (await db.select(db.exerciseTable).get()).single;
    api.forMeList = listed ? [clientMedia(exerciseId: squat.serverId!)] : [];
    final demos = ClientDemoProvider(api: api);
    addTearDown(demos.dispose);
    return demos;
  }

  testWidgets('the focused view gets the icon, and weight and reps stay above '
      'the action panel', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final demos = (await tester.runAsync(demosForTheSquat))!;
    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
    );

    // The screen asked for the list when it opened.
    await tester.runAsync(() => demos.refresh());
    await tester.pump();
    expect(api.forMeCalls, greaterThanOrEqualTo(1));
    expect(find.byTooltip('Watch demo for Back Squat · 18 s'), findsOneWidget);

    // The whole reason it is an icon in a corner: a row of its own pushed
    // the reps field under the panel (docs/trainee-screens-audit-2026-10.md).
    final panelTop = tester.getTopLeft(find.text('Next Set')).dy - 16;
    final inputs = find.byType(TextField);
    for (final (i, name) in [(0, 'weight'), (1, 'reps')]) {
      final field = tester.getRect(inputs.at(i));
      expect(
        field.bottom,
        lessThanOrEqualTo(panelTop),
        reason:
            'the $name field ends at ${field.bottom}, under the panel '
            'starting at $panelTop',
      );
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'with a demo the exercise\'s name is not squeezed under the icon',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scheduled =
          (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
      final demos = (await tester.runAsync(demosForTheSquat))!;
      await pumpActiveWorkout(
        tester,
        db,
        scheduled,
        theme: themes.lightTheme,
        demos: demos,
      );
      await tester.runAsync(() => demos.refresh());
      await tester.pump();

      final title = tester.getRect(find.text('Back Squat'));
      final icon = tester.getRect(
        find.byTooltip('Watch demo for Back Squat · 18 s'),
      );
      expect(
        title.right,
        lessThanOrEqualTo(icon.left + 1),
        reason: 'the centred title never runs under the corner button',
      );
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('no demo, no button, and the screen is as it was', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final demos =
        (await tester.runAsync(() => demosForTheSquat(listed: false)))!;
    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
    );
    await tester.runAsync(() => demos.refresh());
    await tester.pump();

    expect(find.byTooltip(RegExp('Watch demo')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a failed read of the list changes nothing on screen', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final demos = (await tester.runAsync(demosForTheSquat))!;
    api.forMeError = Exception('offline');
    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
    );
    await tester.runAsync(() => demos.refresh(force: true));
    await tester.pump();

    expect(find.byTooltip(RegExp('Watch demo')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('without the provider the screen is exactly what it was', (
    tester,
  ) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    await pumpActiveWorkout(tester, db, scheduled, theme: themes.lightTheme);

    expect(find.byTooltip(RegExp('Watch demo')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the overview of a finished session offers it by name, with its '
      'length', (tester) async {
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final demos = (await tester.runAsync(demosForTheSquat))!;
    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
      isReadOnly: true,
    );
    await tester.runAsync(() => demos.refresh());
    await tester.pump();

    expect(find.text('Watch demo · 18 s'), findsOneWidget);

    // Opening it asks the server for an address; held shut so the real player
    // (which needs the native media library) is never built.
    api.urlGate = Completer();
    await tester.tap(find.text('Watch demo · 18 s'));
    await tester.pump();
    expect(api.calls, contains('url:media-1'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('opening the workout asks for its demos to be fetched ahead', (
    tester,
  ) async {
    // The Wi-Fi rule and the download live in the provider (its own tests);
    // here, only that the workout hands it its exercises once the list is in.
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final squat =
        (await tester.runAsync(
          () => db.select(db.exerciseTable).get(),
        ))!.single;
    api.forMeList = [clientMedia(exerciseId: squat.serverId!)];
    final demos = _SpyDemos(api);
    addTearDown(demos.dispose);

    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
    );
    await tester.pump();

    expect(demos.prefetched, [
      [squat.serverId],
    ]);
    expect(demos.hasAny, isTrue, reason: 'after the list was read, not before');
    await tester.pump(const Duration(seconds: 1));
  });
}

class _SpyDemos extends ClientDemoProvider {
  _SpyDemos(FakeExerciseDemoApi api) : super(api: api);
  final List<List<String?>> prefetched = [];

  @override
  Future<void> prefetch(Iterable<String?> serverIds) async {
    expect(hasAny, isTrue);
    prefetched.add(serverIds.toList());
  }
}
