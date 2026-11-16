import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/programmes_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1200),
  Locale locale = const Locale('en'),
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
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProgrammesScreen(repository: repository),
      ),
    ),
  );
}

ClientWorkoutExercise _exercise(String name, {bool missing = false}) =>
    ClientWorkoutExercise(
      id: 'we-$name',
      exerciseId: 'ex-$name',
      exerciseName: missing ? '' : name,
      exerciseMissing: missing,
      sets: const [
        ClientWorkoutSet(id: 's1', setNumber: 1, targetReps: '8-12'),
        ClientWorkoutSet(id: 's2', setNumber: 2, targetReps: '8-12'),
      ],
    );

Programme _block({bool missingExercise = false}) => Programme(
  id: 'prog-1',
  name: 'Strength Block',
  description: 'Four weeks',
  days: [
    ClientWorkout(
      id: 'day-push',
      name: 'Push Day',
      difficulty: 1,
      estimatedDurationMinutes: 60,
      planIds: const [],
      exercises: [
        _exercise('Bench Press'),
        if (missingExercise) _exercise('Sled', missing: true),
      ],
    ),
    const ClientWorkout(
      id: 'day-pull',
      name: 'Pull Day',
      difficulty: 1,
      estimatedDurationMinutes: 60,
      planIds: [],
      exercises: [],
    ),
  ],
);

FakeTrainerConsoleRepository _repo({
  List<Programme>? programmes,
  List<TrainerRosterEntry>? roster,
}) => FakeTrainerConsoleRepository(
  rosterWithStats: roster ?? [fakeRosterEntry()],
  programmes: programmes ?? [_block()],
  exerciseLibrary: const [
    ClientExerciseOption(id: 'ex-Bench Press', name: 'Bench Press', isTrainerOwned: false),
  ],
);

void main() {

  group('building a programme', () {

    testWidgets('a programme without a name is not created', (tester) async {
      final repository = _repo(programmes: const []);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.text('New programme'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(find.text('Give the programme a name.'), findsOneWidget);
      expect(repository.programmeSaves, isEmpty);
    });

    testWidgets('leaving a day with unsaved edits asks first', (tester) async {
      await _pump(tester, _repo());
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Day name'), 'Changed');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pull Day'));
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'Day name'), findsOneWidget);
    });

    testWidgets('deleting a programme asks first, and says which stays with clients', (
      tester,
    ) async {
      final repository = _repo();
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete programme'));
      await tester.pumpAndSettle();
      expect(find.textContaining('keep their copy'), findsOneWidget);
      expect(repository.deletedProgrammeIds, isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Delete programme'));
      await tester.pumpAndSettle();

      expect(repository.deletedProgrammeIds, ['prog-1']);
      expect(find.text('No programmes yet'), findsOneWidget);
    });
  });

  group('assigning', () {
    final two = [
      fakeRosterEntry(),
      fakeRosterEntry(id: 'client-2', name: 'Priya Nair'),
    ];

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.text('Assign to clients'));
      await tester.pumpAndSettle();
    }

    testWidgets('the active client starts ticked, and the plan becomes theirs by default', (
      tester,
    ) async {
      final repository = _repo(roster: two);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value,
        isTrue,
      );
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).last).value,
        isFalse,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      final assigned = repository.assigned.single;
      expect(assigned.clientId, 'client-1');
      expect(assigned.makeActive, isTrue);
      expect(find.text('Assigned'), findsOneWidget);
    });

  });

}
