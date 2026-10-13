import 'package:flutter_test/flutter_test.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_draft.dart';

ClientWorkout _day({int? superset, bool missing = false}) => ClientWorkout(
  id: 'day-1',
  name: 'Push',
  description: null,
  difficulty: 1,
  estimatedDurationMinutes: 60,
  planIds: const [],
  exercises: [
    ClientWorkoutExercise(
      id: 'we-1',
      exerciseId: 'ex-bench',
      exerciseName: 'Bench Press',
      notes: ' pause the first rep ',
      supersetGroupId: superset,
      exerciseMissing: missing,
      sets: const [
        ClientWorkoutSet(id: 's1', setNumber: 1, targetReps: '8-12'),
        ClientWorkoutSet(id: 's2', setNumber: 2, targetReps: '  '),
      ],
    ),
  ],
);

void main() {
  group('sending a day', () {
    test('keeps the superset group of every entry', () {
      // A save sends the whole day, and an entry sent without its group is an
      // entry taken out of it: the builder used to drop the field, so every
      // save cleared the supersets a client had.
      final draft = WorkoutDraft.fromExisting(_day(superset: 2));

      expect(draft.toExerciseRequests().single.supersetGroupId, 2);
      expect(draft.toExerciseRequests().single.toJson()['supersetGroupId'], 2);
    });

    test('trims notes and reps, drops blank reps, and keeps the entry id', () {
      final request = WorkoutDraft.fromExisting(_day()).toExerciseRequests().single;

      expect(request.id, 'we-1');
      expect(request.exerciseId, 'ex-bench');
      expect(request.notes, 'pause the first rep');
      expect(request.targetReps, ['8-12']);
    });

    test('sends a blank note as no note', () {
      final draft = WorkoutDraft.fromExisting(_day())..exercises.single.notes = '   ';

      expect(draft.toExerciseRequests().single.notes, isNull);
    });
  });

  group('editing', () {
    test('adds, moves and removes exercises, ignoring indexes that are not there', () {
      final draft = WorkoutDraft.fromExisting(_day())
        ..addExercise(
          const ClientExerciseOption(
            id: 'ex-row',
            name: 'Cable Row',
            isTrainerOwned: false,
          ),
        );
      expect(draft.exercises.map((e) => e.exerciseName), ['Bench Press', 'Cable Row']);
      expect(draft.exercises.last.sets.single.targetReps, '10');

      draft.moveExercise(0, 1);
      expect(draft.exercises.map((e) => e.exerciseName), ['Cable Row', 'Bench Press']);

      draft.moveExercise(0, 5); // off the end: nothing moves
      draft.removeExercise(9); // not there: nothing goes
      expect(draft.exercises, hasLength(2));

      draft.removeExercise(0);
      expect(draft.exercises.single.exerciseName, 'Bench Press');
    });

    test('adds, edits and removes sets, ignoring indexes that are not there', () {
      final draft = WorkoutDraft.fromExisting(_day());

      draft.addSet(0);
      draft.updateSetReps(0, 2, '6');
      draft.removeSet(0, 0);
      draft.addSet(4); // no such exercise
      draft.updateSetReps(0, 9, 'x'); // no such set
      draft.removeSet(3, 0);

      expect(draft.exercises.single.sets.map((s) => s.targetReps), ['  ', '6']);
    });

    test('a note is carried on the entry it was typed under', () {
      final draft = WorkoutDraft.fromExisting(_day())..updateExerciseNote(0, 'slow');
      draft.updateExerciseNote(3, 'nobody');

      expect(draft.exercises.single.notes, 'slow');
    });
  });

  group('unsaved changes', () {
    test('a day is the same content as a copy of itself', () {
      expect(WorkoutDraft.fromExisting(_day()).sameContentAs(WorkoutDraft.fromExisting(_day())), isTrue);
    });

    test('a changed rep, note, name or set count is not', () {
      WorkoutDraft changed(void Function(WorkoutDraft) edit) {
        final copy = WorkoutDraft.fromExisting(_day());
        edit(copy);
        return copy;
      }

      final saved = WorkoutDraft.fromExisting(_day());
      expect(saved.sameContentAs(changed((d) => d.updateSetReps(0, 0, '5'))), isFalse);
      expect(saved.sameContentAs(changed((d) => d.updateExerciseNote(0, 'x'))), isFalse);
      expect(saved.sameContentAs(changed((d) => d.name = 'Pull')), isFalse);
      expect(saved.sameContentAs(changed((d) => d.addSet(0))), isFalse);
    });

    test('a missing description and an empty one are the same content', () {
      final a = WorkoutDraft.fromExisting(_day());
      final b = WorkoutDraft.fromExisting(_day())..description = '';

      expect(a.sameContentAs(b), isTrue);
    });
  });

  test('an exercise the server flags as gone is marked missing', () {
    final draft = WorkoutDraft.fromExisting(_day(missing: true));

    expect(draft.exercises.single.isMissing, isTrue);
  });
}
