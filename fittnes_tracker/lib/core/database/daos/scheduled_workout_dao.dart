import 'dart:async';

import 'package:drift/drift.dart';
import '../../app_database.dart';

part 'scheduled_workout_dao.g.dart';

class ScheduledWorkoutWithDetails {
  final ScheduledWorkoutTableData scheduled;
  final WorkoutTableData? workout;

  /// Whether the session's workout has an exercise it hasn't retired, the
  /// training-day half of [ScheduledWorkoutDao.trainingDaysIn]'s rule: false
  /// is a rest day, whatever the workout is called. Null where the read
  /// didn't ask: only the Gym tab's read
  /// ([ScheduledWorkoutDao.watchScheduledWithDetailsForDate]) does.
  final bool? hasLiveExercise;

  ScheduledWorkoutWithDetails({
    required this.scheduled,
    this.workout,
    this.hasLiveExercise,
  });
}

@DriftAccessor(tables: [ScheduledWorkoutTable])
class ScheduledWorkoutDao extends DatabaseAccessor<AppDatabase>
    with _$ScheduledWorkoutDaoMixin {
  ScheduledWorkoutDao(super.db);

  // Excludes pendingDelete (3): a delete now marks rather than removes the
  // row outright, so a session the trainee just deleted must stop appearing
  // here well before the sync push actually reaches the server.
  Future<List<ScheduledWorkoutTableData>> getForDate(DateTime date) {
    return (select(scheduledWorkoutTable)..where(
      (t) => t.scheduledDate.equals(date) & t.syncStatus.isNotValue(3),
    )).get();
  }

  /// Whether [day] (local) is a training day, for the nutrition targets a
  /// trainer can set separately for training and rest days. One day of
  /// [trainingDaysIn].
  Future<bool> isTrainingDay(DateTime day) async =>
      (await trainingSessionIdsOn(day)).isNotEmpty;

  /// The sessions on [day] (local) that make it a training day, by
  /// [trainingDaysIn]'s rule. Anything that shows today's session beside a
  /// training/rest-day label picks from these, so the two can't disagree
  /// (docs/trainer-nutrition-targets.md §11).
  Future<Set<int>> trainingSessionIdsOn(DateTime day) async {
    final rows = await _trainingSessions(
      DateTime(day.year, day.month, day.day),
      DateTime(day.year, day.month, day.day + 1),
    );
    return {for (final row in rows) row.read<int>('id')};
  }

  /// The local days in `[from, to)` that are training days.
  ///
  /// A training day has a session in the user's current programme whose
  /// workout has at least one exercise it hasn't retired. A rest day has
  /// none: a cycle plan schedules a "Rest Day" workout with no exercises
  /// (never matched by its name — a name is not an identity), a trainer's
  /// plan schedules nothing, and a plan the user left keeps its dates
  /// without them being the user's programme. Completed or skipped makes no
  /// difference: the plan sets the day's target, not how the day went.
  ///
  /// "Current programme" is the server's `InCurrentProgramme`
  /// (ScheduledWorkoutRepository.cs) in SQL, and the whole rule is the
  /// server's `GetTrainingDaysAsync`, which decides what the trainer's
  /// console measures the same day against. Change both or neither — with one
  /// intended difference: a session this device has deleted and not yet
  /// pushed (`sync_status = 3`) is ignored here, because the app goes by what
  /// its user has just done, while the server can't know of it until the
  /// delete syncs, and the console catches up then. A session scheduled here
  /// and not yet pushed differs the same way, the other way round. A plan id
  /// with no plan row is not "current" either: the server's foreign key is
  /// `ON DELETE SET NULL` and plan deletion nulls it here, so it can only be
  /// a dangling reference, which the server's `WorkoutPlan.IsActive` would not
  /// count. See docs/trainer-nutrition-targets.md.
  Future<Set<DateTime>> trainingDaysIn(DateTime from, DateTime to) async {
    final rows = await _trainingSessions(from, to);
    return {
      for (final row in rows)
        // A session's date can carry a time of day; the day is what counts.
        DateTime(
          row.read<DateTime>('scheduled_date').year,
          row.read<DateTime>('scheduled_date').month,
          row.read<DateTime>('scheduled_date').day,
        ),
    };
  }

  /// The current programme, over a session `sw` and its plan `wp`: no plan, the
  /// active plan, or anything the user did (completed, skipped, a logged set).
  /// The server's `ScheduledWorkoutRepository.InCurrentProgramme`.
  static const _inCurrentProgramme = '''
    (sw.workout_plan_id IS NULL OR wp.is_active = 1
      OR sw.is_completed = 1 OR sw.is_skipped = 1
      OR EXISTS (SELECT 1 FROM workout_set_table ws
        JOIN scheduled_workout_exercise_table se
          ON se.id = ws.scheduled_workout_exercise_id
        WHERE se.scheduled_workout_id = sw.id))''';

  /// The session `sw`'s workout has an exercise it hasn't retired (or deleted
  /// here): what separates a training session from a rest day's.
  static const _hasLiveExercise = '''
    EXISTS (SELECT 1 FROM workout_exercise_table we
      WHERE we.workout_id = sw.workout_id AND we.sync_status NOT IN (3, 4))''';

  /// What the Gym tab's calendar and day list show: the current programme, and
  /// every session while no plan is active. They used to show only the active
  /// plan's own, which hid a logged session once its plan was deleted or left
  /// (docs/gym-tab-and-plan-limit-fixes.md).
  static const _onGymTab = '''
    ($_inCurrentProgramme OR NOT EXISTS (SELECT 1 FROM workout_plan_table ap
      WHERE ap.is_active = 1 AND ap.sync_status != 3))''';

  /// The sessions in `[from, to)` that count as training, per
  /// [trainingDaysIn]. The one place the rule is written on this side.
  Future<List<QueryRow>> _trainingSessions(DateTime from, DateTime to) =>
      customSelect(
          '''
      SELECT sw.id, sw.scheduled_date FROM scheduled_workout_table sw
      LEFT JOIN workout_plan_table wp ON wp.id = sw.workout_plan_id
      WHERE sw.scheduled_date >= ? AND sw.scheduled_date < ?
        AND sw.sync_status != 3
        AND $_inCurrentProgramme
        AND $_hasLiveExercise
      ''',
          variables: [Variable.withDateTime(from), Variable.withDateTime(to)],
          readsFrom: {
            scheduledWorkoutTable,
            attachedDatabase.workoutPlanTable,
            attachedDatabase.workoutExerciseTable,
            attachedDatabase.workoutSetTable,
            attachedDatabase.scheduledWorkoutExerciseTable,
          },
        ).get();

  Stream<List<ScheduledWorkoutTableData>> watchForDate(DateTime date) {
    return (select(scheduledWorkoutTable)..where(
      (t) => t.scheduledDate.equals(date) & t.syncStatus.isNotValue(3),
    )).watch();
  }

  Future<int> scheduleWorkout(Insertable<ScheduledWorkoutTableData> item) {
    return into(scheduledWorkoutTable).insert(item);
  }

  Future<int> removeScheduled(int id) {
    return (delete(scheduledWorkoutTable)..where((t) => t.id.equals(id))).go();
  }

  // Skip, unskip and postpone set no sync status: the database marks a synced
  // session pendingUpdate when one of these columns changes. They used to write
  // pendingUpdate outright, which also overwrote pendingDelete — un-deleting a
  // session the user had just removed.
  // A session is completed, skipped or neither, never both: completed wins,
  // so a completed session is never skipped and completing one unskips it.
  Future<void> skipWorkout(int id) {
    return (update(scheduledWorkoutTable)..where(
      (t) => t.id.equals(id) & t.isCompleted.equals(false),
    )).write(const ScheduledWorkoutTableCompanion(isSkipped: Value(true)));
  }

  Future<void> unskipWorkout(int id) {
    return (update(scheduledWorkoutTable)..where(
      (t) => t.id.equals(id),
    )).write(const ScheduledWorkoutTableCompanion(isSkipped: Value(false)));
  }

  Future<void> postponeWorkout(int id, DateTime newDate) {
    return (update(scheduledWorkoutTable)..where(
      (t) => t.id.equals(id),
    )).write(ScheduledWorkoutTableCompanion(scheduledDate: Value(newDate)));
  }

  /// The session [id]. Throws if there is none: the caller holds a session it
  /// was handed, so a missing row is a bug to surface, not a state to handle.
  Future<ScheduledWorkoutTableData> getById(int id) =>
      (select(scheduledWorkoutTable)..where((t) => t.id.equals(id))).getSingle();

  /// Marks the session done and stores its workout [notes]. Writes the columns
  /// only: the database marks a synced session pendingUpdate by itself, like
  /// skip and postpone above.
  Future<void> completeSession(int id, {required String? notes}) {
    return (update(scheduledWorkoutTable)..where((t) => t.id.equals(id))).write(
      ScheduledWorkoutTableCompanion(
        notes: Value(notes),
        isCompleted: const Value(true),
        isSkipped: const Value(false),
      ),
    );
  }

  /// Returns a map of date → (color, isCompleted, isSkipped) for all scheduled
  /// workouts in the given month. Used to render the calendar color dots.
  Future<Map<DateTime, ({int? color, bool isCompleted, bool isSkipped})>>
  getWorkoutColorSummariesForMonth(DateTime month) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);

    final results =
        await customSelect(
          '''
      SELECT
        sw.scheduled_date,
        sw.is_completed,
        sw.is_skipped,
        sw.workout_plan_id,
        COALESCE(w.color, tw.color) as color
      FROM scheduled_workout_table sw
      LEFT JOIN workout_table w ON w.id = sw.workout_id
      LEFT JOIN workout_table tw ON tw.id = sw.template_workout_id
      LEFT JOIN workout_plan_table wp ON wp.id = sw.workout_plan_id
      WHERE sw.scheduled_date >= ? AND sw.scheduled_date < ?
        AND sw.sync_status != 3
        AND $_onGymTab
      ''',
          variables: [Variable.withDateTime(start), Variable.withDateTime(end)],
        ).get();

    final map = <DateTime, ({int? color, bool isCompleted, bool isSkipped})>{};
    for (final row in results) {
      final rawDate = row.read<DateTime>('scheduled_date');
      final date = DateTime(rawDate.year, rawDate.month, rawDate.day);
      final color = row.readNullable<int>('color');
      final isCompleted = row.read<bool>('is_completed');
      final isSkipped = row.read<bool>('is_skipped');
      // Prefer completed entry if multiple exist for a day
      if (!map.containsKey(date) || isCompleted) {
        map[date] = (
          color: color,
          isCompleted: isCompleted,
          isSkipped: isSkipped,
        );
      }
    }
    return map;
  }

  Future<List<ScheduledWorkoutTableData>> getAll() =>
      (select(scheduledWorkoutTable)
        ..where((t) => t.syncStatus.isNotValue(3))).get();

  /// Counts scheduled workouts in the half-open range [start, end).
  ///
  /// Pass [completed] to restrict to completed (or not-completed) entries.
  /// The dashboard used to fetch every row ever scheduled and count in Dart.
  Future<int> countInRange({
    required DateTime start,
    required DateTime end,
    bool? completed,
  }) {
    final count = scheduledWorkoutTable.id.count();
    final query = selectOnly(scheduledWorkoutTable)..addColumns([count]);
    query.where(
      scheduledWorkoutTable.scheduledDate.isBiggerOrEqualValue(start) &
          scheduledWorkoutTable.scheduledDate.isSmallerThanValue(end),
    );
    if (completed != null) {
      query.where(scheduledWorkoutTable.isCompleted.equals(completed));
    }
    return query.map((row) => row.read(count) ?? 0).getSingle();
  }

  /// Total completed workouts, all time.
  Future<int> countCompleted() {
    final count = scheduledWorkoutTable.id.count();
    final query =
        selectOnly(scheduledWorkoutTable)
          ..addColumns([count])
          ..where(scheduledWorkoutTable.isCompleted.equals(true));
    return query.map((row) => row.read(count) ?? 0).getSingle();
  }

  Future<ScheduledWorkoutTableData?> getByServerId(String serverId) =>
      (select(scheduledWorkoutTable)
            ..where((t) => t.serverId.equals(serverId))
            ..limit(1))
          .getSingleOrNull();

  Future<List<ScheduledWorkoutWithDetails>> getScheduledWithDetailsForDate(
    DateTime date,
  ) async {
    // Use a half-open date range (start <= scheduled_date < end) so entries
    // are matched regardless of their time-of-day component.
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));

    final query =
        select(scheduledWorkoutTable).join([
            leftOuterJoin(
              workoutTable,
              workoutTable.id.equalsExp(scheduledWorkoutTable.workoutId),
            ),
            leftOuterJoin(
              workoutPlanTable,
              workoutPlanTable.id.equalsExp(
                scheduledWorkoutTable.workoutPlanId,
              ),
            ),
          ])
          ..where(
            scheduledWorkoutTable.scheduledDate.isBiggerOrEqualValue(start) &
                scheduledWorkoutTable.scheduledDate.isSmallerThanValue(end),
          )
          // Active plan's workouts come first so firstOrNull picks the right one.
          ..orderBy([
            OrderingTerm(
              expression: workoutPlanTable.isActive,
              mode: OrderingMode.desc,
            ),
          ]);

    final results = await query.get();

    return results.map((row) {
      return ScheduledWorkoutWithDetails(
        scheduled: row.readTable(scheduledWorkoutTable),
        workout: row.readTableOrNull(workoutTable),
      );
    }).toList();
  }

  Stream<List<ScheduledWorkoutWithDetails>> watchScheduledWithDetailsForDate(
    DateTime date,
  ) {
    // Create a function to fetch the current data
    Future<List<ScheduledWorkoutWithDetails>> fetchData() async {
      // Use a half-open date range (start <= scheduled_date < end) so
      // scheduled entries are matched regardless of their time-of-day.
      final start = DateTime(date.year, date.month, date.day);
      final end = start.add(const Duration(days: 1));

      final results =
          await customSelect(
            '''
        SELECT
          sw.id as sw_id,
          sw.workout_id,
          sw.scheduled_date,
          sw.is_completed,
          sw.is_skipped,
          sw.workout_plan_id,
          sw.created_at,
          sw.template_workout_id,

          -- primary workout (may be NULL if deleted)
          w.id as w_id,
          w.name as w_name,
          w.description as w_description,
          w.difficulty as w_difficulty,
          w.estimated_duration_minutes as w_estimated_duration_minutes,
          w.is_template as w_is_template,
          w.color as w_color,

          -- fallback template workout (use when primary is NULL)
          tw.id as tw_id,
          tw.name as tw_name,
          tw.description as tw_description,
          tw.difficulty as tw_difficulty,
          tw.estimated_duration_minutes as tw_estimated_duration_minutes,
          tw.is_template as tw_is_template,
          tw.color as tw_color,

          wp.is_active,
          $_hasLiveExercise AS has_live_exercise
        FROM scheduled_workout_table sw
        LEFT JOIN workout_table w ON w.id = sw.workout_id
        LEFT JOIN workout_table tw ON tw.id = sw.template_workout_id
        LEFT JOIN workout_plan_table wp ON wp.id = sw.workout_plan_id
        WHERE sw.scheduled_date >= ? AND sw.scheduled_date < ?
          AND sw.sync_status != 3
          AND $_onGymTab
        ORDER BY sw.created_at DESC
        ''',
            variables: [
              Variable.withDateTime(start),
              Variable.withDateTime(end),
            ],
          ).get();

      return results.map((row) {
        final scheduled = ScheduledWorkoutTableData(
          id: row.read<int>('sw_id'),
          workoutId: row.read<int>('workout_id'),
          scheduledDate: row.read<DateTime>('scheduled_date'),
          isCompleted: row.read<bool>('is_completed'),
          isSkipped: row.read<bool>('is_skipped'),
          workoutPlanId: row.readNullable<int>('workout_plan_id'),
          createdAt: row.read<DateTime>('created_at'),
          templateWorkoutId: row.readNullable<int>('template_workout_id'),
          syncStatus: 0,
          localRev: 0,
        );

        // Prefer the actual workout row (w_*). If missing, fall back to the
        // template workout (tw_*). This prevents the UI showing "Unknown Workout"
        // when a scheduled entry references a (deleted) workout but still has a
        // template available.
        WorkoutTableData? workout;
        if (row.readNullable<int>('w_id') != null) {
          workout = WorkoutTableData(
            id: row.read<int>('w_id'),
            name: row.read<String>('w_name'),
            description: row.readNullable<String>('w_description'),
            isTemplate: row.read<bool>('w_is_template'),
            difficulty: row.read<int>('w_difficulty'),
            estimatedDurationMinutes: row.read<int>(
              'w_estimated_duration_minutes',
            ),
            scheduledDate: null,
            completedDate: null,
            color: row.readNullable<int>('w_color'),
            syncStatus: 0,
            localRev: 0,
          );
        } else if (row.readNullable<int>('tw_id') != null) {
          workout = WorkoutTableData(
            id: row.read<int>('tw_id'),
            name: row.read<String>('tw_name'),
            description: row.readNullable<String>('tw_description'),
            isTemplate: row.read<bool>('tw_is_template'),
            difficulty: row.read<int>('tw_difficulty'),
            estimatedDurationMinutes: row.read<int>(
              'tw_estimated_duration_minutes',
            ),
            scheduledDate: null,
            completedDate: null,
            color: row.readNullable<int>('tw_color'),
            syncStatus: 0,
            localRev: 0,
          );
        } else {
          workout = null;
        }

        return ScheduledWorkoutWithDetails(
          scheduled: scheduled,
          workout: workout,
          hasLiveExercise: row.read<bool>('has_live_exercise'),
        );
      }).toList();
    }

    // Watch both tables and merge their streams
    final scheduledStream = select(scheduledWorkoutTable).watch();
    final planStream = select(workoutPlanTable).watch();
    // Also watch the workout table so edits to workouts trigger a refresh
    final workoutStream = select(workoutTable).watch();
    // A logged set decides whether a left plan's session is shown
    // (`_inCurrentProgramme`), so a set logged elsewhere must refresh the list.
    final setStream = select(attachedDatabase.workoutSetTable).watch();
    // Its exercises decide whether a session is a rest day.
    final exerciseStream =
        select(attachedDatabase.workoutExerciseTable).watch();

    // Use async* generator to create a stream that responds to either table
    return Stream.multi((controller) {
      StreamSubscription? scheduledSub;
      StreamSubscription? planSub;
      StreamSubscription? workoutSub;
      StreamSubscription? setSub;
      StreamSubscription? exerciseSub;
      Timer? debounceTimer;

      void emitData() async {
        // Cancel any pending emission
        debounceTimer?.cancel();

        // Debounce to avoid rapid multiple emissions
        debounceTimer = Timer(Duration(milliseconds: 100), () async {
          try {
            final data = await fetchData();
            controller.add(data);
          } catch (e) {
            controller.addError(e);
          }
        });
      }

      scheduledSub = scheduledStream.listen((_) {
        emitData();
      });
      planSub = planStream.listen((_) {
        emitData();
      });
      workoutSub = workoutStream.listen((_) {
        emitData();
      });
      setSub = setStream.listen((_) {
        emitData();
      });
      exerciseSub = exerciseStream.listen((_) {
        emitData();
      });

      controller.onCancel = () {
        debounceTimer?.cancel();
        scheduledSub?.cancel();
        planSub?.cancel();
        workoutSub?.cancel();
        setSub?.cancel();
        exerciseSub?.cancel();
      };

      // Emit initial data
      emitData();
    });
  }
}
