import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/reset_timer_widget.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../support/contrast.dart';
import 'active_workout_harness.dart';

/// What the trainee-screens audit found on the active workout, checked
/// against what the screen draws rather than what its code says.
/// docs/trainee-screens-audit-2026-10.md.
void main() {
  late AppDatabase db;
  late ThemeProvider themes;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
    themes = ThemeProvider(db);
  });

  tearDown(() => db.close());

  testWidgets('weight and reps are both on screen at a phone\'s first scroll '
      'position, above the action panel', (tester) async {
    // A 390 x 844 phone, the size the browser check found the reps field
    // under the panel at: the set badge, the "last time" card and the two
    // stacked input cards came to more than the space left above it.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final scheduled = (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    await pumpActiveWorkout(tester, db, scheduled, theme: themes.lightTheme);

    final panelTop = tester.getTopLeft(find.text('Next Set')).dy - 16;
    final inputs = find.byType(TextField);
    for (final (i, name) in [(0, 'weight'), (1, 'reps')]) {
      final field = tester.getRect(inputs.at(i));
      expect(
        field.bottom,
        lessThanOrEqualTo(panelTop),
        reason: 'the $name field ends at ${field.bottom}, under the panel '
            'starting at $panelTop',
      );
    }

    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('each field is named by its heading for a screen reader', (
    tester,
  ) async {
    // Side by side in one card, the two headings first merged into the card
    // and the fields were read as "0.0" and "0". The browser check caught it.
    final handle = tester.ensureSemantics();
    final scheduled = (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    await pumpActiveWorkout(tester, db, scheduled, theme: themes.lightTheme);

    final inputs = find.byType(TextField);
    expect(
      tester.getSemantics(inputs.at(0)).label,
      startsWith('Weight'),
    );
    expect(tester.getSemantics(inputs.at(1)).label, startsWith('Reps'));

    handle.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('every filled surface under white text clears AA, both themes', (
    tester,
  ) async {
    final scheduled = (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    for (final (name, theme) in [
      ('light', themes.lightTheme),
      ('dark', themes.darkTheme),
    ]) {
      await pumpActiveWorkout(tester, db, scheduled, theme: theme);

      // The exercise card behind the exercise's name and description. The
      // dark scheme's primaryContainer is raw Forge Orange.
      final card = tester.widget<Card>(
        find.ancestor(of: find.text('Back Squat'), matching: find.byType(Card)),
      );
      expectContrast(
        Colors.white,
        card.color!,
        atLeast: 4.5,
        because: '$name exercise card',
      );

      // "Next Set", whose style used to override the theme's fill with
      // colorScheme.primary.
      final next = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Next Set'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expectContrast(
        Colors.white,
        next.style!.backgroundColor!.resolve(const {})!,
        atLeast: 4.5,
        because: '$name Next Set',
      );
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the rest timer\'s Start fills clear AA, both themes', (
    tester,
  ) async {
    for (final (name, theme) in [
      ('light', themes.lightTheme),
      ('dark', themes.darkTheme),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: RestTimerWidget()),
        ),
      );
      final start = tester.widget<FilledButton>(
        find.byWidgetPredicate((w) => w is FilledButton),
      );
      expectContrast(
        Colors.white,
        start.style!.backgroundColor!.resolve(const {})!,
        atLeast: 4.5,
        because: '$name rest timer Start (green measured 3.3:1)',
      );
    }
  });
}
