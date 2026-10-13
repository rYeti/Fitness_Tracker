import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/workout_builder_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../exercise_demo/demo_fakes.dart';
import 'fakes.dart';
import 'licence_fakes.dart';

ClientWorkout _pushDay() => ClientWorkout(
  id: 'workout-1',
  name: 'Push Day',
  difficulty: 1,
  estimatedDurationMinutes: 60,
  planIds: const ['plan-1'],
  exercises: [
    ClientWorkoutExercise(
      id: 'we-1',
      exerciseId: 'ex-bench',
      exerciseName: 'Bench Press',
      sets: const [
        ClientWorkoutSet(id: 'set-1', setNumber: 1, targetReps: '8-12'),
      ],
    ),
    ClientWorkoutExercise(
      id: 'we-2',
      exerciseId: 'ex-mine',
      exerciseName: 'My Own Lift',
      sets: const [
        ClientWorkoutSet(id: 'set-2', setNumber: 1, targetReps: '10'),
      ],
    ),
  ],
);

ClientWorkoutSummary _summary() => ClientWorkoutSummary(
  currentPlan: WorkoutPlanSummary(
    id: 'plan-1',
    name: 'Push / Pull / Legs',
    isActive: true,
    startDate: DateTime(2026, 7, 1),
  ),
  attendance: const [],
  strengthProgression: const [],
);

/// The library as the server describes it: a built-in the demo hangs from, and
/// an exercise the client made themselves, which nothing can hang from.
const _library = [
  ClientExerciseOption(
    id: 'ex-bench',
    name: 'Bench Press',
    isTrainerOwned: false,
    mediaExerciseId: 'ex-bench',
  ),
  ClientExerciseOption(
    id: 'ex-mine',
    name: 'My Own Lift',
    isTrainerOwned: false,
  ),
];

Future<ExerciseDemoProvider> _pump(
  WidgetTester tester, {
  ExerciseDemoProvider? demos,
  bool withDemoProvider = true,
  TrainerLicence? plan,
  Locale locale = const Locale('en'),
  Size size = const Size(1400, 1200),
  FakeExerciseDemoApi? api,
  bool load = true,
  bool loadLicence = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final repository = FakeTrainerConsoleRepository(
    rosterWithStats: [fakeRosterEntry()],
    workoutSummary: _summary(),
    clientWorkouts: [_pushDay()],
    exerciseLibrary: _library,
  );
  final activeClient = ActiveClientProvider(repository: repository);
  await activeClient.loadClients();

  final provider =
      demos ??
      ExerciseDemoProvider(
        api: api ?? FakeExerciseDemoApi(),
        transfer: FakeTransfer(),
        picker: FakePicker(),
        probe: FakeProbe(),
      );
  addTearDown(provider.dispose);
  if (load && withDemoProvider) await provider.load();

  final licenceProvider = TrainerLicenceProvider(
    repository: FakeTrainerLicenceRepository(current: plan ?? licence()),
  );
  if (loadLicence) await licenceProvider.load();

  // The providers sit *inside* the app, under the navigator, as the console's
  // do. Above it, a pushed day-editor page would see them whether or not the
  // screen carries them across, and the phone's button went missing in a real
  // browser while every test here passed.
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<ActiveClientProvider>.value(
            value: activeClient,
          ),
          if (withDemoProvider)
            ChangeNotifierProvider<ExerciseDemoProvider>.value(value: provider),
          ChangeNotifierProvider<TrainerLicenceProvider>.value(
            value: licenceProvider,
          ),
        ],
        child: WorkoutBuilderScreen(repository: repository),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return provider;
}

void main() {
  testWidgets('an exercise a demo can hang from offers to add one', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Add demo video'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Add demo video for Bench Press'),
      findsOneWidget,
    );
  });

  testWidgets('and only that exercise: not the one the client made', (
    tester,
  ) async {
    await _pump(tester);

    // Two exercises on the day, one button.
    expect(find.text('My Own Lift'), findsOneWidget);
    expect(find.text('Add demo video'), findsOneWidget);
  });

  testWidgets('an exercise that has one says so', (tester) async {
    final api =
        FakeExerciseDemoApi()..stored.add(media(exerciseId: 'ex-bench'));
    await _pump(tester, api: api);

    expect(find.text('Demo video'), findsOneWidget);
    expect(find.text('Add demo video'), findsNothing);
    expect(find.bySemanticsLabel('Demo video for Bench Press'), findsOneWidget);
  });

  testWidgets(
    'on the Free plan it is there but locked, and says why to a screen reader',
    (tester) async {
      await _pump(tester, plan: freeLicence());

      expect(find.text('Demo video'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(
        find.bySemanticsLabel('Demo video for Bench Press, needs a paid plan'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a console built without the feature has no button and no error',
    (tester) async {
      await _pump(tester, withDemoProvider: false);

      expect(tester.takeException(), isNull);
      expect(find.text('Add demo video'), findsNothing);
      expect(find.text('Bench Press'), findsOneWidget);
    },
  );

  testWidgets('nothing is offered until the trainer\'s videos have loaded', (
    tester,
  ) async {
    final api = FakeExerciseDemoApi()..loadGate = Completer<void>();
    final demos = ExerciseDemoProvider(
      api: api,
      transfer: FakeTransfer(),
      picker: FakePicker(),
      probe: FakeProbe(),
    );
    await _pump(tester, demos: demos, load: false);

    expect(find.text('Add demo video'), findsNothing);

    api.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Add demo video'), findsOneWidget);
  });

  testWidgets('and nothing when the server has the feature off', (
    tester,
  ) async {
    final api =
        FakeExerciseDemoApi()..caps = ExerciseMediaCapabilities.disabled;
    await _pump(tester, api: api);

    expect(find.text('Add demo video'), findsNothing);
  });

  testWidgets('the screen starts the trainer\'s load itself, once', (
    tester,
  ) async {
    final api = FakeExerciseDemoApi();
    await _pump(tester, api: api, load: false);

    expect(api.calls.where((c) => c == 'capabilities'), hasLength(1));
    expect(find.text('Add demo video'), findsOneWidget);
  });

  testWidgets('tapping it opens the editor for that exercise', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Add demo video'));
    await tester.pumpAndSettle();

    expect(find.text('Demo video'), findsWidgets);
    expect(find.text('Back Squat'), findsNothing);
    expect(find.text('Bench Press'), findsWidgets);
    expect(find.text('No demo yet'), findsOneWidget);
  });

  testWidgets('it is a full-size tap target', (tester) async {
    await _pump(tester);

    final size = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Add demo video'),
    );

    expect(size.height, greaterThanOrEqualTo(44));
  });

  testWidgets(
    'on a phone it is in the day\'s editor, and still a full-size target',
    (tester) async {
      await _pump(tester, size: const Size(390, 844));
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();

      expect(
        tester
            .getSize(find.widgetWithText(OutlinedButton, 'Add demo video'))
            .height,
        greaterThanOrEqualTo(44),
      );
    },
  );

  testWidgets('in German on a 360 dp phone it lays out without overflowing', (
    tester,
  ) async {
    await _pump(
      tester,
      locale: const Locale('de'),
      size: const Size(360, 1400),
    );
    // A phone lists the days first; the editor is a page of its own.
    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Whether this label stays on one line is NOT asserted here: a widget test
    // draws every glyph in a square test font about twice as wide as Exo 2, so
    // "Demo-Video hinzufügen" wraps under it and fits on a phone. That check is
    // `e2e/tests/exercise-demo.spec.ts`, in a real browser with the real font
    // (docs/text-wrap-check.md). What is asserted here is that it lays out.
    expect(find.text('Demo-Video hinzufügen'), findsOneWidget);
    final button = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Demo-Video hinzufügen'),
    );
    expect(button.width, lessThanOrEqualTo(360));
  });

  testWidgets('a console opened on the builder loads the plan itself, so Free '
      'sees the locked button and not "Add"', (tester) async {
    await _pump(tester, plan: freeLicence(), loadLicence: false);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('needs a paid plan')), findsWidgets);
    expect(find.text('Add demo video'), findsNothing);
  });

  testWidgets('a first load that failed shows a retry where the button would '
      'be, and trying again brings the button', (tester) async {
    final api = FakeExerciseDemoApi()..loadError = Exception('503');
    await _pump(tester, api: api, load: false);
    await tester.pumpAndSettle();

    expect(find.text('Add demo video'), findsNothing);
    final retry = find.byTooltip(RegExp("Couldn't load your demo videos"));
    expect(retry, findsWidgets);
    expect(tester.getSize(retry.first).height, greaterThanOrEqualTo(44));

    api.loadError = null;
    await tester.tap(retry.first);
    await tester.pumpAndSettle();

    expect(find.text('Add demo video'), findsWidgets);
    expect(find.byTooltip(RegExp("Couldn't load your demo videos")), findsNothing);
  });
}
