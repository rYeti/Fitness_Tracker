import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_builder_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/workout_builder_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final activeClient = ActiveClientProvider(repository: repository);
  await activeClient.loadClients();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ActiveClientProvider>.value(value: activeClient),
        ChangeNotifierProvider<ProgrammeAssigner>(
          create: (_) => ProgrammeAssigner(repository: repository),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WorkoutBuilderScreen(repository: repository),
      ),
    ),
  );
}

ClientWorkoutSummary _summaryWithPlan() => ClientWorkoutSummary(
  currentPlan: WorkoutPlanSummary(
    id: 'plan-1',
    name: 'Push / Pull / Legs',
    description: 'Four-day hypertrophy block',
    isActive: true,
    startDate: DateTime(2026, 7, 1),
  ),
  attendance: const [],
  strengthProgression: const [],
);

ClientWorkoutSummary _summaryWithTwoPlans() => ClientWorkoutSummary(
  currentPlan: WorkoutPlanSummary(
    id: 'plan-1',
    name: 'Push / Pull / Legs',
    description: 'Four-day hypertrophy block',
    isActive: true,
    startDate: DateTime(2026, 7, 1),
  ),
  plans: [
    WorkoutPlanSummary(
      id: 'plan-1',
      name: 'Push / Pull / Legs',
      description: 'Four-day hypertrophy block',
      isActive: true,
      startDate: DateTime(2026, 7, 1),
    ),
    WorkoutPlanSummary(
      id: 'plan-2',
      name: 'Off-Season Base',
      isActive: false,
      startDate: DateTime(2026, 1, 1),
    ),
  ],
  attendance: const [],
  strengthProgression: const [],
);

ClientWorkout _baseDay() => ClientWorkout(
  id: 'workout-2',
  name: 'Base Day',
  difficulty: 1,
  estimatedDurationMinutes: 45,
  planIds: const ['plan-2'],
  exercises: const [],
);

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
      notes: 'Keep elbows tucked',
      sets: const [
        ClientWorkoutSet(id: 'set-1', setNumber: 1, targetReps: '8-12'),
        ClientWorkoutSet(id: 'set-2', setNumber: 2, targetReps: '8-12'),
      ],
    ),
  ],
);

ClientWorkout _pullDay() => ClientWorkout(
  id: 'workout-7',
  name: 'Pull Day',
  difficulty: 1,
  estimatedDurationMinutes: 50,
  planIds: const ['plan-1'],
  exercises: [
    ClientWorkoutExercise(
      id: 'we-7',
      exerciseId: 'ex-row',
      exerciseName: 'Barbell Row',
      sets: const [
        ClientWorkoutSet(id: 'set-7', setNumber: 1, targetReps: '8'),
      ],
    ),
  ],
);

/// Three sets with distinct reps so removing the middle one is unambiguous —
/// the shape the `_SetChip`/set-row identity bug needs to reproduce.
ClientWorkout _legDayWithThreeSets() => ClientWorkout(
  id: 'workout-1',
  name: 'Leg Day',
  difficulty: 1,
  estimatedDurationMinutes: 60,
  planIds: const ['plan-1'],
  exercises: [
    ClientWorkoutExercise(
      id: 'we-1',
      exerciseId: 'ex-squat',
      exerciseName: 'Back Squat',
      sets: const [
        ClientWorkoutSet(id: 'set-1', setNumber: 1, targetReps: '10'),
        ClientWorkoutSet(id: 'set-2', setNumber: 2, targetReps: '8'),
        ClientWorkoutSet(id: 'set-3', setNumber: 3, targetReps: '6'),
      ],
    ),
  ],
);

void main() {
  testWidgets('a client with no plan lands in the create flow', (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Custom plan'), findsOneWidget);
    expect(find.textContaining('Built for'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Plan name'), findsOneWidget);
  });

  testWidgets('submitting an empty plan name is rejected before any request', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()]);
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Assign to'));
    await tester.pumpAndSettle();

    expect(find.text('Give the plan a name'), findsOneWidget);
    expect(repository.createdPlans, isEmpty);
  });

  testWidgets('creating a plan sends the name and confirms', (tester) async {
    final repository = FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()]);
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Plan name'),
      'Upper / Lower',
    );
    await tester.tap(find.textContaining('Assign to'));
    await tester.pumpAndSettle();

    expect(repository.createdPlans.single.name, 'Upper / Lower');
    expect(repository.createdPlans.single.clientId, 'client-1');
    expect(find.textContaining('Plan assigned to'), findsOneWidget);
  });

  testWidgets('choosing a programme gives the client a copy and opens it', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      programmes: const [
        Programme(
          id: 'prog-1',
          name: 'Full Body 3x',
          description: 'Beginner strength',
          days: [
            ClientWorkout(
              id: 'day-a',
              name: 'Day A',
              difficulty: 1,
              estimatedDurationMinutes: 60,
              planIds: [],
              exercises: [],
            ),
          ],
        ),
      ],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Full Body 3x'));
    await tester.pumpAndSettle();
    // The schedule comes first, already on Free choice: one more tap.
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    final assigned = repository.assigned.single;
    expect(assigned.schedule!.isFreeChoice, isTrue);
    expect(assigned.programmeId, 'prog-1');
    expect(assigned.clientId, 'client-1');
    expect(assigned.makeActive, isTrue, reason: 'the new plan is the current one');
    // The create form is gone: the client's plan is open, on its first day.
    expect(find.widgetWithText(TextFormField, 'Plan name'), findsNothing);
    expect(find.text('Day A'), findsWidgets);
    expect(find.textContaining('assigned to'), findsOneWidget);
  });

  testWidgets('a programme that could not be assigned says so and can be tried again', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      programmes: const [
        Programme(id: 'prog-1', name: 'Full Body 3x', description: '', days: []),
      ],
    )..assignFailure = Exception('boom');
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Full Body 3x'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not assign the programme'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Plan name'), findsOneWidget);

    await tester.tap(find.text('Full Body 3x'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(repository.assigned, hasLength(2));
    expect(find.textContaining('Could not assign the programme'), findsNothing);
  });

  testWidgets('a programme assigned as a Cycle sends its days in order, then rest', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      programmes: const [
        Programme(
          id: 'prog-1',
          name: 'Upper / Lower',
          description: '',
          days: [
            ClientWorkout(id: 'upper', name: 'Upper', difficulty: 1, estimatedDurationMinutes: 60, planIds: [], exercises: []),
            ClientWorkout(id: 'lower', name: 'Lower', difficulty: 1, estimatedDurationMinutes: 60, planIds: [], exercises: []),
          ],
        ),
      ],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Upper / Lower'));
    await tester.pumpAndSettle();
    // The create form behind the dialog has a selector of its own.
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cycle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    final schedule = repository.assigned.single.schedule!;
    expect(schedule.isFreeChoice, isFalse);
    expect(schedule.slots, ['upper', 'lower', null, null, null, null, null]);
    expect(schedule.weeks, 12);
  });

  testWidgets('cancelling the schedule step assigns nothing', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      programmes: const [
        Programme(id: 'prog-1', name: 'Full Body 3x', description: '', days: []),
      ],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Full Body 3x'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repository.assigned, isEmpty);
    expect(find.widgetWithText(TextFormField, 'Plan name'), findsOneWidget);
  });

  testWidgets('a custom plan made a Cycle is created with its length and no days', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()]);
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Plan name'), 'Marco – block 2');
    await tester.tap(find.text('Cycle'));
    await tester.pumpAndSettle();
    expect(find.textContaining('once the plan has days'), findsOneWidget);
    await tester.tap(find.text('8 wk'));
    await tester.tap(find.textContaining('Assign to'));
    await tester.pumpAndSettle();

    final schedule = repository.createdPlans.single.schedule;
    expect(schedule.isFreeChoice, isFalse);
    expect(schedule.weeks, 8);
    // The new plan says how to finish it.
    expect(find.text('Set cycle'), findsOneWidget);
  });

  testWidgets('changing a trainer plan\'s schedule asks first, then sends it', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: ClientWorkoutSummary(
        currentPlan: WorkoutPlanSummary(
          id: 'plan-1',
          name: 'Block 1',
          isActive: true,
          startDate: DateTime.utc(2026, 9, 1),
          assignedByTrainer: true,
        ),
        attendance: const [],
        strengthProgression: const [],
      ),
      clientWorkouts: const [
        ClientWorkout(id: 'push', name: 'Push', difficulty: 1, estimatedDurationMinutes: 60, planIds: ['plan-1'], exercises: []),
      ],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.text('Free choice'), findsOneWidget);
    await tester.tap(find.text('Change schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cycle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    // Nothing is sent until the trainer has read what it replaces.
    expect(find.text('Change the schedule?'), findsOneWidget);
    expect(repository.schedules, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Change schedule'));
    await tester.pumpAndSettle();

    expect(repository.schedules.single.planId, 'plan-1');
    expect(repository.schedules.single.schedule.isFreeChoice, isFalse);
    expect(repository.schedules.single.schedule.slots, ['push', null, null, null, null, null, null]);
    expect(find.text('Schedule updated'), findsOneWidget);
  });

  group('a Cycle running out', () {
    DateTime inDays(int days) {
      final now = DateTime.now();
      return DateTime.utc(now.year, now.month, now.day + days);
    }

    FakeTrainerConsoleRepository repo({
      required int endsInDays,
      int startedDaysAgo = 10,
      int durationDays = 84,
      bool trainerPlan = true,
      bool freeChoice = false,
    }) => FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: ClientWorkoutSummary(
        currentPlan: WorkoutPlanSummary(
          id: 'plan-1',
          name: 'Block 1',
          isActive: true,
          startDate: inDays(-startedDaysAgo),
          isFreeChoice: freeChoice,
          durationDays: freeChoice ? null : durationDays,
          assignedByTrainer: trainerPlan,
          slots: freeChoice ? const [] : const ['push', null, null, null, null, null, null],
        ),
        activePlanEndsOn: inDays(endsInDays),
        attendance: const [],
        strengthProgression: const [],
      ),
      clientWorkouts: const [
        ClientWorkout(id: 'push', name: 'Push', difficulty: 1, estimatedDurationMinutes: 60, planIds: ['plan-1'], exercises: []),
      ],
    );

    testWidgets('says how long is left, with the one action that helps', (tester) async {
      await _pump(tester, repo(endsInDays: 3));
      await tester.pumpAndSettle();

      expect(find.text('Plan ends in 3 days'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Extend'), findsOneWidget);
    });

    testWidgets('and says nothing for a Cycle with a month left, Free choice, or the client\'s own plan', (tester) async {
      for (final r in [
        repo(endsInDays: 30),
        repo(endsInDays: 2, freeChoice: true),
        repo(endsInDays: 2, trainerPlan: false),
      ]) {
        await _pump(tester, r);
        await tester.pumpAndSettle();
        expect(find.textContaining('Plan end'), findsNothing);
        expect(find.text('Extend'), findsNothing);
      }
    });

    testWidgets('Extend adds the weeks to the plan\'s length, counted from its start', (tester) async {
      final repository = repo(endsInDays: 3);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Extend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('8 wk'));
      await tester.tap(find.widgetWithText(FilledButton, 'Extend'));
      await tester.pumpAndSettle();

      // 84 days long and 10 days in: 84 + 8 weeks, as a target a retry can send again.
      expect(repository.extensions.single, (planId: 'plan-1', toDurationDays: 84 + 56));
      expect(find.text('Schedule updated'), findsOneWidget);
    });

    testWidgets('a plan that ended long ago is extended from today, not from where it stopped', (tester) async {
      final repository = repo(endsInDays: -20, startedDaysAgo: 104, durationDays: 84);
      await _pump(tester, repository);
      await tester.pumpAndSettle();
      expect(find.text('Plan ended'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Extend'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Extend'));
      await tester.pumpAndSettle();

      // 104 days since its start + the default 4 weeks: 28 days from now, none in the past.
      expect(repository.extensions.single.toDurationDays, 104 + 28);
    });

    testWidgets('cancelling asks for nothing', (tester) async {
      final repository = repo(endsInDays: 3);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Extend'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(repository.extensions, isEmpty);
    });

    testWidgets('a failed extend leaves the banner and says so', (tester) async {
      final repository = repo(endsInDays: 3)..scheduleFailure = Exception('boom');
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Extend'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Extend'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Could not schedule'), findsOneWidget);
      expect(find.text('Plan ends in 3 days'), findsOneWidget);
    });
  });

  testWidgets('a plan the client built shows when it started, and no schedule action', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: ClientWorkoutSummary(
          currentPlan: WorkoutPlanSummary(
            id: 'plan-1',
            name: 'My own',
            isActive: true,
            startDate: DateTime.utc(2026, 9, 1),
          ),
          attendance: const [],
          strengthProgression: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Started'), findsOneWidget);
    expect(find.text('Change schedule'), findsNothing);
  });

  testWidgets('with no programmes yet, the create form says where to build one', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()]),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Build one under Programmes'), findsOneWidget);
  });

  testWidgets('programmes that failed to load say so and can be read again, '
      'rather than reading as none', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      programmes: const [
        Programme(id: 'prog-1', name: 'Full Body 3x', description: '', days: []),
      ],
    )..throwOnProgrammes = true;
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load your programmes'), findsOneWidget);
    expect(find.textContaining('Build one under Programmes'), findsNothing);

    repository.throwOnProgrammes = false;
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Full Body 3x'), findsOneWidget);
    expect(find.textContaining('Could not load your programmes'), findsNothing);
  });

  testWidgets('a programme made meanwhile is there on the next refresh', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();
    expect(find.textContaining('Build one under Programmes'), findsOneWidget);

    // Built in the Programmes section; a focus or reconnect refresh follows.
    repository.programmes.add(
      const Programme(id: 'prog-2', name: 'Fat-loss 3-day', description: '', days: []),
    );
    final builder = tester
        .element(find.byType(Scaffold).first)
        .read<WorkoutBuilderProvider>();
    await builder.refresh('client-1');
    await tester.pumpAndSettle();

    expect(find.text('Fat-loss 3-day'), findsOneWidget);
  });

  testWidgets('a programme built in another section is there when the builder '
      'is shown again', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
    );
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final activeClient = ActiveClientProvider(repository: repository);
    await activeClient.loadClients();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ActiveClientProvider>.value(value: activeClient),
          ChangeNotifierProvider<ProgrammeAssigner>(
            create: (_) => ProgrammeAssigner(repository: repository),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ValueListenableBuilder(
            valueListenable: shown,
            builder: (_, visible, _) => Visibility(
              visible: visible,
              maintainState: true,
              child: WorkoutBuilderScreen(repository: repository),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    shown.value = false;
    await tester.pump();
    repository.programmes.add(
      const Programme(id: 'prog-2', name: 'Fat-loss 3-day', description: '', days: []),
    );
    shown.value = true;
    await tester.pumpAndSettle();

    expect(find.text('Fat-loss 3-day'), findsOneWidget);
  });

  testWidgets('a plan with no days yet offers to add the first one', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Push / Pull / Legs'), findsOneWidget);
    expect(find.text('No days yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'New day'), findsOneWidget);
  });

  testWidgets('an existing day shows its exercises and sets', (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      ),
    );
    await tester.pumpAndSettle();

    // The day chip and the editor both show the day's name.
    expect(find.text('Push Day'), findsWidgets);
    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('8-12'), findsNWidgets(2));
  });

  testWidgets('adding a day with an empty name is rejected before saving', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: _summaryWithPlan(),
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'New day'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save day'));
    await tester.pumpAndSettle();

    expect(find.text('Give the day a name.'), findsOneWidget);
    expect(repository.savedWorkouts, isEmpty);
  });

  testWidgets('creating a day with an exercise saves it under the plan', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: _summaryWithPlan(),
      exerciseLibrary: const [
        ClientExerciseOption(id: 'ex-squat', name: 'Back Squat', isTrainerOwned: false),
      ],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'New day'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Day name'),
      'Leg Day',
    );
    await tester.tap(find.widgetWithText(TextButton, 'Add exercise'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Back Squat'));
    await tester.pumpAndSettle();

    expect(find.text('Back Squat'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save day'));
    await tester.pumpAndSettle();

    expect(repository.savedWorkouts.single.name, 'Leg Day');
    expect(repository.savedWorkouts.single.exercises.single.exerciseId, 'ex-squat');
    expect(find.textContaining('Leg Day saved'), findsOneWidget);
  });

  testWidgets('a trainer-owned exercise is flagged as shareable in the picker', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        exerciseLibrary: const [
          ClientExerciseOption(id: 'ex-1', name: 'Cable Row', isTrainerOwned: true),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'New day'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Add exercise'));
    await tester.pumpAndSettle();

    expect(find.text('Cable Row'), findsOneWidget);
    expect(
      find.text('Yours — prescribing this shares a copy with the client'),
      findsOneWidget,
    );
  });

  testWidgets('deleting a day asks for confirmation first', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: _summaryWithPlan(),
      clientWorkouts: [_pushDay()],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Delete day'));
    await tester.pumpAndSettle();

    expect(find.text('Delete this day?'), findsOneWidget);
    expect(repository.deletedWorkoutIds, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete day'));
    await tester.pumpAndSettle();

    expect(repository.deletedWorkoutIds, ['workout-1']);
  });

  testWidgets('a save that lands after the trainer moved on leaves them there', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      workoutSummary: _summaryWithPlan(),
      clientWorkouts: [_pullDay()],
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ActionChip, 'New day'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Day name'),
      'Arms',
    );
    final write = Completer<void>();
    repository.writeGate = write;
    await tester.tap(find.widgetWithText(FilledButton, 'Save day'));
    await tester.pump();

    // While it is in flight, the trainer opens another day and discards.
    // (Fixed pumps: the save's spinner never settles while it is held.)
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pull Day'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    write.complete();
    await tester.pumpAndSettle();

    // Saved, so it is in the list — but the editor stays on Pull Day.
    expect(repository.savedWorkouts.single.name, 'Arms');
    expect(find.widgetWithText(ChoiceChip, 'Arms'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pull Day'))
          .selected,
      isTrue,
    );
    expect(find.text('Barbell Row'), findsOneWidget);
  });

  testWidgets('deleting one of two days says to choose one, not "no days"', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay(), _pullDay()],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Delete day'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete day'));
    await tester.pumpAndSettle();

    expect(find.text('No days yet'), findsNothing);
    expect(find.text('Choose a day'), findsOneWidget);
  });

  testWidgets('switching to a new day with unsaved edits asks to discard', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Day name'),
      'Push Day (renamed)',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ActionChip, 'New day'));
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
  });

  group('multiple plans', () {
    testWidgets('a single plan shows plain text, not a picker', (tester) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Push / Pull / Legs'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    });

    testWidgets('the picker lists every plan, with a check on the open one', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithTwoPlans(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();

      // The open plan's name shows twice — once as the header behind the
      // menu, once as its own menu item — the other plan only in the menu.
      expect(find.text('Push / Pull / Legs'), findsWidgets);
      expect(find.text('Off-Season Base'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('the picker opens under the plan name, not the status pill', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithTwoPlans(),
        ),
      );
      await tester.pumpAndSettle();

      // The button sits in an `Expanded`; stretched to the pill, it made
      // `showMenu` open from its right edge, far from the name.
      final button = tester.getRect(find.byType(PopupMenuButton<String>));
      expect(button.width, lessThan(400));

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();

      final item = tester.getRect(find.text('Off-Season Base'));
      expect(item.top, greaterThanOrEqualTo(button.bottom));
      expect((item.left - button.left).abs(), lessThan(32));
    });

    testWidgets('switching plans shows the other plan\'s days', (tester) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithTwoPlans(),
          clientWorkouts: [_pushDay(), _baseDay()],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Push Day'), findsWidgets);
      expect(find.text('Base Day'), findsNothing);

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off-Season Base'));
      await tester.pumpAndSettle();

      expect(find.text('Base Day'), findsWidgets);
      expect(find.text('Push Day'), findsNothing);
    });

    testWidgets('switching plans with an unsaved edit asks first', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithTwoPlans(),
          clientWorkouts: [_pushDay(), _baseDay()],
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Day name'),
        'Push Day (renamed)',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off-Season Base'));
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsOneWidget);
      // Declining the dialog stays on the plan that was open.
      expect(find.text('Push Day'), findsWidgets);
    });

    testWidgets('setting the open plan active calls the repository', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithTwoPlans(),
        clientWorkouts: [_pushDay(), _baseDay()],
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      // Switch to the inactive plan first — the active one already shows the
      // pill and has nothing to activate.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off-Season Base'));
      await tester.pumpAndSettle();

      expect(find.text('Active'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Set active'));
      await tester.pumpAndSettle();

      expect(repository.activatedPlanIds, ['plan-2']);
      expect(find.text('Active'), findsOneWidget);
      expect(find.textContaining('is now active'), findsOneWidget);
    });

    testWidgets(
      'two plans both flagged active offer "Set active" and it settles them',
      (tester) async {
        // A client whose plans predate the server enforcing one active plan:
        // both still carry IsActive = true. Marking both "Active" left the
        // trainer no way to choose between them.
        final summary = _summaryWithTwoPlans();
        final repository = FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: ClientWorkoutSummary(
            currentPlan: summary.currentPlan,
            plans: [
              for (final p in summary.plans) p.copyWith(isActive: true),
            ],
            attendance: const [],
            strengthProgression: const [],
          ),
          clientWorkouts: [_pushDay(), _baseDay()],
        );
        await _pump(tester, repository);
        await tester.pumpAndSettle();

        expect(find.text('Active'), findsNothing);
        await tester.tap(find.widgetWithText(OutlinedButton, 'Set active'));
        await tester.pumpAndSettle();

        expect(repository.activatedPlanIds, ['plan-1']);
        expect(find.text('Active'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Set active'), findsNothing);

        // The other plan is no longer active either — it offers the action.
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        expect(find.text('Active'), findsNWidgets(2)); // pill + menu marker
        await tester.tap(find.text('Off-Season Base'));
        await tester.pumpAndSettle();
        expect(find.text('Active'), findsNothing);
        expect(
          find.widgetWithText(OutlinedButton, 'Set active'),
          findsOneWidget,
        );
      },
    );

    testWidgets('deleting one of two plans lands on the other', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithTwoPlans(),
        clientWorkouts: [_pushDay(), _baseDay()],
      );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete plan'));
      await tester.pumpAndSettle();

      expect(repository.deletedPlanIds, ['plan-1']);
      // The other plan's own day, not the create flow.
      expect(find.text('Off-Season Base'), findsOneWidget);
      expect(find.text('Base Day'), findsWidgets);
      expect(find.widgetWithText(TextFormField, 'Plan name'), findsNothing);
    });
  });

  group('phone width (390x844)', () {
    testWidgets('the plan\'s days are cards, not an inline editor', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_pushDay()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();

      expect(find.text('Push Day'), findsOneWidget);
      expect(find.text('1 exercise · 60 min · Intermediate'), findsOneWidget);
      // Days are named in shorthand, so the card says what is in one.
      expect(find.text('Bench Press'), findsOneWidget);
      expect(find.text('Save day'), findsNothing);
    });

    testWidgets(
      'a day opens on its own screen, with room for its exercises',
      (tester) async {
        await _pump(
          tester,
          FakeTrainerConsoleRepository(
            rosterWithStats: [fakeRosterEntry()],
            workoutSummary: _summaryWithPlan(),
            clientWorkouts: [_pushDay()],
          ),
          size: _phone,
        );
        await tester.pumpAndSettle();
        await _openDay(tester, 'Push Day');

        expect(find.widgetWithText(AppBar, 'Push Day'), findsOneWidget);
        // The console's client switcher is out of sight, so the editor says
        // whose plan this is.
        expect(
          find.text('Robert Meyer · Push / Pull / Legs'),
          findsOneWidget,
        );

        // Room, not mere presence: the old version of this test asked only
        // that the exercise's name start somewhere above the bottom edge,
        // and passed with 30 dp left for the list. The whole exercise — its
        // last control included — has to fit above Save, and start in the
        // top half.
        final save = tester.getRect(find.widgetWithText(FilledButton, 'Save day'));
        expect(save.bottom, lessThanOrEqualTo(_phone.height));
        expect(
          tester.getTopLeft(find.text('Bench Press')).dy,
          lessThan(_phone.height / 2),
        );
        expect(
          tester.getRect(find.text('Add set')).bottom,
          lessThanOrEqualTo(save.top),
        );
      },
    );

    testWidgets(
      'day details start collapsed for an existing day, expanded for a new one',
      (tester) async {
        await _pump(
          tester,
          FakeTrainerConsoleRepository(
            rosterWithStats: [fakeRosterEntry()],
            workoutSummary: _summaryWithPlan(),
            clientWorkouts: [_pushDay()],
          ),
          size: _phone,
        );
        await tester.pumpAndSettle();
        await _openDay(tester, 'Push Day');

        // Collapsed: the trainer opened an existing day to work on its
        // exercises, not to rename it. The summary says what is folded away.
        expect(find.widgetWithText(TextFormField, 'Day name'), findsNothing);
        expect(find.text('Intermediate · 60 min'), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        // A new day has nothing else to show yet, so its name field is the
        // first thing the trainer needs.
        await tester.tap(find.widgetWithText(OutlinedButton, 'New day'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextFormField, 'Day name'), findsOneWidget);
      },
    );

    testWidgets('every exercise and set control is at least 44x44', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_legDayWithThreeSets()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();
      await _openDay(tester, 'Leg Day');

      // IconButton's own accessible name comes through as a semantics
      // *tooltip*, not a *label* — `find.byTooltip` is the finder for those;
      // 'Remove set' is a plain `Semantics(label: ...)` and needs the other.
      const tooltipControls = [
        'Remove exercise',
        'Move up',
        'Move down',
        'Delete day',
      ];
      for (final tooltip in tooltipControls) {
        final finder = find.byTooltip(tooltip);
        final count = finder.evaluate().length;
        expect(count, greaterThan(0), reason: '$tooltip was not found');
        for (var i = 0; i < count; i++) {
          final size = tester.getSize(finder.at(i));
          expect(size.width, greaterThanOrEqualTo(44), reason: '$tooltip width');
          expect(size.height, greaterThanOrEqualTo(44), reason: '$tooltip height');
        }
      }

      final removeSetFinder = find.bySemanticsLabel('Remove set');
      final removeSetCount = removeSetFinder.evaluate().length;
      expect(removeSetCount, greaterThan(0), reason: 'Remove set was not found');
      for (var i = 0; i < removeSetCount; i++) {
        final size = tester.getSize(removeSetFinder.at(i));
        expect(size.width, greaterThanOrEqualTo(44), reason: 'Remove set width');
        expect(size.height, greaterThanOrEqualTo(44), reason: 'Remove set height');
      }
    });

    testWidgets(
      'removing the middle set leaves the other two showing their own reps',
      (tester) async {
        final repository = FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_legDayWithThreeSets()],
        );
        await _pump(tester, repository, size: _phone);
        await tester.pumpAndSettle();
        await _openDay(tester, 'Leg Day');

        // Invoke the InkWell's onTap directly rather than simulating a
        // coordinate tap: this environment's hit-testing for a Semantics
        // node wrapping an InkWell that generates its own semantics too is
        // unreliable in a way unrelated to the behaviour under test (the
        // geometry, confirmed separately, is correct). The callback wiring
        // is what this test is actually checking.
        final removeMiddleSet = find.descendant(
          of: find.bySemanticsLabel('Remove set').at(1),
          matching: find.byType(InkWell),
        );
        tester.widget<InkWell>(removeMiddleSet).onTap!();
        await tester.pumpAndSettle();

        final repsFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .where((f) => f.controller?.text == '10' || f.controller?.text == '6')
            .toList();
        expect(repsFields, hasLength(2));
        // The bug this guards: an unkeyed set row's controller keeps showing
        // the value of the row that used to sit at that index, so a leftover
        // '8' here would mean the deleted set's text, not the deleted set,
        // survived the removal.
        expect(
          tester
              .widgetList<TextField>(find.byType(TextField))
              .any((f) => f.controller?.text == '8'),
          isFalse,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Save day'));
        await tester.pumpAndSettle();

        expect(
          repository.savedWorkouts.single.exercises.single.targetReps,
          ['10', '6'],
        );
        // Saving keeps the trainer on the day.
        expect(find.widgetWithText(AppBar, 'Leg Day'), findsOneWidget);
        expect(find.text('Leg Day saved'), findsOneWidget);
      },
    );

    testWidgets('leaving with unsaved edits asks first', (tester) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_pushDay()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');

      await tester.tap(find.byTooltip('Remove exercise'));
      await tester.pumpAndSettle();
      expect(find.text('Bench Press'), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Push Day'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      // Back on the list, and the edit is gone: the day opens as saved.
      expect(find.text('Save day'), findsNothing);
      await _openDay(tester, 'Push Day');
      expect(find.text('Bench Press'), findsOneWidget);
      expect(find.text('Unsaved changes'), findsNothing);
    });

    testWidgets('a discarded edit leaves the saved day open, not none', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_pushDay()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');
      await tester.tap(find.byTooltip('Remove exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      // Closing the editor outright would leave a desktop-width window
      // saying "No days yet" beside a plan with a day in it.
      tester.view.physicalSize = const Size(1400, 1200);
      await tester.pumpAndSettle();
      expect(find.text('No days yet'), findsNothing);
      expect(find.text('Bench Press'), findsOneWidget);
      expect(find.text('Unsaved changes'), findsNothing);
    });

    testWidgets('deleting a day from its editor returns to the list', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      );
      await _pump(tester, repository, size: _phone);
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');

      await tester.tap(find.byTooltip('Delete day'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete day'));
      await tester.pumpAndSettle();

      expect(repository.deletedWorkoutIds, ['workout-1']);
      expect(find.text('Save day'), findsNothing);
      expect(find.text('Push Day deleted'), findsOneWidget);
      // Its own delete, so no notice that it vanished.
      expect(find.textContaining('no longer in this plan'), findsNothing);
      expect(find.text('No days yet'), findsOneWidget);
    });

    testWidgets('a refresh that removes the open day closes its editor', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      );
      await _pump(tester, repository, size: _phone);
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');

      // Deleted on another device; the console hears and re-reads.
      repository.clientWorkouts.clear();
      final pane = tester.state(
        find.byType(WorkoutBuilderScreen, skipOffstage: false),
      ) as LiveRefreshPane;
      pane.refreshLive();
      await tester.pumpAndSettle();

      expect(find.text('Save day'), findsNothing);
      expect(
        find.text('Push Day is no longer in this plan.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'widening the window hands an unsaved edit to the desktop editor',
      (tester) async {
        await _pump(
          tester,
          FakeTrainerConsoleRepository(
            rosterWithStats: [fakeRosterEntry()],
            workoutSummary: _summaryWithPlan(),
            clientWorkouts: [_pushDay()],
          ),
          size: _phone,
        );
        await tester.pumpAndSettle();
        await _openDay(tester, 'Push Day');
        await tester.tap(find.byTooltip('Remove exercise'));
        await tester.pumpAndSettle();

        tester.view.physicalSize = const Size(1400, 1200);
        await tester.pumpAndSettle();

        // No discard prompt: the edit isn't being left, only moved.
        expect(find.text('Discard changes?'), findsNothing);
        expect(find.byType(BackButton), findsNothing);
        expect(find.text('Unsaved changes'), findsOneWidget);
        expect(find.text('Bench Press'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Save day'), findsOneWidget);
      },
    );

    testWidgets('back while a save is in flight waits for it, offering no discard', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      );
      await _pump(tester, repository, size: _phone);
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');
      await tester.tap(find.byTooltip('Remove exercise'));
      await tester.pumpAndSettle();

      final write = Completer<void>();
      repository.writeGate = write;
      await tester.tap(find.widgetWithText(FilledButton, 'Save day'));
      await tester.pump();

      // The edit is already on its way; "discard" would be a promise the
      // app couldn't keep.
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.widgetWithText(AppBar, 'Push Day'), findsOneWidget);

      write.complete();
      await tester.pumpAndSettle();
      expect(repository.savedWorkouts, hasLength(1));
      expect(find.text('Push Day saved'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Push Day'), findsOneWidget);
    });

    testWidgets('a double tap opens the day once', (tester) async {
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_pushDay()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Push Day'));
      await tester.tap(find.text('Push Day'), warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
      expect(find.text('Save day'), findsNothing);
    });

    testWidgets(
      'deleting one of two days, then widening, offers the other day',
      (tester) async {
        await _pump(
          tester,
          FakeTrainerConsoleRepository(
            rosterWithStats: [fakeRosterEntry()],
            workoutSummary: _summaryWithPlan(),
            clientWorkouts: [_pushDay(), _pullDay()],
          ),
          size: _phone,
        );
        await tester.pumpAndSettle();
        await _openDay(tester, 'Push Day');
        await tester.tap(find.byTooltip('Delete day'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete day'));
        await tester.pumpAndSettle();

        tester.view.physicalSize = const Size(1400, 1200);
        await tester.pumpAndSettle();
        expect(find.text('No days yet'), findsNothing);
        expect(find.text('Choose a day'), findsOneWidget);
        expect(find.widgetWithText(ChoiceChip, 'Pull Day'), findsOneWidget);
      },
    );

    testWidgets('a failed refresh shows on the day editor too', (tester) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        workoutSummary: _summaryWithPlan(),
        clientWorkouts: [_pushDay()],
      );
      await _pump(tester, repository, size: _phone);
      await tester.pumpAndSettle();
      await _openDay(tester, 'Push Day');

      repository.throwOnWorkoutSummary = true;
      (tester.state(find.byType(WorkoutBuilderScreen, skipOffstage: false))
              as LiveRefreshPane)
          .refreshLive();
      await tester.pumpAndSettle();

      // The builder's own notice is under the page; this one is on it.
      expect(find.byKey(const ValueKey('refresh-failed')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Push Day'), findsOneWidget);
      expect(find.text('Bench Press'), findsOneWidget);
    });

    testWidgets('a day card is one button to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        FakeTrainerConsoleRepository(
          rosterWithStats: [fakeRosterEntry()],
          workoutSummary: _summaryWithPlan(),
          clientWorkouts: [_pushDay()],
        ),
        size: _phone,
      );
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Edit Push Day'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Edit Push Day')),
        isSemantics(
          label: 'Edit Push Day',
          value: '1 exercise · 60 min · Intermediate. Bench Press',
          isButton: true,
          hasTapAction: true,
        ),
      );
      // Not read a second time from the card's own text.
      expect(find.bySemanticsLabel('Push Day'), findsNothing);
      semantics.dispose();
    });
  });
}

const _phone = Size(390, 844);

/// Opens [dayName] from the phone's day list in its full-screen editor.
Future<void> _openDay(WidgetTester tester, String dayName) async {
  await tester.tap(find.text(dayName));
  await tester.pumpAndSettle();
}
