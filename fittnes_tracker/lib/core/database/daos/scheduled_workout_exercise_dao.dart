import 'package:drift/drift.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import '../../../core/models/workout_template_models.dart';
import '../../app_database.dart';

part 'scheduled_workout_exercise_dao.g.dart';

class ScheduledWorkoutExerciseFull {
  final ScheduledWorkoutExerciseTableData scheduled;
  final WorkoutExerciseTableData workoutExercise;
  final ExerciseTableData exercise;

  ScheduledWorkoutExerciseFull({
    required this.scheduled,
    required this.workoutExercise,
    required this.exercise,
  });
}

/// One logged set as the active workout hands it to [ScheduledWorkoutExerciseDao.saveLoggedExercise]:
/// already parsed from the fields, and already known to be worth storing. What
/// counts as a set (a weight or reps was typed) and what counts as a plausible
/// RPE are the screen's input rules and stay there; this is only what to write.
class LoggedSetInput {
  final int setNumber;
  final double? weight;
  final int? reps;
  final int? rpe;

  /// A `SetType` ordinal.
  final int setType;

  /// A `SetSide` ordinal.
  final int side;

  const LoggedSetInput({
    required this.setNumber,
    this.weight,
    this.reps,
    this.rpe,
    required this.setType,
    required this.side,
  });
}

@DriftAccessor(tables: [ScheduledWorkoutExerciseTable])
class ScheduledWorkoutExerciseDao extends DatabaseAccessor<AppDatabase>
    with _$ScheduledWorkoutExerciseDaoMixin {
  ScheduledWorkoutExerciseDao(super.db);

  /// Create scheduled exercises when a workout is scheduled
  Future<void> createForScheduledWorkout({
    required int scheduledWorkoutId,
    required List<int> workoutExerciseIds,
  }) async {
    await batch((batch) {
      batch.insertAll(
        scheduledWorkoutExerciseTable,
        workoutExerciseIds.map(
          (id) => ScheduledWorkoutExerciseTableCompanion.insert(
            scheduledWorkoutId: scheduledWorkoutId,
            workoutExerciseId: id,
          ),
        ),
      );
    });
  }

  /// Watch exercises for ONE scheduled workout (selected date)
  Stream<List<ScheduledWorkoutExerciseFull>> watchForScheduledWorkout(
    int scheduledWorkoutId,
  ) {
    final query =
        select(scheduledWorkoutExerciseTable).join([
            innerJoin(
              workoutExerciseTable,
              workoutExerciseTable.id.equalsExp(
                scheduledWorkoutExerciseTable.workoutExerciseId,
              ),
            ),
            innerJoin(
              exerciseTable,
              exerciseTable.id.equalsExp(workoutExerciseTable.exerciseId),
            ),
          ])
          ..where(
            scheduledWorkoutExerciseTable.scheduledWorkoutId.equals(
              scheduledWorkoutId,
            ),
          )
          ..orderBy([OrderingTerm.asc(workoutExerciseTable.orderPosition)]);

    return query.watch().map((rows) {
      return rows.map((row) {
        return ScheduledWorkoutExerciseFull(
          scheduled: row.readTable(scheduledWorkoutExerciseTable),
          workoutExercise: row.readTable(workoutExerciseTable),
          exercise: row.readTable(exerciseTable),
        );
      }).toList();
    });
  }

  Future<List<ScheduledWorkoutExerciseFull>> getForScheduledWorkout(
    int scheduledWorkoutId,
  ) async {
    final query = select(scheduledWorkoutExerciseTable).join([
      leftOuterJoin(
        workoutExerciseTable,
        workoutExerciseTable.id.equalsExp(
          scheduledWorkoutExerciseTable.workoutExerciseId,
        ),
      ),
      leftOuterJoin(
        exerciseTable,
        exerciseTable.id.equalsExp(workoutExerciseTable.exerciseId),
      ),
    ])..where(
      scheduledWorkoutExerciseTable.scheduledWorkoutId.equals(
        scheduledWorkoutId,
      ),
    );

    final rows = await query.get();

    return rows.map((row) {
      return ScheduledWorkoutExerciseFull(
        scheduled: row.readTable(scheduledWorkoutExerciseTable),
        workoutExercise: row.readTable(workoutExerciseTable),
        exercise: row.readTable(exerciseTable),
      );
    }).toList();
  }

  /// 3️⃣ Update exercise notes (date-specific!)
  Future<void> updateNotes(int id, String? notes) {
    return (update(scheduledWorkoutExerciseTable)
      ..where((tbl) => tbl.id.equals(id))).write(
      // The database marks a synced row pendingUpdate when the note changes.
      ScheduledWorkoutExerciseTableCompanion(notes: Value(notes)),
    );
  }

  /// 4️⃣ Mark exercise completed
  Future<void> setCompleted(int id, bool completed) {
    return (update(scheduledWorkoutExerciseTable)
      ..where((tbl) => tbl.id.equals(id))).write(
      // Not a column the push sends, so nothing to mark.
      ScheduledWorkoutExerciseTableCompanion(isCompleted: Value(completed)),
    );
  }

  // ── The active workout ───────────────────────────────────────────────────

  /// The entry for [workoutExerciseId] within one session, if it has one yet.
  Future<ScheduledWorkoutExerciseTableData?> findForSession(
    int scheduledWorkoutId,
    int workoutExerciseId,
  ) async =>
      (await (select(scheduledWorkoutExerciseTable)
                ..where((t) => t.workoutExerciseId.equals(workoutExerciseId))
                ..where((t) => t.scheduledWorkoutId.equals(scheduledWorkoutId)))
              .get())
          .firstOrNull;

  /// The sets logged against one entry, in set order.
  Future<List<WorkoutSetTableData>> loggedSetsOf(int scheduledExerciseId) =>
      (select(attachedDatabase.workoutSetTable)
            ..where(
              (t) => t.scheduledWorkoutExerciseId.equals(scheduledExerciseId),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
          .get();

  /// Replaces what was logged for one exercise of a session with [sets], and
  /// writes its [notes]. Returns the entry's id, which the caller keeps for the
  /// next save.
  ///
  /// Delete-then-insert is a replace only inside one transaction: between the
  /// two, a push or the background isolate would read an exercise with no sets
  /// (`docs/sync-concurrent-runs.md` §3). Drift runs one connection's
  /// transactions one after another, so two saves of one exercise started
  /// together do not interleave either (`active_workout_dao_test.dart`
  /// removes the transaction and fails). The screen still queues its saves, as
  /// it did before.
  ///
  /// Without a [scheduledExerciseId] the entry is looked for before one is
  /// made, so two saves that both start from "no entry yet" cannot each insert
  /// a row. An entry that is found has its notes left as they are, which is
  /// what the screen has always done on that path.
  Future<int> saveLoggedExercise({
    required int scheduledWorkoutId,
    required int workoutExerciseId,
    required int? scheduledExerciseId,
    required String? notes,
    required List<LoggedSetInput> sets,
  }) => transaction(() async {
    final int entryId;
    if (scheduledExerciseId != null) {
      entryId = scheduledExerciseId;
      // The note is what a client's trainer reads in Session Review. The
      // database marks the entry for pushing when the note actually changes
      // (lib/core/sync/sync_triggers.dart), so this runs on every debounced
      // set edit without pushing anything it didn't change.
      await updateNotes(entryId, notes);
    } else {
      final existing = await findForSession(
        scheduledWorkoutId,
        workoutExerciseId,
      );
      entryId =
          existing?.id ??
          await into(scheduledWorkoutExerciseTable).insert(
            ScheduledWorkoutExerciseTableCompanion.insert(
              scheduledWorkoutId: scheduledWorkoutId,
              workoutExerciseId: workoutExerciseId,
              notes: Value(notes),
            ),
          );
    }

    final setTable = attachedDatabase.workoutSetTable;
    await (delete(
      setTable,
    )..where((t) => t.scheduledWorkoutExerciseId.equals(entryId))).go();

    for (final set in sets) {
      await into(setTable).insert(
        WorkoutSetTableCompanion.insert(
          scheduledWorkoutExerciseId: entryId,
          setNumber: set.setNumber,
          weight: Value(set.weight),
          reps: Value(set.reps),
          rpe: Value(set.rpe),
          setType: Value(set.setType),
          side: Value(set.side),
          isCompleted: const Value(true),
        ),
      );
    }
    return entryId;
  });

  /// Records that, for this session only, the slot holds [overrideExerciseId]
  /// instead of the exercise the workout planned — or, with null, that it
  /// holds the planned exercise again. Returns the entry's id.
  ///
  /// The sets logged against the slot are deleted in the same transaction:
  /// they belong to the exercise being replaced, and the screen shows the new
  /// one with empty fields, so the next save would delete them anyway — only
  /// later, and not at all if the app died first (`docs/active-workout-swap.md`).
  ///
  /// The entry is found before one is made, as in [saveLoggedExercise]. The
  /// screen used to insert whenever it had not yet been handed an id, which
  /// could add a second entry for a slot whose first save had committed but
  /// not yet reported back.
  Future<int> swapExercise({
    required int scheduledWorkoutId,
    required int workoutExerciseId,
    required int? scheduledExerciseId,
    required int? overrideExerciseId,
  }) => transaction(() async {
    final entryId =
        scheduledExerciseId ??
        (await findForSession(scheduledWorkoutId, workoutExerciseId))?.id;
    if (entryId != null) {
      await (update(scheduledWorkoutExerciseTable)
        ..where((t) => t.id.equals(entryId))).write(
        ScheduledWorkoutExerciseTableCompanion(
          overrideExerciseId: Value(overrideExerciseId),
        ),
      );
      await (delete(attachedDatabase.workoutSetTable)
        ..where((t) => t.scheduledWorkoutExerciseId.equals(entryId))).go();
      return entryId;
    }
    return into(scheduledWorkoutExerciseTable).insert(
      ScheduledWorkoutExerciseTableCompanion.insert(
        scheduledWorkoutId: scheduledWorkoutId,
        workoutExerciseId: workoutExerciseId,
        overrideExerciseId: Value(overrideExerciseId),
      ),
    );
  });

  /// The sets, and the exercise note, the trainee last logged for [exerciseId]
  /// — the exercise this slot holds today, a swap if it has one — in an
  /// earlier completed session of the same workout, to show beside the one in
  /// progress. Empty and null when there is no such session.
  ///
  /// The earlier sessions are those matching `templateWorkoutId` *or*
  /// `workoutId`, in one list: a session this device pulled has no template
  /// id (the server never stores one), one it made has it. In
  /// it, only an entry whose exercise that day (its swap, else the slot's
  /// planned exercise) was [exerciseId] counts: the same slot first, then any
  /// slot, then by position for a slot deleted outright, because editing a
  /// workout once replaced its slots' ids. Sessions are tried newest first
  /// until one actually recorded the exercise, since the trainee may have
  /// skipped it, or swapped it out, last time (`docs/active-workout-swap.md`).
  Future<(List<WorkoutSetTableData>, String?)> previousLoggedSets({
    required int currentSessionId,
    required int? templateWorkoutId,
    required int workoutId,
    required DateTime before,
    required int workoutExerciseId,
    required int exerciseId,
    required int exerciseOrderIndex,
  }) async {
    try {
      AppLogger.i(
        '[PrevSets] weId=$workoutExerciseId templateId=$templateWorkoutId workoutId=$workoutId scheduledDate=$before',
      );

      // Either key, in one list: the server never stores a template id, so a
      // session this device pulled has none while one it made has it, and a
      // list by one key alone loses the other's sessions
      // (docs/active-workout-swap.md §7).
      final previousScheduledWorkouts =
          await (select(scheduledWorkoutTable)
                ..where(
                  (t) =>
                      templateWorkoutId != null
                          ? t.templateWorkoutId.equals(templateWorkoutId) |
                              t.workoutId.equals(workoutId)
                          : t.workoutId.equals(workoutId),
                )
                ..where((t) => t.id.isNotValue(currentSessionId))
                ..where((t) => t.isCompleted.equals(true))
                ..where((t) => t.scheduledDate.isSmallerThanValue(before))
                ..orderBy([(t) => OrderingTerm.desc(t.scheduledDate)]))
              .get();

      AppLogger.i(
        '[PrevSets] found ${previousScheduledWorkouts.length} earlier sessions',
      );

      if (previousScheduledWorkouts.isEmpty) {
        return (<WorkoutSetTableData>[], null);
      }

      // Walk from most-recent backwards until we find a session that actually
      // recorded this exercise (the user may have skipped it in the last session).
      //
      // What a slot held that day: its swap if it had one, else what the
      // workout planned. Only an entry that did [exerciseId] counts, so a slot
      // swapped last time never lends today's exercise the other one's sets.
      final swe = scheduledWorkoutExerciseTable;
      final performed = coalesce([
        swe.overrideExerciseId,
        workoutExerciseTable.exerciseId,
      ]);
      for (final candidate in previousScheduledWorkouts) {
        // Same slot first; then any slot that did the exercise, because
        // editing the workout replaced its slots' ids, or because today's
        // exercise is a swap the workout plans somewhere else.
        var exerciseRows =
            await (select(swe).join([
                    innerJoin(
                      workoutExerciseTable,
                      workoutExerciseTable.id.equalsExp(swe.workoutExerciseId),
                    ),
                  ])
                  ..where(swe.scheduledWorkoutId.equals(candidate.id))
                  ..where(performed.equals(exerciseId))
                  ..orderBy([
                    OrderingTerm.desc(
                      swe.workoutExerciseId.equals(workoutExerciseId),
                    ),
                    OrderingTerm.asc(swe.id),
                  ])
                  ..limit(1))
                .map((row) => row.readTable(swe))
                .get();

        // Fallback: the workoutExercise rows from the previous session were
        // hard-deleted (old-style edit before the saveCompleteWorkout fix).
        // The scheduledWorkoutExercise rows still exist but their
        // workoutExerciseId points to a row that no longer exists. Match by
        // order position: get all swe rows for the candidate session whose
        // workoutExerciseId is no longer in workoutExerciseTable (orphaned),
        // sort by id (insertion order), and pick the one at exerciseOrderIndex.
        if (exerciseRows.isEmpty) {
          final currentWeIds = await (select(workoutExerciseTable)..where(
            (t) => t.workoutId.equals(candidate.workoutId),
          )).get().then((rows) => rows.map((r) => r.id).toSet());

          final allSessionExercises =
              await (select(scheduledWorkoutExerciseTable)
                    ..where((t) => t.scheduledWorkoutId.equals(candidate.id))
                    ..orderBy([(t) => OrderingTerm.asc(t.id)]))
                  .get();

          final orphaned =
              allSessionExercises
                  .where((e) => !currentWeIds.contains(e.workoutExerciseId))
                  .toList();

          AppLogger.i(
            '[PrevSets] positional fallback: ${orphaned.length} orphaned rows, picking index $exerciseOrderIndex',
          );

          // A swap names what the slot held; a different one is not this exercise.
          if (exerciseOrderIndex < orphaned.length &&
              (orphaned[exerciseOrderIndex].overrideExerciseId ?? exerciseId) ==
                  exerciseId) {
            exerciseRows = [orphaned[exerciseOrderIndex]];
          }
        }

        final previousScheduledExercise =
            exerciseRows.isNotEmpty ? exerciseRows.first : null;

        AppLogger.i(
          '[PrevSets] candidate sw.id=${candidate.id} date=${candidate.scheduledDate} exercise=${previousScheduledExercise?.id}',
        );

        if (previousScheduledExercise == null) continue;

        final sets = await loggedSetsOf(previousScheduledExercise.id);

        AppLogger.i('[PrevSets] sets found: ${sets.length}');

        if (sets.isEmpty) continue;

        return (sets, previousScheduledExercise.notes);
      }

      return (<WorkoutSetTableData>[], null);
    } catch (e, st) {
      AppLogger.i('Error loading previous sets: $e\n$st');
      return (<WorkoutSetTableData>[], null);
    }
  }

  // ── Sync helpers ─────────────────────────────────────────────────────────────

  Future<List<ScheduledWorkoutExerciseTableData>> getAllForScheduledWorkout(
    int scheduledWorkoutId,
  ) =>
      (select(scheduledWorkoutExerciseTable)
        ..where((e) => e.scheduledWorkoutId.equals(scheduledWorkoutId))).get();

  /// Links a local entry to the server row it corresponds to, leaving it
  /// pending (2) rather than synced when its note differs from [serverNotes]
  /// or its swap from [serverOverrideExerciseId].
  ///
  /// A link is not a push. The server creates its entries itself when a
  /// scheduled workout is POSTed, with no note and no swap, so an entry the
  /// client wrote a note on, or swapped, before the session ever synced would
  /// otherwise be marked synced here and never leave the device.
  Future<void> linkScheduledExerciseToServer(
    int localId,
    String serverId, {
    required String? serverNotes,
    required String? serverOverrideExerciseId,
  }) async {
    final local =
        await (select(scheduledWorkoutExerciseTable)
          ..where((e) => e.id.equals(localId))).getSingleOrNull();
    if (local == null) return;
    String? normalise(String? n) => (n == null || n.trim().isEmpty) ? null : n;
    final inStep =
        normalise(local.notes) == normalise(serverNotes) &&
        await overrideServerIdOf(local) == serverOverrideExerciseId;
    await (update(scheduledWorkoutExerciseTable)
      ..where((e) => e.id.equals(localId))).write(
      ScheduledWorkoutExerciseTableCompanion(
        serverId: Value(serverId),
        syncStatus: Value(inStep ? 1 : 2),
      ),
    );
  }

  /// The server id of the exercise [entry] was swapped for, or null for no
  /// swap. A custom exercise's id is minted here, so it can name one the
  /// server doesn't hold yet; the push asks whether it is on the server.
  Future<String?> overrideServerIdOf(
    ScheduledWorkoutExerciseTableData entry,
  ) async {
    final id = entry.overrideExerciseId;
    if (id == null) return null;
    return (await attachedDatabase.exerciseDao.getExerciseById(id))?.serverId;
  }

  Future<ScheduledWorkoutExerciseTableData?> getByServerId(String serverId) =>
      (select(scheduledWorkoutExerciseTable)
            ..where((e) => e.serverId.equals(serverId))
            ..limit(1))
          .getSingleOrNull();

  Future<List<WorkoutExerciseTemplate>> getTemplateWithExercises(
    int workoutId,
  ) async {
    final driftExercises =
        await (select(workoutExerciseTable)
              ..where((e) => e.workoutId.equals(workoutId))
              ..orderBy([(e) => OrderingTerm.asc(e.orderPosition)]))
            .get();

    List<WorkoutExerciseTemplate> result = [];

    for (final driftExercise in driftExercises) {
      final driftSets =
          await (select(WorkoutSetTemplateTableDao(db).workoutSetTemplateTable)
                ..where((s) => s.workoutExerciseId.equals(driftExercise.id))
                ..orderBy([(s) => OrderingTerm.asc(s.orderPosition)]))
              .get();

      final sets =
          driftSets.map((s) {
            return WorkoutSetTemplate(
              id: s.id,
              setNumber: s.setNumber,
              targetReps: s.targetReps,
              orderPosition: s.orderPosition,
            );
          }).toList();

      result.add(
        WorkoutExerciseTemplate(
          id: driftExercise.id,
          exerciseId: driftExercise.exerciseId,
          orderPosition: driftExercise.orderPosition,
          sets: sets,
        ),
      );
    }

    return result;
  }
}
