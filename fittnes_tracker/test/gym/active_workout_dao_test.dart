// `show Value` rather than the whole library: drift exports an `isNull` of
// its own that collides with the matcher of the same name from flutter_test.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// What the active workout writes and reads, tested without a screen. Before
/// these lived in the DAOs the only way to reach them was to pump the whole
/// 3,000-line widget (`next_set_saves_test.dart` still does, for the part that
/// is about the widget: when a save starts and what it reads from the fields).
/// The invariants here are the sync docs': a replace is one transaction
/// (`docs/sync-concurrent-runs.md` §3) and a write to a synced row marks it for
/// pushing by itself (`docs/sync-architecture.md`).
void main() {
  late AppDatabase db;
  late int exerciseId;
  late int workoutId;
  late int weId;
  late int sessionId;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    exerciseId = await _exercise(db, 'Back Squat');
    workoutId = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: 'Legs', difficulty: 1));
    weId = await _slot(db, workoutId, exerciseId, 0);
    sessionId = await _session(db, workoutId, DateTime(2026, 10, 5));
  });
  tearDown(() => db.close());

  LoggedSetInput set(int number, double weight, int reps) => LoggedSetInput(
    setNumber: number,
    weight: weight,
    reps: reps,
    setType: 0,
    side: 0,
  );

  Future<int> save({
    int? entryId,
    String? notes,
    required List<LoggedSetInput> sets,
  }) => db.scheduledWorkoutExerciseDao.saveLoggedExercise(
    scheduledWorkoutId: sessionId,
    workoutExerciseId: weId,
    scheduledExerciseId: entryId,
    notes: notes,
    sets: sets,
  );

  Future<List<ScheduledWorkoutExerciseTableData>> entries() =>
      db.select(db.scheduledWorkoutExerciseTable).get();

  group('saveLoggedExercise', () {
    test('makes the entry on the first save and replaces its sets on the next',
        () async {
      final id = await save(notes: 'felt heavy', sets: [
        set(1, 100, 5),
        set(2, 100, 5),
      ]);
      expect(
        (await db.scheduledWorkoutExerciseDao.loggedSetsOf(id)).map((s) => s.setNumber),
        [1, 2],
      );

      // Set 2 cleared, set 1 corrected, the note removed.
      final again = await save(entryId: id, notes: null, sets: [set(1, 102.5, 5)]);

      expect(again, id);
      final sets = await db.scheduledWorkoutExerciseDao.loggedSetsOf(id);
      expect(sets.map((s) => (s.setNumber, s.weight, s.reps)), [(1, 102.5, 5)]);
      expect((await entries()).single.notes, isNull);
    });

    test('two first saves that do not know the entry make one entry, not two',
        () async {
      // The shape the screen's guard exists for: both start from "no entry
      // yet", and neither may insert a row the other can't see.
      await Future.wait([
        save(sets: [set(1, 100, 5), set(2, 100, 5)]),
        save(sets: [set(1, 100, 5), set(2, 100, 5)]),
      ]);

      final entry = (await entries()).single;
      final sets = await db.scheduledWorkoutExerciseDao.loggedSetsOf(entry.id);
      // Two saves of the same log are that log, not twice that log.
      expect(sets.map((s) => s.setNumber), [1, 2]);
    });

    test('a failure part-way leaves the sets it was replacing in place', () async {
      final id = await save(sets: [set(1, 100, 5), set(2, 100, 5)]);
      // Refuses the second insert of the next save, after the delete ran.
      await db.customStatement(
        'CREATE TRIGGER refuse_set_99 BEFORE INSERT ON workout_set_table '
        "WHEN NEW.set_number = 99 BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );

      await expectLater(
        save(entryId: id, sets: [set(1, 105, 5), set(99, 105, 5)]),
        throwsA(anything),
      );

      // Not an exercise with no sets: the delete was rolled back with it.
      final sets = await db.scheduledWorkoutExerciseDao.loggedSetsOf(id);
      expect(sets.map((s) => (s.setNumber, s.weight)), [(1, 100.0), (2, 100.0)]);
    });

    test('re-queues a synced entry whose log it replaces, and leaves the new sets pending',
        () async {
      // The push sends an exercise's whole log whenever any set in it is new
      // (docs/sync-concurrent-runs.md §3), so replacing the log has to mark the
      // entry as well as the rows. Nothing here sets a status: the database does.
      final id = await save(sets: [set(1, 100, 5)]);
      await _markSynced(db, 'scheduled_workout_exercise_table', id);
      expect((await entries()).single.syncStatus, 1);

      await save(entryId: id, sets: [set(1, 100, 6)]);

      expect((await entries()).single.syncStatus, 2);
      expect((await db.scheduledWorkoutExerciseDao.loggedSetsOf(id)).single.syncStatus, 0);
    });
  });

  group('completeSession', () {
    test('marks the session done and stores its notes', () async {
      await db.scheduledWorkoutDao.completeSession(sessionId, notes: 'good day');

      final session = await db.scheduledWorkoutDao.getById(sessionId);
      expect(session.isCompleted, isTrue);
      expect(session.notes, 'good day');
    });

    test('re-queues a synced session and sets no status itself', () async {
      await _markSynced(db, 'scheduled_workout_table', sessionId);

      await db.scheduledWorkoutDao.completeSession(sessionId, notes: null);

      expect((await db.scheduledWorkoutDao.getById(sessionId)).syncStatus, 2);
    });

    test('is never both completed and skipped: completed wins', () async {
      await db.scheduledWorkoutDao.skipWorkout(sessionId);
      await db.scheduledWorkoutDao.completeSession(sessionId, notes: null);
      await db.scheduledWorkoutDao.skipWorkout(sessionId);

      final session = await db.scheduledWorkoutDao.getById(sessionId);
      expect(session.isCompleted, isTrue);
      expect(session.isSkipped, isFalse);
    });
  });

  group('swapExercise', () {
    late int pressId;
    setUp(() async => pressId = await _exercise(db, 'Leg Press'));

    Future<int> swap({int? entryId, int? to = -1}) =>
        db.scheduledWorkoutExerciseDao.swapExercise(
          scheduledWorkoutId: sessionId,
          workoutExerciseId: weId,
          scheduledExerciseId: entryId,
          overrideExerciseId: to == -1 ? pressId : to,
        );

    test('makes the entry with the override when the slot has none', () async {
      final id = await swap();

      final entry = (await entries()).single;
      expect(entry.id, id);
      expect(entry.overrideExerciseId, pressId);
    });

    test('writes the override on the entry it is given and deletes what was logged there',
        () async {
      final id = await save(sets: [set(1, 100, 5)]);

      expect(await swap(entryId: id), id);

      final entry = (await entries()).single;
      expect(entry.overrideExerciseId, pressId);
      // Squat's sets are not Leg Press's, and the screen shows Leg Press empty.
      expect(await db.scheduledWorkoutExerciseDao.loggedSetsOf(id), isEmpty);
    });

    test('swapping back to the planned exercise clears the override', () async {
      final id = await swap();

      await swap(entryId: id, to: null);

      expect((await entries()).single.overrideExerciseId, isNull);
    });

    test('finds the slot\'s entry when it is not told the id, rather than adding a second',
        () async {
      // A save has committed but not yet reported its id back to the screen.
      final id = await save(sets: [set(1, 100, 5)]);

      expect(await swap(), id);

      expect((await entries()).single.overrideExerciseId, pressId);
    });
  });

  group('previousLoggedSets', () {
    final earlier = DateTime(2026, 9, 28);

    Future<(List<WorkoutSetTableData>, String?)> previous({
      int? templateWorkoutId,
      int? workout,
      int? slot,
      int? exercise,
      int position = 0,
    }) => db.scheduledWorkoutExerciseDao.previousLoggedSets(
      currentSessionId: sessionId,
      templateWorkoutId: templateWorkoutId,
      workoutId: workout ?? workoutId,
      before: DateTime(2026, 10, 5),
      workoutExerciseId: slot ?? weId,
      exerciseId: exercise ?? exerciseId,
      exerciseOrderIndex: position,
    );

    test('is empty when the workout has never been done', () async {
      final (sets, note) = await previous();

      expect(sets, isEmpty);
      expect(note, isNull);
    });

    test('is the latest completed earlier session that logged the exercise, with its note',
        () async {
      await _logged(db, workoutId, weId, DateTime(2026, 9, 14), [set(1, 90, 5)], note: 'old');
      await _logged(db, workoutId, weId, earlier, [set(1, 95, 5), set(2, 95, 5)], note: 'last time');

      final (sets, note) = await previous();

      expect(sets.map((s) => s.weight), [95.0, 95.0]);
      expect(note, 'last time');
    });

    test('skips a newer session that did not record the exercise', () async {
      await _logged(db, workoutId, weId, DateTime(2026, 9, 14), [set(1, 90, 5)]);
      // Completed, but the exercise was skipped that day.
      await _logged(db, workoutId, weId, earlier, const []);

      final (sets, _) = await previous();

      expect(sets.single.weight, 90.0);
    });

    test('ignores the session in progress, later ones and unfinished ones', () async {
      await _logged(db, workoutId, weId, DateTime(2026, 10, 12), [set(1, 200, 5)]);
      await _logged(db, workoutId, weId, earlier, [set(1, 80, 5)], completed: false);

      final (sets, _) = await previous();

      expect(sets, isEmpty);
    });

    test('finds an earlier session by workoutId when no template id is stored',
        () async {
      await _logged(db, workoutId, weId, earlier, [set(1, 95, 5)]);

      final (byWorkout, _) = await previous(templateWorkoutId: null);
      expect(byWorkout.single.weight, 95.0);

      // A template id that matches nothing falls back to the workout the same way.
      final (viaFallback, _) = await previous(templateWorkoutId: 9999);
      expect(viaFallback.single.weight, 95.0);
    });

    test('finds the slot by exercise when the earlier session ran a different copy of the workout',
        () async {
      // A trainer's edit gives the client a new workout row (and new slot ids)
      // for the same template. The earlier session logged against the old copy.
      final oldCopy = await db
          .into(db.workoutTable)
          .insert(WorkoutTableCompanion.insert(name: 'Legs', difficulty: 1));
      final oldSlot = await _slot(db, oldCopy, exerciseId, 0);
      await _logged(
        db,
        oldCopy,
        oldSlot,
        earlier,
        [set(1, 95, 5)],
        template: workoutId,
      );

      final (sets, _) = await previous(templateWorkoutId: workoutId);

      expect(sets.single.weight, 95.0);
    });

    test('follows the exercise done, not the slot: a session that swapped it out is skipped',
        () async {
      final pressId = await _exercise(db, 'Leg Press');
      await _logged(db, workoutId, weId, DateTime(2026, 9, 14), [set(1, 90, 5)]);
      // Last time the slot held Leg Press instead.
      await _logged(db, workoutId, weId, earlier, [set(1, 200, 10)], swappedTo: pressId);

      final (squat, _) = await previous();
      expect(squat.single.weight, 90.0);

      // Swapped to Leg Press today, the slot shows Leg Press's last sets.
      final (press, _) = await previous(exercise: pressId);
      expect(press.single.weight, 200.0);
    });

    // The server stores no template id, so a session this device pulled has
    // none and one it made has it. In both tests below last time was made
    // here and the time before was pulled.
    test('walks past a session that swapped the exercise out into one stored without the template id',
        () async {
      final pressId = await _exercise(db, 'Leg Press');
      await _logged(db, workoutId, weId, DateTime(2026, 9, 14), [set(1, 90, 5)]);
      await _logged(db, workoutId, weId, earlier, [set(1, 200, 10)],
          swappedTo: pressId, template: workoutId);

      final (sets, _) = await previous(templateWorkoutId: workoutId);

      expect(sets.single.weight, 90.0);
    });

    test('walks past a session that skipped the exercise into one stored without the template id',
        () async {
      await _logged(db, workoutId, weId, DateTime(2026, 9, 14), [set(1, 90, 5)]);
      await _logged(db, workoutId, weId, earlier, const [], template: workoutId);

      final (sets, _) = await previous(templateWorkoutId: workoutId);

      expect(sets.single.weight, 90.0);
    });

    test('finds the slot by position when its slot was deleted outright', () async {
      final orphan = await _slot(db, workoutId, exerciseId, 1);
      await _logged(db, workoutId, orphan, earlier, [set(1, 95, 5)]);
      await (db.delete(db.workoutExerciseTable)..where((t) => t.id.equals(orphan))).go();

      final (sets, _) = await previous(position: 0);

      expect(sets.single.weight, 95.0);
    });
  });
}

Future<int> _exercise(AppDatabase db, String name) => db
    .into(db.exerciseTable)
    .insert(ExerciseTableCompanion.insert(name: name, type: 0, targetMuscleGroups: '[]'));

Future<int> _slot(AppDatabase db, int workoutId, int exerciseId, int position) => db
    .into(db.workoutExerciseTable)
    .insert(
      WorkoutExerciseTableCompanion.insert(
        workoutId: workoutId,
        exerciseId: exerciseId,
        orderPosition: position,
      ),
    );

Future<int> _session(
  AppDatabase db,
  int workoutId,
  DateTime date, {
  bool completed = false,
  int? template,
}) => db
    .into(db.scheduledWorkoutTable)
    .insert(
      ScheduledWorkoutTableCompanion.insert(
        workoutId: workoutId,
        scheduledDate: date,
        isCompleted: Value(completed),
        templateWorkoutId: Value(template),
      ),
    );

/// A finished session that logged [sets] against [slot] (or, with none, an
/// entry that exists but recorded nothing), holding [swappedTo] there if given.
Future<void> _logged(
  AppDatabase db,
  int workoutId,
  int slot,
  DateTime date,
  List<LoggedSetInput> sets, {
  String? note,
  bool completed = true,
  int? template,
  int? swappedTo,
}) async {
  final session = await _session(
    db,
    workoutId,
    date,
    completed: completed,
    template: template,
  );
  if (swappedTo != null) {
    await db.scheduledWorkoutExerciseDao.swapExercise(
      scheduledWorkoutId: session,
      workoutExerciseId: slot,
      scheduledExerciseId: null,
      overrideExerciseId: swappedTo,
    );
  }
  await db.scheduledWorkoutExerciseDao.saveLoggedExercise(
    scheduledWorkoutId: session,
    workoutExerciseId: slot,
    scheduledExerciseId: null,
    notes: note,
    sets: sets,
  );
}

/// Pretends the server has [table]'s row [id], the way a push would leave it.
Future<void> _markSynced(AppDatabase db, String table, int id) => db.untracked(
  () => db.customStatement(
    "UPDATE $table SET sync_status = 1, server_id = 'srv-$id' WHERE id = $id",
  ),
);
