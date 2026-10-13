import 'dart:async';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/widgets/exercise_demo_sheet.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/workout_planning/data/models/workout_set.dart'
    show SetType, SetSide;
import 'package:ForgeForm/core/widgets/personal_best_card.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/exercise_selection_modal.dart';
import '../../widgets/expandable_description.dart';
import '../../widgets/reset_timer_widget.dart';
import '../../../../../core/providers/theme_provider.dart';

// Keys used to persist an in-progress workout so the session can be resumed
// if the OS kills the app while it is minimised.
const _kActiveWorkoutIdKey = 'active_workout_scheduled_id';
const _kActiveWorkoutDateKey = 'active_workout_scheduled_date';
const _kActiveWorkoutExerciseIndexKey = 'active_workout_exercise_index';
const _kActiveWorkoutSetIndexKey = 'active_workout_set_index';

/// Final fixed version with proper controller isolation and workout overview
class ActiveWorkoutScreen extends StatefulWidget {
  final ScheduledWorkoutWithDetails scheduledWorkout;
  final DateTime scheduledDate;
  final bool isReadOnly;
  const ActiveWorkoutScreen({
    super.key,
    required this.scheduledWorkout,
    required this.scheduledDate,
    this.isReadOnly = false,
  });
  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen>
    with WidgetsBindingObserver {
  int _currentExerciseIndex = 0;
  int _currentSetIndex = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _restTimerEnabled = true;
  // Mirrors the settings toggle; RPE input stays hidden until opted in.
  bool _rpeEnabled = false;
  final TextEditingController _workoutNoteController = TextEditingController();
  final Map<String, TextEditingController> _exerciseNoteControllers = {};
  final Map<String, TextEditingController> _setControllers = {};
  // Per-set type (normal/warmup/dropset/failure) and side (both/left/right),
  // keyed like _setControllers. Absent key = normal / both.
  final Map<String, SetType> _setTypes = {};
  final Map<String, SetSide> _setSides = {};
  List<_ExerciseWithSets> _exercises = [];
  Timer? _saveDebounce;
  Future<void>? _pendingExerciseSave;
  int _nextSupersetGroupId = 1;

  /// Returns the index of the superset partner of [index], or null if none.
  int? _supersetPartnerIndex(int index) {
    final groupId = _exercises[index].supersetGroupId;
    if (groupId == null) return null;
    for (var i = 0; i < _exercises.length; i++) {
      if (i != index && _exercises[i].supersetGroupId == groupId) return i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadWorkoutData();
    _loadRestTimerPreference();
    if (!widget.isReadOnly) {
      _saveInProgressWorkout();
    }
  }

  Future<void> _loadRestTimerPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _restTimerEnabled = prefs.getBool('rest_timer_enabled') ?? true;
        _rpeEnabled = prefs.getBool('rpe_tracking_enabled') ?? false;
      });
    }
  }

  Future<void> _saveInProgressWorkout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _kActiveWorkoutIdKey,
      widget.scheduledWorkout.scheduled.id,
    );
    await prefs.setString(
      _kActiveWorkoutDateKey,
      widget.scheduledDate.toIso8601String(),
    );
  }

  Future<void> _clearInProgressWorkout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kActiveWorkoutIdKey);
    await prefs.remove(_kActiveWorkoutDateKey);
    await prefs.remove(_kActiveWorkoutExerciseIndexKey);
    await prefs.remove(_kActiveWorkoutSetIndexKey);
  }

  /// Persists which exercise/set the user is currently on, so re-entering an
  /// in-progress workout resumes at the same spot instead of restarting at
  /// exercise 0 / set 0.
  Future<void> _savePosition() async {
    if (widget.isReadOnly) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kActiveWorkoutExerciseIndexKey, _currentExerciseIndex);
    await prefs.setInt(_kActiveWorkoutSetIndexKey, _currentSetIndex);
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(
      const Duration(milliseconds: 800),
      _saveCurrentExercise,
    );
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _workoutNoteController.dispose();
    _exerciseNoteControllers.values.forEach((c) => c.dispose());
    _setControllers.values.forEach((c) => c.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        !_isLoading &&
        !widget.isReadOnly) {
      _saveCurrentExercise();
    }
  }

  String _getExerciseNoteKey(int workoutExerciseId) {
    final scheduledId = widget.scheduledWorkout.scheduled.id;

    return '${scheduledId}_$workoutExerciseId';
  }

  String _getSetControllerKey(
    int workoutExerciseId,
    int setNumber,
    String field,
  ) {
    final scheduledId = widget.scheduledWorkout.scheduled.id;

    return '${scheduledId}_${workoutExerciseId}_${setNumber}_$field';
  }

  /// A logged weight as the field's starting text: empty when nothing was
  /// logged, otherwise exactly the stored value in the reader's separator
  /// (`82,5`, not the `82.5` — or `0.0` — that `double.toString()` wrote).
  /// [DisplayFormat.field], never a rounding format: the field's text is
  /// what the next save stores.
  static String _weightText(double? weight, DisplayFormat? format) =>
      weight == null || format == null ? '' : format.field(weight);

  /// Gets or creates a controller for a specific set field.
  /// Controllers are created on-demand rather than all upfront.
  TextEditingController _getOrCreateSetController(
    int workoutExerciseId,
    int setNumber,
    String field,
    String initialValue,
  ) {
    final key = _getSetControllerKey(workoutExerciseId, setNumber, field);

    return _setControllers.putIfAbsent(
      key,
      () => TextEditingController(text: initialValue),
    );
  }

  Future<void> _loadWorkoutData() async {
    setState(() => _isLoading = true);
    try {
      final db = context.read<AppDatabase>();
      final workout = widget.scheduledWorkout.workout;
      if (workout == null) {
        throw Exception('Workout not found');
      }
      final scheduledWorkoutData =
          await (db.select(db.scheduledWorkoutTable)..where(
            (t) => t.id.equals(widget.scheduledWorkout.scheduled.id),
          )).getSingle();
      if (scheduledWorkoutData.notes != null) {
        _workoutNoteController.text = scheduledWorkoutData.notes!;
      }
      final exercisesData = await db.workoutDao
          .getWorkoutExercisesWithTemplates(workout.id);
      if (exercisesData.isEmpty) {
        setState(() {
          _exercises = [];
          _isLoading = false;
        });
        return;
      }
      final exercises = <_ExerciseWithSets>[];
      for (var exIdx = 0; exIdx < exercisesData.length; exIdx++) {
        final exerciseData = exercisesData[exIdx];
        final exercise = exerciseData.$1;
        final templates = exerciseData.$2;
        final workoutExercise = exerciseData.$3;
        final (
          previousSets,
          previousExerciseNote,
        ) = await _loadPreviousWorkoutSets(
          db: db,
          workoutExerciseId: workoutExercise.id,
          exerciseId: workoutExercise.exerciseId,
          exerciseOrderIndex: exIdx,
        );
        final previousSetsMap = {
          for (var set in previousSets) set.setNumber: set,
        };
        AppLogger.i(
          '[PrevSets] weId=${workoutExercise.id} previousSets keys=${previousSetsMap.keys.toList()} templateSetNumbers=${templates.map((t) => t.setNumber).toList()}',
        );
        final scheduledExerciseRows =
            await (db.select(db.scheduledWorkoutExerciseTable)
                  ..where((t) => t.workoutExerciseId.equals(workoutExercise.id))
                  ..where(
                    (t) => t.scheduledWorkoutId.equals(
                      widget.scheduledWorkout.scheduled.id,
                    ),
                  ))
                .get();
        final scheduledExercise = scheduledExerciseRows.firstOrNull;
        // If a per-day override exercise was saved, load that instead
        final overrideId = scheduledExercise?.overrideExerciseId;
        final resolvedExercise =
            overrideId != null
                ? (await db.exerciseDao.getExerciseById(overrideId)) ?? exercise
                : exercise;

        final exerciseNoteKey = _getExerciseNoteKey(workoutExercise.id);
        final noteController = TextEditingController(
          text: scheduledExercise?.notes ?? '',
        );
        _exerciseNoteControllers[exerciseNoteKey] = noteController;
        final existingSets =
            scheduledExercise != null
                ? await (db.select(db.workoutSetTable)
                      ..where(
                        (t) => t.scheduledWorkoutExerciseId.equals(
                          scheduledExercise.id,
                        ),
                      )
                      ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
                    .get()
                : <WorkoutSetTableData>[];
        final existingSetsMap = {
          for (var set in existingSets) set.setNumber: set,
        };
        exercises.add(
          _ExerciseWithSets(
            exercise: resolvedExercise,
            workoutExercise: workoutExercise,
            templates: templates,
            previousSets: previousSetsMap,
            scheduledExerciseId: scheduledExercise?.id,
            existingSets: existingSetsMap,
            previousExerciseNote: previousExerciseNote,
            supersetGroupId: workoutExercise.supersetGroupId,
          ),
        );
      }

      // One query for the whole workout rather than one per exercise, and
      // deliberately after the loop: the PB belongs to the exercise being
      // *shown*, which for a swapped-out day is the override rather than
      // `workoutExercise.exerciseId`. Those ids are only known once the loop
      // has resolved them.
      await _attachBests(db, exercises);

      // Pre-populate set controllers from DB data for every exercise.
      // Without this, after process death the user resumes mid-workout and
      // the summary only shows data for the exercise that was active on
      // resume — all earlier exercises have no controllers yet.
      final format = mounted ? DisplayFormat.of(context) : null;
      for (final ex in exercises) {
        for (final template in ex.templates) {
          final existing = ex.existingSets[template.setNumber];
          _getOrCreateSetController(
            ex.workoutExercise.id,
            template.setNumber,
            'weight',
            _weightText(existing?.weight, format),
          );
          _getOrCreateSetController(
            ex.workoutExercise.id,
            template.setNumber,
            'reps',
            existing?.reps?.toString() ?? '',
          );
          _getOrCreateSetController(
            ex.workoutExercise.id,
            template.setNumber,
            'rpe',
            existing?.rpe?.toString() ?? '',
          );
          if (existing != null) {
            final typeKey = _getSetControllerKey(
              ex.workoutExercise.id,
              template.setNumber,
              'setType',
            );
            final sideKey = _getSetControllerKey(
              ex.workoutExercise.id,
              template.setNumber,
              'side',
            );
            _setTypes[typeKey] = SetType.values[existing.setType];
            _setSides[sideKey] = SetSide.values[existing.side];
          }
        }
      }

      final maxGroupId = exercises
          .map((e) => e.supersetGroupId ?? 0)
          .fold(0, (a, b) => a > b ? a : b);

      var restoredExerciseIndex = 0;
      var restoredSetIndex = 0;
      if (!widget.isReadOnly) {
        final prefs = await SharedPreferences.getInstance();
        final savedId = prefs.getInt(_kActiveWorkoutIdKey);
        final savedDate = prefs.getString(_kActiveWorkoutDateKey);
        // Only resume position if it belongs to this exact scheduled workout —
        // otherwise a leftover position from a different session could jump
        // the user to an out-of-range exercise here.
        if (savedId == widget.scheduledWorkout.scheduled.id &&
            savedDate == widget.scheduledDate.toIso8601String()) {
          final savedExerciseIndex = prefs.getInt(
            _kActiveWorkoutExerciseIndexKey,
          );
          final savedSetIndex = prefs.getInt(_kActiveWorkoutSetIndexKey);
          if (savedExerciseIndex != null &&
              savedExerciseIndex >= 0 &&
              savedExerciseIndex < exercises.length) {
            restoredExerciseIndex = savedExerciseIndex;
            final setCount =
                exercises[restoredExerciseIndex].templates.length;
            if (savedSetIndex != null &&
                savedSetIndex >= 0 &&
                savedSetIndex < setCount) {
              restoredSetIndex = savedSetIndex;
            }
          }
        }
      }

      setState(() {
        _exercises = exercises;
        _nextSupersetGroupId = maxGroupId + 1;
        _currentExerciseIndex = restoredExerciseIndex;
        _currentSetIndex = restoredSetIndex;
        _isLoading = false;
      });
      // Which of these have a demo from the trainee's trainer, and, on an
      // unmetered network, fetch the ones not on the device yet. Silent.
      final demos = context.read<ClientDemoProvider?>();
      if (demos != null) {
        unawaited(
          demos.refresh().then(
            (_) => demos.prefetch(
              // A copy: the trainee can add or remove an exercise while it runs.
              exercises.map((e) => e.exercise.serverId).toList(),
            ),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.e('Error loading workout data', e, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.errorLoadingWorkout(e)),
          ),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<(List<WorkoutSetTableData>, String?)> _loadPreviousWorkoutSets({
    required AppDatabase db,
    required int workoutExerciseId,
    required int exerciseId,
    required int exerciseOrderIndex,
  }) async {
    try {
      final templateId = widget.scheduledWorkout.scheduled.templateWorkoutId;
      final workoutId = widget.scheduledWorkout.scheduled.workoutId;

      AppLogger.i(
        '[PrevSets] weId=$workoutExerciseId templateId=$templateId workoutId=$workoutId scheduledDate=${widget.scheduledDate}',
      );

      // Build candidate sets: try templateWorkoutId match first (free-choice
      // plans store the same ID in both columns), then fall back to workoutId.
      // Using both means we find the previous session even when templateWorkoutId
      // was not stored (e.g. older records or post-sync edge cases).
      Future<List<ScheduledWorkoutTableData>> queryCandidates(
        bool byTemplateId,
      ) {
        final baseQuery =
            db.select(db.scheduledWorkoutTable)
              ..where(
                (t) =>
                    byTemplateId
                        ? t.templateWorkoutId.equals(templateId!)
                        : t.workoutId.equals(workoutId),
              )
              ..where(
                (t) => t.id.isNotValue(widget.scheduledWorkout.scheduled.id),
              )
              ..where((t) => t.isCompleted.equals(true))
              ..where(
                (t) => t.scheduledDate.isSmallerThanValue(widget.scheduledDate),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.scheduledDate)]);
        return baseQuery.get();
      }

      List<ScheduledWorkoutTableData> previousScheduledWorkouts =
          templateId != null ? await queryCandidates(true) : [];

      AppLogger.i(
        '[PrevSets] templateId lookup found ${previousScheduledWorkouts.length} sessions',
      );

      // Fall back to workoutId lookup if the templateWorkoutId search found
      // nothing (handles records created before templateWorkoutId was populated).
      if (previousScheduledWorkouts.isEmpty) {
        previousScheduledWorkouts = await queryCandidates(false);
        AppLogger.i(
          '[PrevSets] workoutId fallback found ${previousScheduledWorkouts.length} sessions',
        );
      }

      if (previousScheduledWorkouts.isEmpty)
        return (<WorkoutSetTableData>[], null);

      // Walk from most-recent backwards until we find a session that actually
      // recorded this exercise (the user may have skipped it in the last session).
      for (final candidate in previousScheduledWorkouts) {
        var exerciseRows =
            await (db.select(db.scheduledWorkoutExerciseTable)
                  ..where((t) => t.scheduledWorkoutId.equals(candidate.id))
                  ..where((t) => t.workoutExerciseId.equals(workoutExerciseId))
                  ..limit(1))
                .get();

        // Fallback 1: the exact workoutExerciseId wasn't found because the
        // template was edited and the workoutExercise rows were replaced with
        // new IDs. Resolve via exerciseId → current workoutExercise IDs, then
        // retry. This works for sessions recorded AFTER the fix to saveCompleteWorkout.
        if (exerciseRows.isEmpty) {
          final altWeIds = await (db.select(db.workoutExerciseTable)
                ..where((t) => t.workoutId.equals(candidate.workoutId))
                ..where((t) => t.exerciseId.equals(exerciseId)))
              .get()
              .then((rows) => rows.map((r) => r.id).toList());

          if (altWeIds.isNotEmpty) {
            exerciseRows =
                await (db.select(db.scheduledWorkoutExerciseTable)
                      ..where((t) => t.scheduledWorkoutId.equals(candidate.id))
                      ..where((t) => t.workoutExerciseId.isIn(altWeIds))
                      ..limit(1))
                    .get();
          }
        }

        // Fallback 2: the workoutExercise rows from the previous session were
        // hard-deleted (old-style edit before the saveCompleteWorkout fix).
        // The scheduledWorkoutExercise rows still exist but their
        // workoutExerciseId points to a row that no longer exists. Match by
        // order position: get all swe rows for the candidate session whose
        // workoutExerciseId is no longer in workoutExerciseTable (orphaned),
        // sort by id (insertion order), and pick the one at exerciseOrderIndex.
        if (exerciseRows.isEmpty) {
          final currentWeIds = await (db.select(db.workoutExerciseTable)..where(
            (t) => t.workoutId.equals(candidate.workoutId),
          )).get().then((rows) => rows.map((r) => r.id).toSet());

          final allSessionExercises =
              await (db.select(db.scheduledWorkoutExerciseTable)
                    ..where((t) => t.scheduledWorkoutId.equals(candidate.id))
                    ..orderBy([(t) => OrderingTerm.asc(t.id)]))
                  .get();

          final orphaned =
              allSessionExercises
                  .where((swe) => !currentWeIds.contains(swe.workoutExerciseId))
                  .toList();

          AppLogger.i(
            '[PrevSets] positional fallback: ${orphaned.length} orphaned rows, picking index $exerciseOrderIndex',
          );

          if (exerciseOrderIndex < orphaned.length) {
            exerciseRows = [orphaned[exerciseOrderIndex]];
          }
        }

        final previousScheduledExercise =
            exerciseRows.isNotEmpty ? exerciseRows.first : null;

        AppLogger.i(
          '[PrevSets] candidate sw.id=${candidate.id} date=${candidate.scheduledDate} exercise=${previousScheduledExercise?.id}',
        );

        if (previousScheduledExercise == null) continue;

        final sets =
            await (db.select(db.workoutSetTable)
                  ..where(
                    (t) => t.scheduledWorkoutExerciseId.equals(
                      previousScheduledExercise.id,
                    ),
                  )
                  ..orderBy([(t) => OrderingTerm.asc(t.setNumber)]))
                .get();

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

  /// True when this session was scheduled as part of a training plan. Decides
  /// which of the two scopes [_planBestSet] is showing, and therefore which
  /// label goes on the card — the number and the word for it must not be
  /// chosen in two different places.
  bool get _hasPlan => widget.scheduledWorkout.scheduled.workoutPlanId != null;

  /// Fills in [_ExerciseWithSets.allTimeBest] and [_ExerciseWithSets.planBest]
  /// for every entry in [exercises], with one query each rather than one per
  /// exercise.
  ///
  /// Keyed on `exercise.id` — the exercise as rendered — rather than on
  /// `workoutExercise.exerciseId`, so a day where the trainee swapped the
  /// planned lift for another shows the PB of the one they are actually
  /// doing. Call it again after anything that changes which exercise a slot
  /// holds; a card whose PB was never re-fetched is indistinguishable from an
  /// exercise that has no PB.
  Future<void> _attachBests(
    AppDatabase db,
    List<_ExerciseWithSets> exercises,
  ) async {
    if (exercises.isEmpty) return;
    final exerciseIds = exercises.map((e) => e.exercise.id).toList();
    final allTime = await db.workoutDao.getAllTimeBestSets(
      exerciseIds: exerciseIds,
    );
    final inPlan = await db.workoutDao.getPlanBestSets(
      planId: widget.scheduledWorkout.scheduled.workoutPlanId,
      workoutId: widget.scheduledWorkout.scheduled.workoutId,
      exerciseIds: exerciseIds,
    );
    for (final exercise in exercises) {
      exercise.allTimeBest = allTime[exercise.exercise.id];
      exercise.planBest = inPlan[exercise.exercise.id];
    }
  }

  /// The best set for this exercise anywhere in the plan this session belongs
  /// to — every Upper A, Upper B and Legs already logged under it, plus what
  /// the trainee is typing right now.
  ///
  /// Two sources, because neither alone is the answer.
  /// [_ExerciseWithSets.planBest] covers the plan's *completed* sessions and is
  /// read once when the screen loads; the session in progress is by definition
  /// not completed, so nothing in it is in that number yet, and the moment a
  /// trainee beats their programme best is the moment the card exists for.
  /// [_currentSessionBestSet] covers exactly that gap, live from the text
  /// fields. Merged with [bestOf] so the same "heavier wins, reps break ties"
  /// rule decides between them as decides within each.
  ///
  /// Every slot in the session holding this exercise is folded in, not just
  /// the one on screen. A workout can carry the same lift twice — the overview
  /// sheet will happily add one that is already in it — and they are still one
  /// exercise as far as a personal best is concerned.
  PersonalBestSet? _planBestSet(_ExerciseWithSets exerciseData) {
    var best = bestOf(
      exerciseData.planBest,
      _currentSessionBestSet(exerciseData),
    );
    for (final slot in _exercises) {
      if (identical(slot, exerciseData)) continue;
      if (slot.exercise.id != exerciseData.exercise.id) continue;
      best = bestOf(best, _currentSessionBestSet(slot));
    }
    return best;
  }

  /// The heaviest non-warmup set typed into this exercise's fields so far in
  /// *this* session — read live from the text controllers rather than the
  /// database, so it updates as the user logs sets without waiting on the
  /// debounced save. Returns null once nothing with a weight has been
  /// entered for any of the exercise's sets yet.
  PersonalBestSet? _currentSessionBestSet(_ExerciseWithSets exerciseData) {
    PersonalBestSet? best;
    for (final template in exerciseData.templates) {
      final typeKey = _getSetControllerKey(
        exerciseData.workoutExercise.id,
        template.setNumber,
        'setType',
      );
      if ((_setTypes[typeKey] ?? SetType.normal) == SetType.warmup) continue;

      // Same comma handling as the save path: a German keyboard types 102,5
      // and the set is stored, so it has to count here too or the card
      // disagrees with the workout it is describing.
      final weight = double.tryParse(
        _getController(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'weight',
        ).text.replaceAll(',', '.'),
      );
      if (weight == null) continue;
      final reps = int.tryParse(
        _getController(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'reps',
        ).text,
      );
      // A weight with no reps yet is a row halfway through being typed, not a
      // set — without this the card announces "100 kg × 0 reps" as the best of
      // the session between the two keystrokes.
      if (reps == null || reps <= 0) continue;

      final candidate = (weight: weight, reps: reps);
      if (best == null || beatsPersonalBest(candidate, best)) {
        best = candidate;
      }
    }
    return best;
  }

  TextEditingController _getController(
    int workoutExerciseId,
    int setNumber,
    String field,
  ) {
    final key = _getSetControllerKey(workoutExerciseId, setNumber, field);
    final controller = _setControllers[key];
    if (controller == null) {
      return TextEditingController();
    }

    return controller;
  }

  /// The last save queued; every save runs after it.
  ///
  /// A save deletes an exercise's logged sets and inserts them again from
  /// the controllers. Two of those running at once — "Next set" tapped twice,
  /// or the debounce firing while a navigation save is in flight — interleave
  /// as delete, delete, insert, insert, and the exercise is logged twice;
  /// the push then sends both copies. docs/sync-concurrent-runs.md is about
  /// exactly that shape. Chained here, a save never starts before the one
  /// before it has finished, whoever called it and whether they awaited it.
  Future<void> _saveQueue = Future.value();

  Future<void> _saveCurrentExercise({bool flushIme = false}) {
    if (_currentExerciseIndex >= _exercises.length) return Future.value();
    if (widget.isReadOnly) return Future.value();

    // Capture both db and exerciseData before any async gap. _currentExerciseIndex
    // can change via setState in _nextExercise (which calls this without await),
    // so reading it after endOfFrame would save the wrong exercise's data.
    final db = context.read<AppDatabase>();
    final exerciseData = _exercises[_currentExerciseIndex];

    // On navigation/completion (flushIme: true) take focus away now, before
    // the caller's setState swaps the inputs' controllers, to flush the
    // Android 16 platform-channel round-trip. On debounce autosaves we skip
    // unfocus so the keyboard stays open.
    if (flushIme) {
      FocusManager.instance.primaryFocus?.unfocus();
    }

    final run = _saveQueue.then((_) => _writeExercise(db, exerciseData));
    _saveQueue = run.catchError((Object _) {});
    return run;
  }

  Future<void> _writeExercise(
    AppDatabase db,
    _ExerciseWithSets exerciseData,
  ) async {
    // Wait one frame so any pending IME composition is committed before
    // reading controller text.
    await WidgetsBinding.instance.endOfFrame;

    try {
      // One transaction: the delete and the inserts that replace what it
      // deleted are a replace only together. Between them, the push (or the
      // background isolate) would read an exercise with no sets.
      final savedId = await db.transaction(() async {
      final exerciseNoteKey = _getExerciseNoteKey(
        exerciseData.workoutExercise.id,
      );
      final noteController = _exerciseNoteControllers[exerciseNoteKey];

      int scheduledExerciseId;

      if (exerciseData.scheduledExerciseId != null) {
        scheduledExerciseId = exerciseData.scheduledExerciseId!;
        final note =
            noteController?.text.isEmpty ?? true ? null : noteController!.text;

        // The note is what a client's trainer reads in Session Review. The
        // database marks the entry for pushing when the note actually changes
        // (lib/core/sync/sync_triggers.dart), so this runs on every debounced
        // set edit without pushing anything it didn't change.
        await (db.update(db.scheduledWorkoutExerciseTable)
          ..where((t) => t.id.equals(scheduledExerciseId))).write(
          ScheduledWorkoutExerciseTableCompanion(notes: Value(note)),
        );
      } else {
        // Guard against concurrent saves both seeing scheduledExerciseId==null
        // and each inserting a duplicate row.
        final existing =
            await (db.select(db.scheduledWorkoutExerciseTable)
                  ..where(
                    (t) => t.workoutExerciseId.equals(
                      exerciseData.workoutExercise.id,
                    ),
                  )
                  ..where(
                    (t) => t.scheduledWorkoutId.equals(
                      widget.scheduledWorkout.scheduled.id,
                    ),
                  ))
                .get();

        if (existing.isNotEmpty) {
          scheduledExerciseId = existing.first.id;
        } else {
          scheduledExerciseId = await db
              .into(db.scheduledWorkoutExerciseTable)
              .insert(
                ScheduledWorkoutExerciseTableCompanion.insert(
                  scheduledWorkoutId: widget.scheduledWorkout.scheduled.id,
                  workoutExerciseId: exerciseData.workoutExercise.id,
                  notes: Value(
                    noteController?.text.isEmpty ?? true
                        ? null
                        : noteController!.text,
                  ),
                ),
              );
        }
      }

      await (db.delete(db.workoutSetTable)..where(
        (t) => t.scheduledWorkoutExerciseId.equals(scheduledExerciseId),
      )).go();

      for (final template in exerciseData.templates) {
        final weightKey = _getSetControllerKey(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'weight',
        );
        final repsKey = _getSetControllerKey(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'reps',
        );
        final rpeKey = _getSetControllerKey(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'rpe',
        );
        final typeKey = _getSetControllerKey(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'setType',
        );
        final sideKey = _getSetControllerKey(
          exerciseData.workoutExercise.id,
          template.setNumber,
          'side',
        );
        final weightController = _setControllers[weightKey];
        final repsController = _setControllers[repsKey];
        final rpeController = _setControllers[rpeKey];
        final setType = _setTypes[typeKey] ?? SetType.normal;
        final side = _setSides[sideKey] ?? SetSide.both;

        if (weightController != null && repsController != null) {
          final weight = double.tryParse(
            weightController.text.replaceAll(',', '.'),
          );
          final reps = int.tryParse(repsController.text);
          // RPE is only stored when it's a plausible value (6-10); anything
          // else is treated as "not logged" rather than saved as bad data.
          final rpeInput = int.tryParse(rpeController?.text ?? '');
          final rpe = (rpeInput != null && rpeInput >= 6 && rpeInput <= 10)
              ? rpeInput
              : null;
          if (weight != null || reps != null) {
            await db
                .into(db.workoutSetTable)
                .insert(
                  WorkoutSetTableCompanion.insert(
                    scheduledWorkoutExerciseId: scheduledExerciseId,
                    setNumber: template.setNumber,
                    weight: Value(weight),
                    reps: Value(reps),
                    rpe: Value(rpe),
                    setType: Value(setType.index),
                    side: Value(side.index),
                    isCompleted: const Value(true),
                  ),
                );
          }
        }
      }
      return scheduledExerciseId;
      });
      // Only once committed: a rolled-back insert's id names no row.
      exerciseData.scheduledExerciseId = savedId;
    } catch (e) {
      AppLogger.i('Error saving exercise: $e');
    }
  }

  Future<void> _completeWorkout() async {
    if (widget.isReadOnly) {
      Navigator.pop(context);
      return;
    }

    // Cancel any pending debounce save, wait for any in-flight navigation save,
    // then flush IME before reading controllers.
    _saveDebounce?.cancel();
    await _pendingExerciseSave;
    _pendingExerciseSave = null;
    FocusManager.instance.primaryFocus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;

    setState(() => _isSaving = true);

    try {
      // Save every exercise — a stale debounce could have wiped a prior exercise's
      // sets after navigation, so we do a full pass here as a safety net.
      // IME is already flushed above, so flushIme is not needed inside the loop.
      final originalIndex = _currentExerciseIndex;
      for (var i = 0; i < _exercises.length; i++) {
        _currentExerciseIndex = i;
        await _saveCurrentExercise();
      }
      _currentExerciseIndex = originalIndex;

      final db = context.read<AppDatabase>();

      await (db.update(
        db.scheduledWorkoutTable,
      )..where((t) => t.id.equals(widget.scheduledWorkout.scheduled.id))).write(
        ScheduledWorkoutTableCompanion(
          notes: Value(
            _workoutNoteController.text.isEmpty
                ? null
                : _workoutNoteController.text,
          ),
          isCompleted: const Value(true),
        ),
      );

      // Workout is done — remove the in-progress marker so the app no longer
      // offers to resume this session on next launch.
      await _clearInProgressWorkout();

      if (mounted) {
        // Show workout summary
        final shouldReturn = await _showWorkoutSummary();
        if (shouldReturn ?? true) {
          Navigator.pop(context, true);
        }
      }
    } catch (e) {
      AppLogger.i('Error completing workout: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.errorCompletingWorkout(e),
            ),
          ),
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  /// Show workout summary after completion
  Future<bool?> _showWorkoutSummary() async {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => WorkoutSummaryDialog(
            workoutName: widget.scheduledWorkout.workout?.name ?? 'Workout',
            exercises: _exercises,
            workoutNote: _workoutNoteController.text,
            getController: _getController,
            getExerciseNoteController: (workoutExerciseId) {
              final key = _getExerciseNoteKey(workoutExerciseId);
              return _exerciseNoteControllers[key];
            },
          ),
    );
  }

  /// "8 reps" / "8 Wiederholungen" for what was typed into a reps field.
  static String _repsLabel(String typed, AppLocalizations l10n) {
    final reps = int.tryParse(typed.trim());
    return reps == null ? '$typed ${l10n.reps}' : l10n.repsCount(reps);
  }

  /// Saves the exercise now, before the inputs move to another set.
  ///
  /// The weight and reps fields are one pair of widgets that switch
  /// controllers with [_currentSetIndex]. Switched while a field still has
  /// focus, the text typed just before — "8" reps, then straight to "Next
  /// set" — never left the input, and the debounced save that was to store it
  /// read an empty controller. `_saveCurrentExercise(flushIme: true)` takes
  /// focus away before its first await, so calling it before the `setState`
  /// commits the text to the set it was typed into. Every other way out of a
  /// set already did this; the plain next-set step and a tap on another set
  /// row were the two that didn't. docs/test-phone-findings-2026-10.md §8.2.
  void _saveBeforeLeavingSet() {
    _saveDebounce?.cancel();
    _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
  }

  void _nextSet() {
    if (widget.isReadOnly) return;
    final currentExercise = _exercises[_currentExerciseIndex];
    final partnerIndex = _supersetPartnerIndex(_currentExerciseIndex);

    if (partnerIndex != null) {
      // Superset: alternate to partner for the same set number, then advance
      final isOnFirst = _currentExerciseIndex < partnerIndex;
      final partnerSets = _exercises[partnerIndex].templates.length;
      final currentSets = currentExercise.templates.length;
      final maxSets = currentSets > partnerSets ? currentSets : partnerSets;

      if (isOnFirst) {
        // Jump to partner at same set index (clamped to its length)
        _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
        final partnerSetIndex =
            _currentSetIndex < partnerSets ? _currentSetIndex : partnerSets - 1;
        setState(() {
          _currentExerciseIndex = partnerIndex;
          _currentSetIndex = partnerSetIndex;
        });
        _savePosition();
        if (_restTimerEnabled) showRestTimer(context);
      } else {
        // Back on second exercise — advance set or leave superset
        if (_currentSetIndex < maxSets - 1) {
          final nextSet = _currentSetIndex + 1;
          _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
          final firstIndex = partnerIndex; // partner is now the "first"
          final firstSets = _exercises[firstIndex].templates.length;
          final firstSetIndex = nextSet < firstSets ? nextSet : firstSets - 1;
          setState(() {
            _currentExerciseIndex = firstIndex;
            _currentSetIndex = firstSetIndex;
          });
          _savePosition();
          if (_restTimerEnabled) showRestTimer(context);
        } else {
          _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
          // Both exercises done — skip past the superset pair
          final afterSuperset =
              (partnerIndex > _currentExerciseIndex
                  ? partnerIndex
                  : _currentExerciseIndex) +
              1;
          if (afterSuperset < _exercises.length) {
            setState(() {
              _currentExerciseIndex = afterSuperset;
              _currentSetIndex = 0;
            });
            _savePosition();
          }
        }
      }
      return;
    }

    // Normal (non-superset) flow
    if (_currentSetIndex < currentExercise.templates.length - 1) {
      _saveBeforeLeavingSet();
      setState(() {
        _currentSetIndex++;
      });
      _savePosition();
      if (_restTimerEnabled) showRestTimer(context);
    } else {
      _nextExercise();
    }
  }

  void _addSet() {
    if (widget.isReadOnly) return;
    final exercise = _exercises[_currentExerciseIndex];
    final nextSetNumber =
        exercise.templates.isEmpty ? 1 : exercise.templates.last.setNumber + 1;
    final newTemplate = WorkoutSetTemplateData(
      id: -nextSetNumber, // ephemeral id, not persisted to template table
      workoutExerciseId: exercise.workoutExercise.id,
      setNumber: nextSetNumber,
      targetReps: '',
      orderPosition: nextSetNumber,
      syncStatus: 0,
    );
    setState(() {
      exercise.templates = List.from(exercise.templates)..add(newTemplate);
    });
    _scheduleSave();
  }

  void _removeSet() {
    if (widget.isReadOnly) return;
    final exercise = _exercises[_currentExerciseIndex];
    if (exercise.templates.length <= 1) return;
    setState(() {
      exercise.templates = List.from(exercise.templates)..removeLast();
      if (_currentSetIndex >= exercise.templates.length) {
        _currentSetIndex = exercise.templates.length - 1;
      }
    });
    _savePosition();
    _scheduleSave();
  }

  Future<void> _replaceCurrentExercise() async {
    final selected = await ExerciseSelectionModal.show(context);
    if (selected == null || selected.id == null) return;
    if (!mounted) return;

    final db = context.read<AppDatabase>();
    final exerciseData = await db.exerciseDao.getExerciseById(selected.id!);
    if (exerciseData == null) return;

    final current = _exercises[_currentExerciseIndex];

    // Ensure a scheduledWorkoutExercise row exists so we can write the override
    int scheduledExerciseId;
    if (current.scheduledExerciseId != null) {
      scheduledExerciseId = current.scheduledExerciseId!;
      await (db.update(db.scheduledWorkoutExerciseTable)
        ..where((t) => t.id.equals(scheduledExerciseId))).write(
        ScheduledWorkoutExerciseTableCompanion(
          overrideExerciseId: Value(selected.id),
        ),
      );
    } else {
      scheduledExerciseId = await db
          .into(db.scheduledWorkoutExerciseTable)
          .insert(
            ScheduledWorkoutExerciseTableCompanion.insert(
              scheduledWorkoutId: widget.scheduledWorkout.scheduled.id,
              workoutExerciseId: current.workoutExercise.id,
              overrideExerciseId: Value(selected.id),
            ),
          );
    }

    final setCount = current.templates.length;
    final newTemplates = List.generate(
      setCount,
      (i) => WorkoutSetTemplateData(
        id: -(i + 1),
        workoutExerciseId: current.workoutExercise.id,
        setNumber: i + 1,
        targetReps: '',
        orderPosition: i + 1,
        syncStatus: 0,
      ),
    );

    // Remove stale controllers for the old exercise
    for (final t in current.templates) {
      _setControllers.remove(
        _getSetControllerKey(current.workoutExercise.id, t.setNumber, 'weight'),
      );
      _setControllers.remove(
        _getSetControllerKey(current.workoutExercise.id, t.setNumber, 'reps'),
      );
    }

    final replacement = _ExerciseWithSets(
      exercise: exerciseData,
      workoutExercise: current.workoutExercise,
      templates: newTemplates,
      previousSets: const {},
      existingSets: const {},
      scheduledExerciseId: scheduledExerciseId,
    );
    // The slot now holds a different exercise, so it holds a different PB —
    // and leaving it unset would read as "no PB yet" for the rest of the
    // session rather than as the swap it is.
    await _attachBests(db, [replacement]);
    if (!mounted) return;

    setState(() {
      _exercises[_currentExerciseIndex] = replacement;
      _currentSetIndex = 0;
    });
  }

  void _nextExercise() {
    if (widget.isReadOnly) return;
    if (_currentExerciseIndex < _exercises.length - 1) {
      _saveDebounce?.cancel();
      _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
      setState(() {
        _currentExerciseIndex++;
        _currentSetIndex = 0;
      });
      _savePosition();
    }
  }

  void _previousExercise() {
    if (widget.isReadOnly) return;
    if (_currentExerciseIndex > 0) {
      _saveDebounce?.cancel();
      _pendingExerciseSave = _saveCurrentExercise(flushIme: true);
      setState(() {
        _currentExerciseIndex--;
        _currentSetIndex = 0;
      });
      _savePosition();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.loading)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_exercises.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.scheduledWorkout.workout?.name ?? 'Workout'),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 64,
                color: Theme.of(context).colorScheme.tertiary,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.workoutHasNoExercises,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.addExercisesToTemplate,
                style: const TextStyle(color: Colors.grey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: Text(l10n.goBack),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.isReadOnly) {
      return _buildWorkoutOverview(theme);
    }

    // Regular workout execution view
    final currentExercise = _exercises[_currentExerciseIndex];
    final totalExercises = _exercises.length;
    final totalSets = _exercises.fold<int>(
      0,
      (sum, ex) => sum + ex.templates.length,
    );
    final completedSets =
        _exercises
            .take(_currentExerciseIndex)
            .fold<int>(0, (sum, ex) => sum + ex.templates.length) +
        _currentSetIndex;
    final progress = totalSets > 0 ? (completedSets + 1) / totalSets : 0.0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _saveCurrentExercise(flushIme: true);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.scheduledWorkout.workout?.name ?? 'Workout'),
          actions: [
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: l10n.replaceExercise,
              onPressed: _replaceCurrentExercise,
            ),
            if (_restTimerEnabled)
              IconButton(
                icon: const Icon(Icons.timer),
                tooltip: l10n.restTimer,
                onPressed: () => showRestTimer(context),
              ),
            IconButton(
              icon: const Icon(Icons.note_add),
              tooltip: l10n.workoutNotes,
              onPressed: () => _showWorkoutNotesDialog(),
            ),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(theme.colorScheme.primary),
              ),

              _paneWidth(Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Expanded so a longer label or a larger text size
                    // wraps here instead of overflowing past "Jump to".
                    Expanded(
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.exerciseXofY(
                            _currentExerciseIndex + 1,
                            totalExercises,
                          ),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          l10n.stepXofY(
                            _currentSetIndex + 1,
                            currentExercise.templates.length,
                          ),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    ),
                    TextButton.icon(
                      onPressed: () => _showExerciseList(context),
                      icon: const Icon(Icons.list),
                      label: Text(l10n.jumpTo),
                    ),
                  ],
                ),
              )),

              Expanded(
                child: _paneWidth(
                  _buildSetFocusedView(currentExercise, theme),
                ),
              ),

              _buildNavigationButtons(theme, l10n),
            ],
          ),
        ),
      ),
    );
  }

  /// FIX #2: Build workout overview for completed workouts
  Widget _buildWorkoutOverview(ThemeData theme) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.scheduledWorkout.workout?.name ?? 'Workout'),
            Text(
              l10n.completedWorkout,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.summarize),
            tooltip: l10n.workoutSummaryLabel,
            onPressed: _showWorkoutSummary,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Workout note
            if (_workoutNoteController.text.isNotEmpty) ...[
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.notes,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l10n.workoutNotes,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _workoutNoteController.text,
                        style: TextStyle(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            // Exercise summaries
            ..._exercises.map((exercise) {
              final exerciseNoteKey = _getExerciseNoteKey(
                exercise.workoutExercise.id,
              );
              final exerciseNoteController =
                  _exerciseNoteControllers[exerciseNoteKey];
              final hasNote =
                  exerciseNoteController != null &&
                  exerciseNoteController.text.isNotEmpty;

              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exercise.exercise.localizedName(
                          Localizations.localeOf(context).languageCode,
                        ),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (exercise.exercise.localizedDescription(
                            Localizations.localeOf(context).languageCode,
                          ) !=
                          null) ...[
                        const SizedBox(height: 4),
                        Text(
                          exercise.exercise.localizedDescription(
                            Localizations.localeOf(context).languageCode,
                          )!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: WatchDemoButton(
                          serverId: exercise.exercise.serverId,
                          exerciseName: exercise.exercise.localizedName(
                            Localizations.localeOf(context).languageCode,
                          ),
                        ),
                      ),
                      if (exercise.workoutExercise.notes != null &&
                          exercise.workoutExercise.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _CoachNoteBanner(note: exercise.workoutExercise.notes!),
                      ],
                      const SizedBox(height: 16),

                      // Sets table header
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 50,
                              child: Text(
                                l10n.setLabel,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                l10n.weight,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                l10n.reps,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Sets data
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: theme.dividerColor),
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(8),
                          ),
                        ),
                        child: Column(
                          children:
                              exercise.templates.map((template) {
                                final weightController =
                                    _getOrCreateSetController(
                                      exercise.workoutExercise.id,
                                      template.setNumber,
                                      'weight',
                                      _weightText(
                                        exercise
                                            .existingSets[template.setNumber]
                                            ?.weight,
                                        DisplayFormat.of(context),
                                      ),
                                    );
                                final repsController =
                                    _getOrCreateSetController(
                                      exercise.workoutExercise.id,
                                      template.setNumber,
                                      'reps',
                                      exercise
                                              .existingSets[template
                                                  .setNumber]
                                              ?.reps
                                              ?.toString() ??
                                          '',
                                    );

                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: theme.dividerColor.withValues(alpha: 
                                          0.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 50,
                                        child: Text(
                                          '${template.setNumber}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          weightController.text.isNotEmpty
                                              ? '${weightController.text} kg'
                                              : '--',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          repsController.text.isNotEmpty
                                              ? _repsLabel(
                                                repsController.text,
                                                AppLocalizations.of(context)!,
                                              )
                                              : '--',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                        ),
                      ),
                      // Exercise note
                      if (hasNote) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.note,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  exerciseNoteController.text,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildSetFocusedView(_ExerciseWithSets exerciseData, ThemeData theme) {
    final l10n = AppLocalizations.of(context)!;
    final hasPremiumAccess = context.watch<AccessProvider>().hasPremiumAccess;
    final currentTemplate = exerciseData.templates[_currentSetIndex];
    final previousSet = exerciseData.previousSets[currentTemplate.setNumber];
    final exerciseNoteKey = _getExerciseNoteKey(
      exerciseData.workoutExercise.id,
    );
    final exerciseNoteController = _exerciseNoteControllers[exerciseNoteKey];
    // A demo from the trainee's trainer, if there is one for this exercise.
    // Its button is the icon alone in the card's corner: a row of its own
    // would push the reps field under the action panel on a phone.
    final hasDemo =
        context.watch<ClientDemoProvider?>()?.mediaFor(
          exerciseData.exercise.serverId,
        ) !=
        null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // forgeOrangeFill, not primaryContainer: the dark scheme leaves
          // that at raw Forge Orange, and white on it is 2.83:1.
          Card(
            color: ForgeColors.forgeOrangeFill,
            child: Stack(
              children: [
                Padding(
              // The title is centred, so the room for the corner button is
              // taken from both sides.
              padding: EdgeInsets.symmetric(
                horizontal: hasDemo ? 48.0 : 16.0,
                vertical: 16.0,
              ),
              child: Column(
                children: [
                  Text(
                    exerciseData.exercise.localizedName(
                      Localizations.localeOf(context).languageCode,
                    ),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (exerciseData.exercise.localizedDescription(
                        Localizations.localeOf(context).languageCode,
                      ) !=
                      null) ...[
                    const SizedBox(height: 8),
                    ExpandableDescription(
                      description:
                          exerciseData.exercise.localizedDescription(
                            Localizations.localeOf(context).languageCode,
                          )!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (exerciseData.workoutExercise.notes != null &&
                      exerciseData.workoutExercise.notes!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _CoachNoteBanner(note: exerciseData.workoutExercise.notes!),
                  ],
                ],
              ),
            ),
                if (hasDemo)
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: WatchDemoButton(
                      serverId: exerciseData.exercise.serverId,
                      exerciseName: exerciseData.exercise.localizedName(
                        Localizations.localeOf(context).languageCode,
                      ),
                      compact: true,
                      foreground: Colors.white,
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // What to lift and what was lifted last time, side by side: the
          // set badge and the "last time" reference share one row, and
          // weight and reps share the card under it. Stacked, the five of
          // them pushed the reps field under the action panel on a phone,
          // so logging a set meant scrolling first (§ "Inputs below the
          // fold" in docs/trainee-screens-audit-2026-10.md).
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: ForgeColors.forgeOrangeFill,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${l10n.setLabel}\n${currentTemplate.setNumber}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child:
                    previousSet != null
                        ? Card(
                          margin: EdgeInsets.zero,
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.history,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      l10n.lastTime,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${previousSet.weight == null ? '-- kg' : '${DisplayFormat.of(context).compact(previousSet.weight!)} kg'} × ${previousSet.reps == null ? '-- ${l10n.reps}' : l10n.repsCount(previousSet.reps!)}',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (exerciseData.previousExerciseNote !=
                                        null &&
                                    exerciseData
                                        .previousExerciseNote!
                                        .isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    exerciseData.previousExerciseNote!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                        : Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.noPreviousDataForSet,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // MergeSemantics: each heading names its field. With
                  // one card per field the card did that; side by side in one
                  // card the two headings merged into the card instead, and
                  // TalkBack read the fields as "0,0" and "0".
                  Expanded(
                    child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.weight, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _getOrCreateSetController(
                            exerciseData.workoutExercise.id,
                            currentTemplate.setNumber,
                            'weight',
                            _weightText(
                              exerciseData
                                  .existingSets[currentTemplate.setNumber]
                                  ?.weight,
                              DisplayFormat.of(context),
                            ),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.next,
                          style: theme.textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            hintText: DisplayFormat.of(context).fieldHint(),
                            border: const OutlineInputBorder(),
                          ),
                          // setState (not just the debounced save) so the
                          // plan-best card reflects the new value
                          // immediately instead of waiting on the save timer.
                          onChanged: (_) {
                            setState(() {});
                            _scheduleSave();
                          },
                        ),
                      ],
                    ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.reps, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _getOrCreateSetController(
                            exerciseData.workoutExercise.id,
                            currentTemplate.setNumber,
                            'reps',
                            exerciseData
                                    .existingSets[currentTemplate.setNumber]
                                    ?.reps
                                    ?.toString() ??
                                '',
                          ),
                          keyboardType: TextInputType.number,
                          // A rep count is a whole number. The number pad
                          // still offers "." and "-", and "8." failed
                          // int.tryParse at save time, so the reps were
                          // dropped without a word.
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(3),
                          ],
                          style: theme.textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(
                            hintText: '0',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            setState(() {});
                            _scheduleSave();
                          },
                        ),
                      ],
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (_planBestSet(exerciseData) case final planBest?
              when hasPremiumAccess) ...[
            PersonalBestCard(
              best: planBest,
              icon: Icons.emoji_events_outlined,
              label: _hasPlan ? l10n.planBest : l10n.workoutBest,
              style: PersonalBestStyle.hero,
              background: theme.colorScheme.tertiaryContainer,
              foreground: theme.colorScheme.onTertiaryContainer,
            ),
            const SizedBox(height: 16),
          ],

          if (hasPremiumAccess && exerciseData.allTimeBest != null) ...[
            PersonalBestCard(
              best: exerciseData.allTimeBest!,
              icon: Icons.emoji_events,
              label: l10n.allTimeBest,
              background: theme.colorScheme.secondaryContainer,
              foreground: theme.colorScheme.onSecondaryContainer,
            ),
            const SizedBox(height: 16),
          ],

          if (_rpeEnabled) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.rpeLabel, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _getOrCreateSetController(
                        exerciseData.workoutExercise.id,
                        currentTemplate.setNumber,
                        'rpe',
                        exerciseData
                                .existingSets[currentTemplate.setNumber]
                                ?.rpe
                                ?.toString() ??
                            '',
                      ),
                      keyboardType: TextInputType.number,
                      style: theme.textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        hintText: '6-10',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => _scheduleSave(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.note_alt, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        l10n.exerciseNotes,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: exerciseNoteController,
                    decoration: InputDecoration(
                      hintText: l10n.exerciseFeelingHint,
                      border: const OutlineInputBorder(),
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.3),
                    ),
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.setsLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...exerciseData.templates.asMap().entries.map((entry) {
                    final index = entry.key;
                    final template = entry.value;
                    final isCurrent = index == _currentSetIndex;
                    final isPast = index < _currentSetIndex;

                    final weightController = _getOrCreateSetController(
                      exerciseData.workoutExercise.id,
                      template.setNumber,
                      'weight',
                      _weightText(
                        exerciseData.existingSets[template.setNumber]?.weight,
                        DisplayFormat.of(context),
                      ),
                    );
                    final repsController = _getOrCreateSetController(
                      exerciseData.workoutExercise.id,
                      template.setNumber,
                      'reps',
                      exerciseData.existingSets[template.setNumber]?.reps
                              ?.toString() ??
                          '',
                    );
                    final typeKey = _getSetControllerKey(
                      exerciseData.workoutExercise.id,
                      template.setNumber,
                      'setType',
                    );
                    final sideKey = _getSetControllerKey(
                      exerciseData.workoutExercise.id,
                      template.setNumber,
                      'side',
                    );
                    final setType = _setTypes[typeKey] ?? SetType.normal;
                    final side = _setSides[sideKey] ?? SetSide.both;
                    final sideSuffix = switch (side) {
                      SetSide.both => '',
                      SetSide.left => ' (L)',
                      SetSide.right => ' (R)',
                    };

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          if (index != _currentSetIndex) {
                            _saveBeforeLeavingSet();
                          }
                          setState(() => _currentSetIndex = index);
                          _savePosition();
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Row(
                            children: [
                              // Tapping the set number opens the set-type/side
                              // menu (Hevy pattern); tapping the row selects it.
                              // The circle stays 32px (this row's own visual
                              // scale) but the tap target around it is grown
                              // to the 44px mobile minimum from CLAUDE.md -
                              // this opens the set-type/side menu one-handed
                              // mid-set, so it is not where to fall short of
                              // that rule.
                              Semantics(
                                // Without this it read as "1" or "W", with
                                // no hint that it opens the set-type menu.
                                button: !widget.isReadOnly,
                                label:
                                    '${l10n.setLabel} ${template.setNumber}, '
                                    '${l10n.setTypeLabel}: ${switch (setType) {
                                      SetType.normal => l10n.setTypeNormal,
                                      SetType.warmup => l10n.setTypeWarmup,
                                      SetType.dropset => l10n.setTypeDropset,
                                      SetType.failure => l10n.setTypeFailure,
                                    }}',
                                excludeSemantics: true,
                                onTap:
                                    widget.isReadOnly
                                        ? null
                                        : () => _showSetOptionsSheet(
                                          typeKey,
                                          sideKey,
                                        ),
                                child: SizedBox(
                                width: 44,
                                height: 44,
                                child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap:
                                    widget.isReadOnly
                                        ? null
                                        : () => _showSetOptionsSheet(
                                          typeKey,
                                          sideKey,
                                        ),
                                child: Center(child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color:
                                        isCurrent
                                            ? ForgeColors.forgeOrangeFill
                                            : isPast
                                            ? theme.colorScheme.tertiary
                                            : theme
                                                .colorScheme
                                                .surfaceContainerHighest,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      switch (setType) {
                                        SetType.normal =>
                                          '${template.setNumber}',
                                        SetType.warmup => 'W',
                                        SetType.dropset => 'D',
                                        SetType.failure => 'F',
                                      },
                                      style: TextStyle(
                                        color:
                                            isCurrent || isPast
                                                ? Colors.white
                                                : theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )),
                                ),
                              ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  isPast &&
                                          weightController.text.isNotEmpty &&
                                          repsController.text.isNotEmpty
                                      ? '${weightController.text} kg × ${_repsLabel(repsController.text, l10n)}$sideSuffix'
                                      : isCurrent
                                      ? l10n.currentSetLabel
                                      : l10n.upcoming,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color:
                                        isPast &&
                                                weightController.text.isNotEmpty
                                            ? null
                                            : theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (!isCurrent)
                                Icon(
                                  Icons.arrow_forward_ios,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Bottom sheet for marking a set as warmup/dropset/failure and flagging
  /// unilateral (left/right) sets. Opened by tapping the set-number circle.
  void _showSetOptionsSheet(String typeKey, String sideKey) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    String typeLabel(SetType t) => switch (t) {
      SetType.normal => l10n.setTypeNormal,
      SetType.warmup => l10n.setTypeWarmup,
      SetType.dropset => l10n.setTypeDropset,
      SetType.failure => l10n.setTypeFailure,
    };
    String sideLabel(SetSide s) => switch (s) {
      SetSide.both => l10n.sideBoth,
      SetSide.left => l10n.sideLeft,
      SetSide.right => l10n.sideRight,
    };

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final currentType = _setTypes[typeKey] ?? SetType.normal;
            final currentSide = _setSides[sideKey] ?? SetSide.both;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.setTypeLabel, style: theme.textTheme.titleMedium),
                    ...SetType.values.map(
                      (t) => ListTile(
                        dense: true,
                        title: Text(typeLabel(t)),
                        trailing:
                            t == currentType
                                ? Icon(
                                  Icons.check,
                                  color: theme.colorScheme.primary,
                                )
                                : null,
                        onTap: () {
                          setState(() => _setTypes[typeKey] = t);
                          setSheetState(() {});
                          _scheduleSave();
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.sideLabel, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    SegmentedButton<SetSide>(
                      segments: [
                        for (final s in SetSide.values)
                          ButtonSegment(value: s, label: Text(sideLabel(s))),
                      ],
                      selected: {currentSide},
                      onSelectionChanged: (selection) {
                        setState(() => _setSides[sideKey] = selection.first);
                        setSheetState(() {});
                        _scheduleSave();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNavigationButtons(ThemeData theme, AppLocalizations l10n) {
    final isFirstExercise = _currentExerciseIndex == 0;
    final isLastExercise = _currentExerciseIndex == _exercises.length - 1;
    final currentExercise = _exercises[_currentExerciseIndex];
    final isLastSet = _currentSetIndex == currentExercise.templates.length - 1;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: _paneWidth(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    _isSaving
                        ? null
                        : (isLastSet && isLastExercise
                            ? _completeWorkout
                            : _nextSet),
                icon: Icon(
                  isLastSet && isLastExercise
                      ? Icons.check
                      : Icons.arrow_forward,
                ),
                label: Text(
                  isLastSet && isLastExercise
                      ? l10n.finishWorkout
                      : isLastSet
                      ? l10n.nextExercise
                      : l10n.nextSet,
                  style: const TextStyle(fontSize: 18),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  // Fills behind white text: kSuccessColor and the dark
                  // scheme's primary both measure under 3:1 against it.
                  backgroundColor:
                      isLastSet && isLastExercise
                          ? ForgeColors.statusOkOnLight
                          : ForgeColors.forgeOrangeFill,
                ),
              ),
            ),
            // With the keyboard up the panel would take most of what is
            // left of the screen; the primary action is all a set needs then.
            if (!keyboardOpen) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        currentExercise.templates.length > 1
                            ? _removeSet
                            : null,
                    icon: const Icon(Icons.remove, size: 16),
                    label: Text(
                      l10n.removeSet,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _addSet,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(
                      l10n.addSet,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            if (!isFirstExercise) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _previousExercise,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(l10n.prevExercise),
                ),
              ),
            ],
            ],
          ],
        )),
      ),
    );
  }

  /// The width every other tab's content keeps on a wide window. Without it
  /// the fields and buttons here stretched across a 1440 px browser, 900 px
  /// wide; the progress bar and the panel's background still span the window.
  static Widget _paneWidth(Widget child) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Breakpoints.contentMaxWidth),
      child: child,
    ),
  );

  void _showWorkoutNotesDialog() {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.workoutNotes),
            content: TextField(
              controller: _workoutNoteController,
              decoration: InputDecoration(
                hintText: l10n.overallWorkoutHint,
                border: const OutlineInputBorder(),
              ),
              maxLines: 5,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.close),
              ),
            ],
          ),
    );
  }

  void _showExerciseList(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        int? supersetPickIndex;
        return StatefulBuilder(
          builder:
              (sheetContext, setSheetState) => SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppLocalizations.of(sheetContext)!.exercises,
                            style: Theme.of(sheetContext).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add),
                            tooltip:
                                AppLocalizations.of(sheetContext)!.addExercise,
                            onPressed: () async {
                              final selected =
                                  await ExerciseSelectionModal.show(
                                    sheetContext,
                                  );
                              if (selected == null || selected.id == null)
                                return;
                              if (!mounted) return;
                              final db = context.read<AppDatabase>();
                              final exerciseData = await db.exerciseDao
                                  .getExerciseById(selected.id!);
                              if (exerciseData == null) return;
                              // Use a placeholder workoutExerciseId — sets are saved via scheduledExercise
                              // We reuse the first exercise's workoutExercise as a reference for the
                              // controller key namespace, using a unique negative id.
                              final tempId = -(_exercises.length + 100);
                              final newExercise = _ExerciseWithSets(
                                exercise: exerciseData,
                                workoutExercise: WorkoutExerciseTableData(
                                  id: tempId,
                                  workoutId:
                                      _exercises
                                          .first
                                          .workoutExercise
                                          .workoutId,
                                  exerciseId: exerciseData.id,
                                  orderPosition: _exercises.length + 1,
                                  notes: null,
                                  syncStatus: 0,
                                  localRev: 0,
                                ),
                                templates: [
                                  WorkoutSetTemplateData(
                                    id: tempId,
                                    workoutExerciseId: tempId,
                                    setNumber: 1,
                                    targetReps: '',
                                    orderPosition: 1,
                                    syncStatus: 0,
                                  ),
                                ],
                                previousSets: const {},
                                existingSets: const {},
                              );
                              await _attachBests(db, [newExercise]);
                              if (!mounted) return;
                              setState(() => _exercises.add(newExercise));
                              setSheetState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _exercises.length,
                        itemBuilder: (context, index) {
                          final exercise = _exercises[index];
                          final isCurrent = index == _currentExerciseIndex;
                          final l10n = AppLocalizations.of(context)!;
                          final theme = Theme.of(context);
                          final partnerIdx = _supersetPartnerIndex(index);
                          final isInSuperset = partnerIdx != null;
                          final isSelected = supersetPickIndex == index;
                          final isPendingPartner =
                              supersetPickIndex != null && !isSelected;

                          // Chain connector drawn below an item when the next item is its superset partner
                          final showChainBelow =
                              index + 1 < _exercises.length &&
                              _exercises[index + 1].supersetGroupId != null &&
                              _exercises[index + 1].supersetGroupId ==
                                  exercise.supersetGroupId;

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                tileColor:
                                    isSelected
                                        ? theme.colorScheme.primaryContainer
                                        : isInSuperset
                                        ? theme.colorScheme.secondaryContainer
                                            .withValues(alpha: 0.4)
                                        : null,
                                leading: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor:
                                          isCurrent || isInSuperset
                                              ? ForgeColors.forgeOrangeFill
                                              : theme
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                      child: Text(
                                        '${index + 1}',
                                        style: TextStyle(
                                          color:
                                              isCurrent || isInSuperset
                                                  ? Colors.white
                                                  : null,
                                        ),
                                      ),
                                    ),
                                    if (isInSuperset)
                                      Positioned(
                                        right: -4,
                                        top: -4,
                                        child: Icon(
                                          Icons.link,
                                          size: 14,
                                          color: theme.colorScheme.secondary,
                                        ),
                                      ),
                                  ],
                                ),
                                title: Text(
                                  exercise.exercise.localizedName(
                                    Localizations.localeOf(
                                      context,
                                    ).languageCode,
                                  ),
                                  style: TextStyle(
                                    fontWeight:
                                        isCurrent
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                  ),
                                ),
                                subtitle: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        l10n.setTemplatesCount(
                                          exercise.templates.length,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isInSuperset) ...[
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          l10n.superset,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: theme.colorScheme.secondary,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                trailing:
                                    isSelected
                                        ? Icon(
                                          Icons.link,
                                          color: theme.colorScheme.primary,
                                        )
                                        : null,
                                onTap: () {
                                  if (supersetPickIndex != null) {
                                    // Second selection — link as superset
                                    if (supersetPickIndex != index) {
                                      setState(() {
                                        // If either already has a group, break it first
                                        final existingGroupA =
                                            _exercises[supersetPickIndex!]
                                                .supersetGroupId;
                                        final existingGroupB =
                                            exercise.supersetGroupId;
                                        if (existingGroupA != null) {
                                          for (final e in _exercises) {
                                            if (e.supersetGroupId ==
                                                existingGroupA)
                                              e.supersetGroupId = null;
                                          }
                                        }
                                        if (existingGroupB != null) {
                                          for (final e in _exercises) {
                                            if (e.supersetGroupId ==
                                                existingGroupB)
                                              e.supersetGroupId = null;
                                          }
                                        }
                                        final groupId = _nextSupersetGroupId++;
                                        _exercises[supersetPickIndex!]
                                            .supersetGroupId = groupId;
                                        exercise.supersetGroupId = groupId;
                                      });
                                    }
                                    setSheetState(
                                      () => supersetPickIndex = null,
                                    );
                                  } else {
                                    _pendingExerciseSave = _saveCurrentExercise(
                                      flushIme: true,
                                    );
                                    setState(() {
                                      _currentExerciseIndex = index;
                                      _currentSetIndex = 0;
                                    });
                                    _savePosition();
                                    Navigator.pop(sheetContext);
                                  }
                                },
                                onLongPress: () async {
                                  setSheetState(() => supersetPickIndex = null);
                                  final action = await showDialog<String>(
                                    context: sheetContext,
                                    builder:
                                        (ctx) => SimpleDialog(
                                          title: Text(
                                            exercise.exercise.localizedName(
                                              Localizations.localeOf(
                                                ctx,
                                              ).languageCode,
                                            ),
                                          ),
                                          children: [
                                            if (isInSuperset)
                                              SimpleDialogOption(
                                                onPressed:
                                                    () => Navigator.pop(
                                                      ctx,
                                                      'unlink',
                                                    ),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.link_off),
                                                    const SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        l10n.removeSupersetLink,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            else
                                              SimpleDialogOption(
                                                onPressed:
                                                    () => Navigator.pop(
                                                      ctx,
                                                      'superset',
                                                    ),
                                                child: Row(
                                                  children: [
                                                    const Icon(Icons.link),
                                                    const SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        l10n.superset,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            if (_exercises.length > 1)
                                              SimpleDialogOption(
                                                onPressed:
                                                    () => Navigator.pop(
                                                      ctx,
                                                      'delete',
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.delete,
                                                      color: ForgeColors.statusBadFor(Theme.of(context).brightness),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Flexible(
                                                      child: Text(
                                                        l10n.delete,
                                                        style: TextStyle(
                                                          color: ForgeColors.statusBadFor(Theme.of(context).brightness),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                  );
                                  if (action == 'unlink') {
                                    final groupId = exercise.supersetGroupId;
                                    setState(() {
                                      for (final e in _exercises) {
                                        if (e.supersetGroupId == groupId)
                                          e.supersetGroupId = null;
                                      }
                                    });
                                    setSheetState(() {});
                                  } else if (action == 'superset') {
                                    setSheetState(
                                      () => supersetPickIndex = index,
                                    );
                                  } else if (action == 'delete') {
                                    // Destructive, so confirmed first. And the
                                    // current exercise stays current: removing
                                    // one above it used to shift the list
                                    // under the index, moving the user on to
                                    // the next exercise without a word.
                                    if (!context.mounted) return;
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder:
                                          (dialogContext) => AlertDialog(
                                            content: Text(
                                              l10n.removeExerciseConfirmBody(
                                                exercise.exercise.localizedName(
                                                  Localizations.localeOf(
                                                    context,
                                                  ).languageCode,
                                                ),
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed:
                                                    () => Navigator.pop(
                                                      dialogContext,
                                                      false,
                                                    ),
                                                child: Text(l10n.cancel),
                                              ),
                                              TextButton(
                                                onPressed:
                                                    () => Navigator.pop(
                                                      dialogContext,
                                                      true,
                                                    ),
                                                child: Text(l10n.remove),
                                              ),
                                            ],
                                          ),
                                    );
                                    if (confirmed != true || !mounted) return;
                                    setState(() {
                                      final wasCurrent =
                                          index == _currentExerciseIndex;
                                      _exercises.removeAt(index);
                                      if (index < _currentExerciseIndex) {
                                        _currentExerciseIndex--;
                                      }
                                      if (_currentExerciseIndex >=
                                          _exercises.length) {
                                        _currentExerciseIndex =
                                            _exercises.length - 1;
                                      }
                                      if (wasCurrent) _currentSetIndex = 0;
                                    });
                                    _savePosition();
                                    setSheetState(() {});
                                  }
                                },
                              ),
                              if (showChainBelow)
                                Padding(
                                  padding: const EdgeInsets.only(left: 28),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.more_vert,
                                        size: 16,
                                        color: theme.colorScheme.secondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        l10n.superset,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: theme.colorScheme.secondary,
                                        ),
                                      ),
                                      Expanded(
                                        child: Divider(
                                          color: theme.colorScheme.secondary,
                                          thickness: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    if (supersetPickIndex != null)
                      Container(
                        color:
                            Theme.of(sheetContext).colorScheme.primaryContainer,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.link,
                              color: Theme.of(sheetContext).colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                AppLocalizations.of(
                                  sheetContext,
                                )!.supersetPickHint,
                              ),
                            ),
                            TextButton(
                              onPressed:
                                  () => setSheetState(
                                    () => supersetPickIndex = null,
                                  ),
                              child: Text(
                                AppLocalizations.of(sheetContext)!.cancel,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
        );
      },
    );
  }
}

/// Workout Summary Dialog - Using Column/Row layout
class WorkoutSummaryDialog extends StatelessWidget {
  final String workoutName;
  final List<_ExerciseWithSets> exercises;
  final String workoutNote;
  final TextEditingController? Function(
    int workoutExerciseId,
    int setNumber,
    String field,
  )
  getController;
  final TextEditingController? Function(int workoutExerciseId)
  getExerciseNoteController;
  const WorkoutSummaryDialog({
    super.key,
    required this.workoutName,
    required this.exercises,
    required this.workoutNote,
    required this.getController,
    required this.getExerciseNoteController,
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 700),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(28),
                  topRight: Radius.circular(28),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    color: ThemeProvider.kSuccessColor,
                    size: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.workoutComplete,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(workoutName, style: theme.textTheme.bodyLarge),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: AppLocalizations.of(context)!.close,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),

            // Scrollable content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Workout note
                    if (workoutNote.isNotEmpty) ...[
                      Card(
                        color: theme.colorScheme.secondaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.notes,
                                    color:
                                        theme.colorScheme.onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    l10n.workoutNotes,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color:
                                              theme
                                                  .colorScheme
                                                  .onSecondaryContainer,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                workoutNote,
                                style: TextStyle(
                                  color: theme.colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    Text(
                      l10n.exercisesSummary,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Exercise summaries
                    ...exercises.map((exercise) {
                      final exerciseNoteController = getExerciseNoteController(
                        exercise.workoutExercise.id,
                      );
                      final hasNote =
                          exerciseNoteController != null &&
                          exerciseNoteController.text.isNotEmpty;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                exercise.exercise.localizedName(
                                  Localizations.localeOf(context).languageCode,
                                ),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Sets table header
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(8),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 50,
                                      child: Text(
                                        l10n.setLabel,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        l10n.weight,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        l10n.reps,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Sets data
                              Container(
                                decoration: BoxDecoration(
                                  border: Border.all(color: theme.dividerColor),
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(8),
                                  ),
                                ),
                                child: Column(
                                  children:
                                      exercise.templates.map((template) {
                                        final weightController = getController(
                                          exercise.workoutExercise.id,
                                          template.setNumber,
                                          'weight',
                                        );
                                        final repsController = getController(
                                          exercise.workoutExercise.id,
                                          template.setNumber,
                                          'reps',
                                        );

                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                            horizontal: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            border: Border(
                                              bottom: BorderSide(
                                                color: theme.dividerColor
                                                    .withValues(alpha: 0.5),
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 50,
                                                child: Text(
                                                  '${template.setNumber}',
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  weightController?.text ??
                                                      '--',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  repsController?.text ?? '--',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                ),
                              ),

                              // Exercise note
                              if (hasNote) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.note,
                                        size: 16,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          exerciseNoteController.text,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                fontStyle: FontStyle.italic,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ],
                ),
              ),
            ),

            // Footer
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.check),
                  label: Text(l10n.done),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseWithSets {
  final ExerciseTableData exercise;
  final WorkoutExerciseTableData workoutExercise;
  List<WorkoutSetTemplateData> templates;
  final Map<int, WorkoutSetTableData> previousSets;
  final Map<int, WorkoutSetTableData> existingSets;
  final String? previousExerciseNote;
  int? scheduledExerciseId;
  int? supersetGroupId;
  // The all-time PB for the exercise in [exercise], from every completed
  // session (including ones under other workouts). Null if it has never been
  // logged with a weight — and mutable because swapping the exercise in this
  // slot changes whose PB this is. See `_attachBests`.
  PersonalBestSet? allTimeBest;
  // The best set for [exercise] across the *completed* sessions of the plan
  // this workout was scheduled under — or, for a session with no plan, of this
  // workout. Excludes the session in progress, which `_planBestSet` folds back
  // in from the text fields. Mutable for the same reason [allTimeBest] is.
  PersonalBestSet? planBest;
  _ExerciseWithSets({
    required this.exercise,
    required this.workoutExercise,
    required this.templates,
    required this.previousSets,
    this.scheduledExerciseId,
    required this.existingSets,
    this.previousExerciseNote,
    this.supersetGroupId,
  });
}

/// A trainer's guidance on one exercise (`WorkoutExercise.notes`), shown
/// read-only. Deliberately not the same widget as the note cards above it —
/// those render the *client's own* note (workout- or session-scoped, and
/// editable here); this one is the coach's, round-trips through sync same as
/// everything else on the workout, and the trainee has no way to change it
/// from this screen. A distinct icon plus a label carries that difference —
/// color alone would fail a colorblind reader, per CLAUDE.md.
class _CoachNoteBanner extends StatelessWidget {
  final String note;

  const _CoachNoteBanner({required this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      label: '${l10n.coachNote}: $note',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.record_voice_over_outlined,
              size: 18,
              color: theme.colorScheme.onTertiaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.coachNote,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
