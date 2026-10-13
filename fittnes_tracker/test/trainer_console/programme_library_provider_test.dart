import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_library_provider.dart';

import 'fakes.dart';

ClientWorkout _day(
  String id,
  String name, {
  List<ClientWorkoutExercise> exercises = const [],
}) => ClientWorkout(
  id: id,
  name: name,
  difficulty: 1,
  estimatedDurationMinutes: 60,
  planIds: const [],
  exercises: exercises,
);

ClientWorkoutExercise _exercise(
  String id,
  String name, {
  List<String> reps = const ['8-12', '8-12'],
  int? superset,
  String? notes,
}) => ClientWorkoutExercise(
  id: id,
  exerciseId: 'ex-$name',
  exerciseName: name,
  notes: notes,
  supersetGroupId: superset,
  sets: [
    for (var i = 0; i < reps.length; i++)
      ClientWorkoutSet(id: '$id-$i', setNumber: i + 1, targetReps: reps[i]),
  ],
);

Programme _block() => Programme(
  id: 'prog-1',
  name: 'Strength Block',
  description: 'Four weeks',
  days: [
    _day(
      'day-push',
      'Push',
      exercises: [
        // Reps kept as they are, blanks included: saving another day must not
        // tidy this one.
        _exercise('we-1', 'Bench', reps: ['5', ' ', '3'], superset: 2, notes: ' slow '),
      ],
    ),
    _day('day-pull', 'Pull', exercises: [_exercise('we-2', 'Row')]),
  ],
);

FakeTrainerConsoleRepository _repo({List<Programme>? programmes}) =>
    FakeTrainerConsoleRepository(
      programmes: programmes ?? [_block()],
      exerciseLibrary: const [
        ClientExerciseOption(id: 'ex-Bench', name: 'Bench', isTrainerOwned: false),
        ClientExerciseOption(id: 'ex-Row', name: 'Row', isTrainerOwned: false),
      ],
    );

DioException _answered(int status) {
  final options = RequestOptions(path: 'api/TrainerConsole/programmes');
  return DioException(
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status),
  );
}

void main() {
  group('the library', () {
    test('lists the programmes by name, and the exercises they may use', () async {
      final repository = _repo(
        programmes: [
          const Programme(id: 'b', name: 'beta', description: '', days: []),
          const Programme(id: 'a', name: 'Alpha', description: '', days: []),
        ],
      );
      final library = ProgrammeLibraryProvider(repository: repository);

      await library.load();

      expect(library.hasLoaded, isTrue);
      expect(library.programmes.map((p) => p.name), ['Alpha', 'beta']);
      expect(library.exerciseLibrary, hasLength(2));
    });

    test('a library that could not be read says so, and can be read again', () async {
      final repository = _repo()..throwOnProgrammes = true;
      final library = ProgrammeLibraryProvider(repository: repository);

      await library.load();
      expect(library.hasLoaded, isFalse);
      expect(library.error, ConsoleError.loadProgrammes);

      repository.throwOnProgrammes = false;
      await library.load();
      expect(library.hasLoaded, isTrue);
      expect(library.error, isNull);
    });
  });

  group('opening a programme', () {
    test('reads it and opens its first day', () async {
      final library = ProgrammeLibraryProvider(repository: _repo());
      await library.load();

      await library.selectProgramme('prog-1');

      expect(library.programme?.name, 'Strength Block');
      expect(library.selectedDayId, 'day-push');
      expect(library.draft?.name, 'Push');
      expect(library.isDraftDirty, isFalse);
    });

    test('closing it takes the draft with it', () async {
      final library = ProgrammeLibraryProvider(repository: _repo());
      await library.load();
      await library.selectProgramme('prog-1');

      library.closeProgramme();

      expect(library.selectedProgrammeId, isNull);
      expect(library.draft, isNull);
    });

    test('only the programme asked for last is shown', () async {
      final gate = Completer<void>();
      final repository = _repo(
        programmes: [
          _block(),
          const Programme(id: 'prog-2', name: 'Other', description: '', days: []),
        ],
      );
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      repository.gate = gate;
      final first = library.selectProgramme('prog-1');
      repository.gate = null;
      await library.selectProgramme('prog-2');
      gate.complete();
      await first;

      expect(library.programme?.id, 'prog-2');
      expect(library.selectedProgrammeId, 'prog-2');
    });
  });

  group('saving a day', () {
    Future<(ProgrammeLibraryProvider, FakeTrainerConsoleRepository)> open() async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');
      return (library, repository);
    }

    test('sends the whole programme, the other days exactly as they were', () async {
      final (library, repository) = await open();
      library.updateDayName('Push (heavy)');

      expect(await library.saveDraft(), isTrue);

      final sent = repository.programmeSaves.single;
      expect(sent.programmeId, 'prog-1');
      expect(sent.name, 'Strength Block');
      expect(sent.days.map((d) => d.name), ['Push (heavy)', 'Pull']);
      expect(sent.days.map((d) => d.id), ['day-push', 'day-pull']);
      // Pull was not touched, so it is not tidied or re-ordered either.
      expect(sent.days[1].exercises.single.targetReps, ['8-12', '8-12']);
    });

    test('keeps a superset group and the blank reps of a day it did not edit', () async {
      final (library, repository) = await open();
      await library.selectProgramme('prog-1');
      library.selectDay(library.days[1]);
      library.updateDayName('Pull (edited)');

      await library.saveDraft();

      final push = repository.programmeSaves.single.days[0];
      expect(push.exercises.single.supersetGroupId, 2);
      expect(push.exercises.single.targetReps, ['5', ' ', '3']);
      expect(push.exercises.single.notes, ' slow ');
    });

    test('a new day goes last, and is the one that stays open', () async {
      final (library, repository) = await open();
      library.selectDay(null);
      library.updateDayName('Legs');

      expect(await library.saveDraft(), isTrue);

      final sent = repository.programmeSaves.single;
      expect(sent.days.map((d) => d.name), ['Push', 'Pull', 'Legs']);
      expect(sent.days.last.id, isNull);
      expect(library.days.map((d) => d.name), ['Push', 'Pull', 'Legs']);
      expect(library.draft?.name, 'Legs');
      expect(library.selectedDayId, library.days.last.id);
      expect(library.draft?.isNew, isFalse);
      expect(library.isDraftDirty, isFalse);
    });

    test('a day without a name is refused before anything is sent', () async {
      final (library, repository) = await open();
      library.updateDayName('   ');

      expect(await library.saveDraft(), isFalse);

      expect(library.dayError, ConsoleError.workoutNameRequired);
      expect(repository.programmeSaves, isEmpty);
    });

    test('the list shows the programme as saved', () async {
      final (library, _) = await open();
      library.selectDay(null);
      library.updateDayName('Legs');

      await library.saveDraft();

      expect(library.programmes.single.dayCount, 3);
    });

    test('a failed save leaves the draft as the trainer left it', () async {
      final (library, repository) = await open();
      library.updateDayName('Push (heavy)');
      repository.programmeWriteFailure = _answered(500);

      expect(await library.saveDraft(), isFalse);

      expect(library.dayError, ConsoleError.saveWorkout);
      expect(library.draft?.name, 'Push (heavy)');
      expect(library.isDraftDirty, isTrue);
      // What the server last confirmed is still what writes are built from.
      expect(library.programme?.days.first.name, 'Push');
      expect(library.isSavingDay, isFalse);
    });

    test('says why when the licence has lapsed, or an exercise is gone', () async {
      final (library, repository) = await open();
      library.updateDayName('Push (heavy)');

      repository.programmeWriteFailure = _answered(402);
      await library.saveDraft();
      expect(library.dayError, ConsoleError.licenceLapsed);

      repository.programmeWriteFailure = const WorkoutSaveException(
        WorkoutSaveFailure.unknownExercise,
      );
      await library.saveDraft();
      expect(library.dayError, ConsoleError.unknownExercise);
    });

    test('two saves in a row are each built from what the first confirmed', () async {
      final (library, repository) = await open();
      library.updateDayName('Push (heavy)');
      await library.saveDraft();

      library.selectDay(library.days[1]);
      library.updateDayName('Pull (heavy)');
      await library.saveDraft();

      // The second body carries the first's day: built from the programme the
      // server confirmed, not from the one that was open when the page loaded.
      expect(repository.programmeSaves.last.days.map((d) => d.name), [
        'Push (heavy)',
        'Pull (heavy)',
      ]);
    });

    test('only one write runs at a time', () async {
      final gate = Completer<void>();
      final (library, repository) = await open();
      repository.writeGate = gate;
      library.updateDayName('Push (heavy)');

      final first = library.saveDraft();
      expect(library.isSavingDay, isTrue);
      // A second save asked for meanwhile would be built from the same stale
      // programme and take the first one's day back out.
      expect(await library.saveDraft(), isFalse);
      expect(await library.deleteCurrentDay(), isFalse);

      gate.complete();
      expect(await first, isTrue);
      expect(repository.programmeSaves, hasLength(1));
      expect(library.isSavingDay, isFalse);
    });
  });

  group('deleting a day', () {
    test('sends the programme without it, and closes the editor', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');

      expect(await library.deleteCurrentDay(), isTrue);

      expect(repository.programmeSaves.single.days.map((d) => d.name), ['Pull']);
      expect(library.days.map((d) => d.name), ['Pull']);
      expect(library.draft, isNull);
      expect(library.isDeletingDay, isFalse);
    });

    test('a failed delete keeps the day', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');
      repository.programmeWriteFailure = _answered(500);

      expect(await library.deleteCurrentDay(), isFalse);

      expect(library.dayError, ConsoleError.deleteWorkout);
      expect(library.days, hasLength(2));
      expect(library.draft?.name, 'Push');
    });
  });

  group('the draft', () {
    test('an edit is unsaved changes, and discarding it goes back to the saved day', () async {
      final library = ProgrammeLibraryProvider(repository: _repo());
      await library.load();
      await library.selectProgramme('prog-1');

      library.updateDayName('Changed');
      expect(library.isDraftDirty, isTrue);

      library.discardDraftEdits();
      expect(library.draft?.name, 'Push');
      expect(library.isDraftDirty, isFalse);
      expect(library.draftRevision, 1, reason: 'the fields are built again');
    });

    test('an exercise created for the picker is offered at once', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      final created = await library.createExercise('  Sled Push ');

      expect(created?.isTrainerOwned, isTrue);
      expect(repository.createdLibraryExercises, ['Sled Push']);
      expect(library.exerciseLibrary.first.name, 'Sled Push');
    });

    test('an exercise with no name is not created', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      expect(await library.createExercise('  '), isNull);

      expect(library.dayError, ConsoleError.exerciseNameRequired);
      expect(repository.createdLibraryExercises, isEmpty);
    });
  });

  group('the programme itself', () {
    test('a new one is listed by name, and opened', () async {
      final repository = _repo(programmes: const []);
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      expect(
        await library.createProgramme(name: ' Hypertrophy ', description: ' 6 weeks '),
        isTrue,
      );

      expect(library.programmes.single.name, 'Hypertrophy');
      expect(library.selectedProgrammeId, repository.programmes.single.id);
      expect(library.programme?.description, '6 weeks');
      expect(library.days, isEmpty);
    });

    test('a programme with no name is refused before anything is sent', () async {
      final repository = _repo(programmes: const []);
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      expect(await library.createProgramme(name: ' '), isFalse);

      expect(library.writeError, ConsoleError.programmeNameRequired);
      expect(repository.programmeSaves, isEmpty);
    });

    test('a create that may have reached the server is retried under the same id', () async {
      final timeout = DioException(
        requestOptions: RequestOptions(path: 'api/TrainerConsole/programmes'),
        type: DioExceptionType.receiveTimeout,
      );
      final repository = _repo(programmes: const []);
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      repository.programmeWriteFailure = timeout;
      expect(await library.createProgramme(name: 'Block'), isFalse);
      expect(await library.createProgramme(name: 'Block'), isTrue);

      expect(repository.programmeSaves[1].programmeId, repository.programmeSaves[0].programmeId);
      expect(library.programmes, hasLength(1));
    });

    test('a refused create is retried under a new one', () async {
      final repository = _repo(programmes: const []);
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();

      repository.programmeWriteFailure = _answered(409);
      await library.createProgramme(name: 'Block');
      await library.createProgramme(name: 'Block');

      expect(repository.programmeSaves[1].programmeId, isNot(repository.programmeSaves[0].programmeId));
    });

    test('renaming sends every day as the server holds it', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');

      expect(await library.updateDetails(name: 'Strength Block 2', description: ''), isTrue);

      final sent = repository.programmeSaves.single;
      expect(sent.name, 'Strength Block 2');
      expect(sent.days.map((d) => d.id), ['day-push', 'day-pull']);
      expect(library.programmes.single.name, 'Strength Block 2');
    });

    test('deleting it takes it off the list and closes it, and is done being busy', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');

      expect(await library.deleteProgramme(), isTrue);

      expect(repository.deletedProgrammeIds, ['prog-1']);
      expect(library.programmes, isEmpty);
      expect(library.selectedProgrammeId, isNull);
      // Closing the programme moved the library on from the one the write ran
      // in; the busy flag still has to be let go of.
      expect(library.isDeletingProgramme, isFalse);
    });

    test('a failed delete keeps the programme and says why', () async {
      final repository = _repo();
      final library = ProgrammeLibraryProvider(repository: repository);
      await library.load();
      await library.selectProgramme('prog-1');
      repository.programmeWriteFailure = _answered(402);

      expect(await library.deleteProgramme(), isFalse);

      expect(library.writeError, ConsoleError.licenceLapsed);
      expect(library.programmes, hasLength(1));
      expect(library.selectedProgrammeId, 'prog-1');
      expect(library.isDeletingProgramme, isFalse);
    });
  });
}
