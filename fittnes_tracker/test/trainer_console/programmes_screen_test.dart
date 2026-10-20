import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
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
  group('the four states', () {
    testWidgets('a library that is loading shows a skeleton, not an empty list', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repository = _repo()..gate = gate;
      await _pump(tester, repository);
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Strength Block'), findsNothing);
      expect(find.text('No programmes yet'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Strength Block'), findsWidgets);
    });

    testWidgets('a library that could not be read offers to try again', (tester) async {
      final repository = _repo()..throwOnProgrammes = true;
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      expect(find.text('Could not load your programmes. Try again.'), findsOneWidget);

      repository.throwOnProgrammes = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Strength Block'), findsWidgets);
    });

    testWidgets('an empty library says how to start', (tester) async {
      await _pump(tester, _repo(programmes: const []));
      await tester.pumpAndSettle();

      expect(find.text('No programmes yet'), findsOneWidget);
      expect(find.text('New programme'), findsOneWidget);
    });

    testWidgets('a programme opens beside the list, on its first day', (tester) async {
      await _pump(tester, _repo());
      await tester.pumpAndSettle();

      expect(find.text('Assign to clients'), findsOneWidget);
      expect(find.text('Bench Press'), findsWidgets);
      // The day editor, the same one the Workout Builder uses.
      expect(find.widgetWithText(TextFormField, 'Day name'), findsOneWidget);
    });
  });

  group('building a programme', () {
    testWidgets('a new programme is created from its name and opened', (tester) async {
      final repository = _repo(programmes: const []);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.tap(find.text('New programme'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Programme name'), 'Hypertrophy');
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(repository.programmeSaves.single.name, 'Hypertrophy');
      expect(find.text('Hypertrophy'), findsWidgets);
      expect(find.textContaining('created'), findsOneWidget);
      // No days yet: it offers the first one.
      expect(find.text('No days yet'), findsOneWidget);
    });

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

    testWidgets('saving a day sends the whole programme', (tester) async {
      final repository = _repo();
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Day name'), 'Push Day (heavy)');
      await tester.tap(find.text('Save day'));
      await tester.pumpAndSettle();

      final sent = repository.programmeSaves.single;
      expect(sent.days.map((d) => d.name), ['Push Day (heavy)', 'Pull Day']);
      expect(find.textContaining('saved'), findsOneWidget);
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

    testWidgets('an exercise that was deleted is marked, not hidden', (tester) async {
      await _pump(tester, _repo(programmes: [_block(missingExercise: true)]));
      await tester.pumpAndSettle();

      expect(find.text('Deleted exercise'), findsOneWidget);
      expect(find.text('Swap it before assigning'), findsOneWidget);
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

    testWidgets('each client gets the schedule picked for them, and one can be used for all', (
      tester,
    ) async {
      final repository = _repo(roster: two);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.byType(CheckboxListTile).last);
      await tester.pumpAndSettle();
      // Every ticked client starts on Free choice.
      expect(find.widgetWithText(TextButton, 'Free choice'), findsNWidgets(2));

      await tester.tap(find.widgetWithText(TextButton, 'Free choice').first);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Cycle')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use for all selected'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Cycle · 7 days · 12 wk'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(repository.assigned.map((a) => a.schedule!.isFreeChoice), [false, false]);
    });

    testWidgets('one programme goes to every client that is ticked', (tester) async {
      final repository = _repo(roster: two);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.byType(CheckboxListTile).last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(repository.assigned.map((a) => a.clientId), ['client-1', 'client-2']);
      expect(repository.assigned[0].planId, isNot(repository.assigned[1].planId));
      expect(find.text('Assigned'), findsNWidgets(2));
    });

    testWidgets('it can be left off as their current plan', (tester) async {
      final repository = _repo(roster: two);
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.text('Make it their current plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(repository.assigned.single.makeActive, isFalse);
    });

    testWidgets('a client it failed for says why, and sending again names the same copy', (
      tester,
    ) async {
      final repository = _repo(roster: two)
        ..assignFailure = Exception('boom');
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(find.text('Could not assign the programme. Try again.'), findsOneWidget);
      expect(find.text('Assigned'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(repository.assigned, hasLength(2));
      expect(find.text('Assigned'), findsOneWidget);
      expect(find.text('Could not assign the programme. Try again.'), findsNothing);
    });

    testWidgets('a programme that names a deleted exercise is not assigned, and says so', (
      tester,
    ) async {
      final repository = _repo(roster: two)
        ..assignFailure = const WorkoutSaveException(
          WorkoutSaveFailure.unknownExercise,
        );
      await _pump(tester, repository);
      await tester.pumpAndSettle();

      await openSheet(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Assign'));
      await tester.pumpAndSettle();

      expect(find.textContaining('no longer exists'), findsOneWidget);
    });
  });

  // Whether a label wraps is decided by the real fonts, which a widget test
  // doesn't have — its glyphs are all one em wide — so that check is the
  // browser's (`e2e/tests/text-wrap.spec.ts`, docs/text-wrap-check.md). What a
  // widget test can say is that nothing overflows even then, in the language
  // that runs longest.
  group('German at 360 dp', () {
    const narrow = Size(360, 740);
    const german = Locale('de');

    testWidgets('the library, a programme and the assign sheet do not overflow', (
      tester,
    ) async {
      final roster = [
        fakeRosterEntry(),
        fakeRosterEntry(id: 'client-2', name: 'Priya Nair-Wohlgemuth-Schmidt'),
      ];
      await _pump(tester, _repo(roster: roster), size: narrow, locale: german);
      await tester.pumpAndSettle();
      expect(find.text('Neues Programm'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();
      expect(find.text('Klienten zuweisen'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Klienten zuweisen'));
      await tester.pumpAndSettle();
      expect(find.text('Als aktuellen Plan setzen'), findsOneWidget);
      expect(find.text('Priya Nair-Wohlgemuth-Schmidt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('phone width (390x844)', () {
    const phone = Size(390, 844);

    testWidgets('the library is a list, and a programme opens on a page of its own', (
      tester,
    ) async {
      await _pump(tester, _repo(), size: phone);
      await tester.pumpAndSettle();

      expect(find.text('Strength Block'), findsOneWidget);
      expect(find.text('Assign to clients'), findsNothing);

      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();

      expect(find.text('Assign to clients'), findsOneWidget);
      expect(find.text('Push Day'), findsOneWidget);
      expect(find.text('Pull Day'), findsOneWidget);
    });

    testWidgets('a day opens on its own page, with room for its exercises', (tester) async {
      await _pump(tester, _repo(), size: phone);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();

      expect(find.text('Bench Press'), findsOneWidget);
      expect(find.text('Save day'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Pull Day'), findsOneWidget);
    });

    testWidgets('going back from a programme returns to the list', (tester) async {
      await _pump(tester, _repo(), size: phone);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Assign to clients'), findsNothing);
      expect(find.text('Strength Block'), findsOneWidget);
    });

    testWidgets('a programme is one button to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, _repo(), size: phone);
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Strength Block'),
        findsOneWidget,
        reason: 'one node for the tile, not its texts as well',
      );
      semantics.dispose();
    });
  });
}
