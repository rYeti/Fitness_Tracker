import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

}
