import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/day_draft_editor.dart';
import 'package:ForgeForm/core/utils/pane_reads.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_draft.dart';

// The drafts used to be declared here; tests and screens still import them from
// this file.
export 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_draft.dart';

/// Drives the Workout Builder's create/edit state machine.
///
/// Two layers of state: the plan-level create/assign flow (`isNew`/
/// `createPlan`), and — once a plan exists — the list of the plan's days and
/// an editable draft of whichever one is selected. A day's exercises and
/// sets live only in [draft] until [saveDraft] is called; nothing is sent to
/// the server mid-edit, so switching away or discarding costs nothing.
///
/// A client can have more than one plan. [plans] holds all of them and
/// [currentPlan] is whichever one is open — the client's active plan (or the
/// first, if none is) until the trainer picks another with [selectPlan].
/// [planWorkouts] and every plan-scoped write ([saveDraft], [deleteCurrentDay],
/// …) act on [currentPlan], never on the client's active plan specifically —
/// those are the same thing only until the trainer switches.
class WorkoutBuilderProvider extends ChangeNotifier implements DayDraftEditor {
  final TrainerConsoleRepository _repository;

  WorkoutBuilderProvider({TrainerConsoleRepository? repository})
    : _repository = repository ?? TrainerConsoleRepository();

  /// Every read and write the builder makes of the client's plan and days.
  /// A refresh a write overlapped is read again once the write settles.
  late final PaneReads _reads = PaneReads(
    onRefreshOwed: () {
      final clientId = _loadedClientId;
      if (clientId != null) unawaited(refresh(clientId));
    },
  );

  bool _isNew = false;
  List<ProgrammeSummary> _programmes = [];
  bool _programmesFailed = false;

  /// Every plan the client has, newest first — as the summary returned it.
  List<WorkoutPlanSummary> _plans = [];

  /// The plan open in the builder. Starts as the client's active plan (or
  /// the first, if none is), and otherwise only ever changes at the
  /// trainer's own request ([selectPlan]) or when it's the one that just
  /// changed under them ([createPlan], [deletePlan], [activatePlan]).
  String? _selectedPlanId;
  bool _isLoading = false;
  bool _isSaving = false;
  ConsoleError? _error;
  String? _loadedClientId;
  bool _isDeletingPlan = false;
  bool _isActivatingPlan = false;
  bool _isSchedulingPlan = false;
  bool _isExtendingPlan = false;
  ConsoleError? _planError;

  /// The day the client's active plan runs out, as the summary last said.
  DateTime? _activePlanEndsOn;

  /// Whether the plan and the templates have come back for the loaded
  /// client — by a load, or by a refresh after a load that failed.
  bool _planLoaded = false;

  /// Bumped by every [load] that takes what is shown off screen: another
  /// client, or the same one selected again. A write belongs to the
  /// generation it began in ([_write]), and its answer is applied only
  /// while the builder is still in it.
  ///
  /// It replaced a comparison of client ids, which can't tell one load of a
  /// client from the next. Create a plan for A, switch to B and back to A
  /// before the create answers, and the ids match again: the answer was
  /// applied, its days read superseded the second load of A, and that load
  /// returned without ending its loading state — a skeleton that stayed up
  /// until the trainer switched client.
  int _clientGeneration = 0;

  bool get isNew => _isNew;
  /// The trainer's library, to start a client's plan from.
  List<ProgrammeSummary> get programmes => _programmes;

  /// Whether the last read of the programmes failed: the create flow then says
  /// so and offers [reloadProgrammes], rather than claiming there are none.
  bool get programmesFailed => _programmesFailed;
  List<WorkoutPlanSummary> get plans => _plans;

  WorkoutPlanSummary? get currentPlan {
    final id = _selectedPlanId;
    if (id == null) return null;
    for (final plan in _plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }

  /// The plan the client is training — the one of [plans] flagged active —
  /// or null when none is, or when more than one is. The server allows at
  /// most one active plan, but only since it started enforcing that on
  /// writes: a plan created before then kept `IsActive = true` for good, so
  /// a client can still hold several. Read this, never [WorkoutPlanSummary.
  /// isActive] alone, to decide what the screen calls active — two plans
  /// both saying "Active" leave the trainer nothing to press, and pressing
  /// "Set active" on either is exactly what settles it.
  String? get activePlanId {
    String? found;
    for (final plan in _plans) {
      if (!plan.isActive) continue;
      if (found != null) return null;
      found = plan.id;
    }
    return found;
  }

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  ConsoleError? get error => _error;
  String? get loadedClientId => _loadedClientId;
  bool get isDeletingPlan => _isDeletingPlan;
  bool get isActivatingPlan => _isActivatingPlan;
  bool get isSchedulingPlan => _isSchedulingPlan;
  bool get isExtendingPlan => _isExtendingPlan;
  DateTime? get activePlanEndsOn => _activePlanEndsOn;
  ConsoleError? get planError => _planError;

  /// Whether the last refresh failed, so the plan and days shown are older
  /// than they could be. Not while the builder or its days show an error of
  /// their own, which has its own Retry.
  bool get refreshFailed =>
      _reads.refreshFailed && _error == null && _daysError == null;

  // ── Days (workouts) under the current plan ──────────────────────────────

  List<ClientWorkout> _allWorkouts = [];
  List<ClientExerciseOption> _exerciseLibrary = [];
  bool _isLoadingDays = false;
  ConsoleError? _daysError;

  String? _selectedWorkoutId; // null while editing a brand-new day
  WorkoutDraft? _draft;
  WorkoutDraft? _savedSnapshot; // what `_draft` looked like right after load/save
  bool _isSavingDay = false;
  bool _isDeletingDay = false;
  ConsoleError? _dayError;

  /// The current plan's days, in no particular server-guaranteed order —
  /// newest-created last, which is how the screen lists them.
  List<ClientWorkout> get planWorkouts {
    final planId = currentPlan?.id;
    if (planId == null) return const [];
    return _allWorkouts.where((w) => w.planIds.contains(planId)).toList();
  }

  @override
  List<ClientExerciseOption> get exerciseLibrary => _exerciseLibrary;

  /// Where a demo video for [exerciseId] is filed, or null when none can be
  /// attached to it (or the library has not loaded). The id a draft's exercise
  /// carries is the *client's*, which for a copy of the trainer's own exercise
  /// is not the one the demo hangs from — the server says which, per exercise.
  @override
  String? mediaExerciseIdFor(String exerciseId) {
    for (final option in _exerciseLibrary) {
      if (option.id == exerciseId) return option.mediaExerciseId;
    }
    return null;
  }
  bool get isLoadingDays => _isLoadingDays;
  ConsoleError? get daysError => _daysError;
  String? get selectedWorkoutId => _selectedWorkoutId;
  @override
  WorkoutDraft? get draft => _draft;
  @override
  bool get isSavingDay => _isSavingDay;
  @override
  bool get isDeletingDay => _isDeletingDay;
  @override
  ConsoleError? get dayError => _dayError;

  @override
  bool get isDraftDirty {
    final draft = _draft;
    final snapshot = _savedSnapshot;
    if (draft == null) return false;
    if (snapshot == null) return true; // a new, never-saved day
    return !draft.sameContentAs(snapshot);
  }

  /// Loads the trainer's programmes for the create flow plus the client's active plan for
  /// the read-only view, then the plan's days.
  ///
  /// [keepShown] is a refresh ([refresh]). One that arrives while a load or
  /// [loadDays] is still reading becomes a load itself and supersedes it
  /// ([PaneReads.start]): the read in flight may have been answered before the
  /// change was committed.
  ///
  /// Superseding a read is not the same as starting over, though. A refresh
  /// that overtakes a [loadDays] of the client on screen still reads in place
  /// ([_refreshInPlace]) and finishes that read's job, rather than running
  /// this method's body: that body clears the plan and the open day and
  /// shows the whole builder's skeleton, and [loadDays] had done neither. It
  /// used to run it, and so discarded a day with unsaved edits without
  /// asking — a trainer who created a plan with an edited day open, and whose
  /// refresh landed while the new plan's days were loading, lost the edits.
  /// Overtaking a load of the same client runs the body again, which clears
  /// nothing that load hadn't cleared already.
  Future<void> load(String clientId, {bool keepShown = false}) async {
    final sameClient = _loadedClientId == clientId;
    final read = _reads.start(keepShown: keepShown, shown: sameClient);
    if (read.keep || (keepShown && sameClient && !_isLoading)) {
      return _refreshInPlace(clientId, read);
    }

    final generation = ++_clientGeneration;
    _isLoading = true;
    _isLoadingDays = false;
    _error = null;
    _daysError = null;
    _planError = null;
    _plans = [];
    _activePlanEndsOn = null;
    _selectedPlanId = null;
    _planLoaded = false;
    _loadedClientId = clientId;
    _resetDayState();
    // The last generation's writes may still be in flight. What they write
    // is off screen now, so they hold up none of this generation's reads,
    // and their spinners and disabled buttons were about that client, not
    // this one; [_write] leaves those alone when it settles.
    _reads.forgetWrites();
    _isSaving = false;
    _isDeletingPlan = false;
    _isSchedulingPlan = false;
    _isExtendingPlan = false;
    _isSavingDay = false;
    _isDeletingDay = false;
    _isCreatingExercise = false;
    notifyListeners();

    try {
      final results = await Future.wait([
        _ownProgrammes(),
        _repository.getClientWorkoutSummary(clientId),
      ]);
      if (!read.settle()) {
        _endOvertakenLoad(generation);
        return;
      }
      _takeProgrammes(results[0] as List<ProgrammeSummary>?);
      final summary = results[1] as ClientWorkoutSummary;
      _plans = summary.effectivePlans;
      _activePlanEndsOn = summary.activePlanEndsOn;
      _selectedPlanId =
          summary.currentPlan?.id ?? (_plans.isEmpty ? null : _plans.first.id);
      _planLoaded = true;
      // A client with no plan lands straight in the create flow — there's
      // nothing to show them otherwise.
      _isNew = _plans.isEmpty;
    } catch (_) {
      if (!read.settle(failed: true)) {
        _endOvertakenLoad(generation);
        return;
      }
      _error = ConsoleError.loadWorkoutPlans;
    }
    _isLoading = false;
    notifyListeners();

    if (_plans.isNotEmpty) {
      await loadDays(clientId);
    }
  }

  /// A load whose answer a later read took over still ends its loading
  /// state, unless that read is itself a load, which raised its own.
  ///
  /// A later load bumps the generation and ends the state when it settles.
  /// Anything else that takes over — a days read, say — never raised it,
  /// and so never lowers it: returning here without a word left the
  /// builder's skeleton up until the next client switch.
  void _endOvertakenLoad(int generation) {
    if (generation != _clientGeneration || !_isLoading) return;
    _isLoading = false;
    notifyListeners();
  }

  /// Loads the client's workouts and exercise library — everything the day
  /// editor needs. Called once a plan exists to show its days against.
  Future<void> loadDays(String clientId) async {
    final read = _reads.start();
    _isLoadingDays = true;
    _daysError = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _repository.getClientWorkouts(clientId),
        _repository.getClientExerciseLibrary(clientId),
      ]);
      if (!read.settle() || _overlappedOwnWrite(read)) return;
      _allWorkouts = results[0] as List<ClientWorkout>;
      _exerciseLibrary = results[1] as List<ClientExerciseOption>;
      // Land on the first existing day rather than an empty editor — "no day
      // selected" and "no days yet" are different states, and only the second
      // one is actually empty.
      if (_draft == null && planWorkouts.isNotEmpty) {
        _open(planWorkouts.first);
      }
    } catch (_) {
      if (!read.settle(failed: true)) return;
      _daysError = ConsoleError.loadClientWorkouts;
    }
    _isLoadingDays = false;
    notifyListeners();
  }

  // ── Refreshing in place ──────────────────────────────────────────────────

  /// Bumped when a [refresh] replaces the open day's draft with the server's
  /// copy. The editor builds its text fields from the draft once, when the day
  /// is opened; the screen keys the editor on this so they are built again
  /// from the new copy instead of still showing the old one.
  int _draftRevision = 0;
  @override
  int get draftRevision => _draftRevision;

  /// Re-reads the client's plan and days in place — the console heard that
  /// their workouts changed (`docs/sync-architecture.md`, part four).
  ///
  /// Nothing is taken off screen while it reads, and a read that fails
  /// changes nothing but [refreshFailed]. Reads are ordered like every
  /// console pane's ([PaneReads]): the latest one asked wins, and one that
  /// arrives during a load supersedes it. A refresh a save, delete or create
  /// overlapped is read again once that write settles, since its answer may
  /// be from before it.
  ///
  /// Where the plan itself changed, it lands where [load] would — the plan
  /// that now exists and its first day, or the create flow if there is none —
  /// with one exception, which is the rule for the whole refresh: the open day
  /// is the trainer's. A draft with unsaved edits is left exactly as it is
  /// while the rest of the pane updates around it; only a clean one takes the
  /// server's copy. It is the same rule the device's pull keeps for a row with
  /// an unsent change.
  Future<void> refresh(String clientId) => load(clientId, keepShown: true);

  /// Whether one of the builder's own writes overlapped [read], a load whose
  /// answer is then not applied: it is read again once the write settles,
  /// and the loading state it raised stays up until that read lands.
  ///
  /// [PaneReads] applies a load across a write, because a load is the
  /// trainer's navigation and the pane shows a skeleton while it runs. The
  /// builder's days read, and a refresh that took one over, are not that:
  /// they read the very days a save or a delete changes, with the editor
  /// still open. Applied, an answer from before a save put the saved day
  /// back as it was, and one from before a delete put the deleted day back
  /// in the list. A refresh the same write overlapped was already read
  /// again; these now are too.
  bool _overlappedOwnWrite(PaneRead read) {
    if (!read.overlappedWrite) return false;
    _reads.readAgainAfterWrites();
    return true;
  }

  /// [read] is a refresh, or a load that took over a [loadDays] still in
  /// flight, whose job — the days, and the loading state it raised — it then
  /// finishes.
  Future<void> _refreshInPlace(String clientId, PaneRead read) async {
    // The programmes are the create flow's list, and nothing the client does
    // moves them: a trainer builds one in the Programmes section and comes
    // back. So they are read again whenever the create flow is what is shown
    // (or a read of them failed, or the first load never got them) — a list of
    // summaries, small beside the library below.
    final withTemplates = !_planLoaded || _isNew || _programmesFailed;
    // The library is the whole built-in catalogue plus the client's and the
    // trainer's own — about 750 KB — and a refresh runs on every live event,
    // on focus and on reconnect. So it is read by `loadDays` for each client,
    // and here only when that read failed (docs/mobile-data-usage.md).
    //
    // The catalogue doesn't move while a client is open, and the trainer's
    // own additions are put in as they are made (`createExercise`). One thing
    // does change it unseen: a custom exercise the client creates on their
    // phone. It reaches the trainer's picker on the next client switch or
    // reload, not live. The event that announces it can't say so — exercises
    // share the `workouts` area with every workout and plan change — and
    // reading the library again on each of those is the cost this removed.
    final withLibrary = _exerciseLibrary.isEmpty;
    final List<Object?> results;
    try {
      results = await Future.wait<Object?>([
        _repository.getClientWorkoutSummary(clientId),
        _repository.getClientWorkouts(clientId),
        if (withLibrary) _repository.getClientExerciseLibrary(clientId),
        if (withTemplates) _ownProgrammes(),
      ]);
    } catch (_) {
      if (!read.settle(failed: true)) return;
      // Days that never arrived fail the way loadDays would have: this read
      // took over their read, or reads again for one a write overlapped.
      if (_isLoadingDays) {
        _isLoadingDays = false;
        _daysError = ConsoleError.loadClientWorkouts;
      }
      notifyListeners();
      return;
    }
    if (!read.settle() || _overlappedOwnWrite(read)) return;

    final summary = results[0] as ClientWorkoutSummary;
    _activePlanEndsOn = summary.activePlanEndsOn;
    _takeRefresh(
      plans: summary.effectivePlans,
      currentPlan: summary.currentPlan,
      workouts: results[1] as List<ClientWorkout>,
      library: withLibrary ? results[2] as List<ClientExerciseOption> : null,
      templates: withTemplates,
      programmes: withTemplates ? results.last as List<ProgrammeSummary>? : null,
    );
    notifyListeners();
  }

  void _takeRefresh({
    required List<WorkoutPlanSummary> plans,
    required WorkoutPlanSummary? currentPlan,
    required List<ClientWorkout> workouts,
    required List<ClientExerciseOption>? library,
    required bool templates,
    required List<ProgrammeSummary>? programmes,
  }) {
    final dirty = isDraftDirty;
    final previousSelectedId = _selectedPlanId;
    final previousPlan = this.currentPlan;
    final selectedStillExists = plans.any((p) => p.id == previousSelectedId);
    // Days that never loaded — their read failed, or this one took it over
    // while it was still in flight — land where loadDays would have put them.
    final daysUnread = _daysError != null || _isLoadingDays;
    _isLoadingDays = false;
    // The client's last plan was deleted elsewhere. Unsaved edits hold the
    // pane where it is until the trainer saves or discards them, rather than
    // dropping into the create flow, which would discard the draft. While
    // another plan remains, the builder moves to it below and the draft is
    // left open by the `dirty` return further down.
    if (plans.isEmpty && previousPlan != null && dirty) return;

    if (templates) _takeProgrammes(programmes);
    // A refresh is also how a builder whose first load failed recovers.
    if (!_planLoaded) _error = null;
    _planLoaded = true;
    _plans = plans;

    if (plans.isEmpty) {
      // No plans, or none any more: where load() lands a client with none.
      _isNew = true;
      _selectedPlanId = null;
      _resetDayState();
      return;
    }

    // A plan that has appeared ends the create flow load() put a client with
    // no plan in. One the trainer opened themselves, over a plan, is theirs,
    // like a draft, and stays open.
    final trainerStartedCreate = _isNew && previousPlan != null;
    if (!trainerStartedCreate) _isNew = false;

    // Keep the trainer's own selection if it still exists; otherwise land
    // where load() would — the active plan, or the first.
    final landedOnDifferentPlan = !selectedStillExists;
    _selectedPlanId = selectedStillExists
        ? previousSelectedId
        : (currentPlan?.id ?? plans.first.id);

    _allWorkouts = workouts;
    if (library != null) _exerciseLibrary = library;
    _daysError = null;
    if (dirty) return;
    _openServerDay(landOnFirstDay: landedOnDifferentPlan || daysUnread);
  }

  /// Gives a clean open day the server's copy, or — when it isn't in the
  /// plan any more — lands on the plan's first day where [load] would have
  /// ([landOnFirstDay]: the plan appeared or changed, or its days had never
  /// loaded), or closes the editor.
  ///
  /// Only when the copy differs: a refresh that follows the trainer's own
  /// save finds what they saved, and rebuilding the editor then would only
  /// take their cursor away.
  ///
  /// Measured against the plan's days, not every workout the client has. A
  /// new plan assigned elsewhere may not contain the day that was open, and
  /// keeping it open left the editor showing a day the list beside it didn't.
  void _openServerDay({required bool landOnFirstDay}) {
    final days = planWorkouts;
    final selectedId = _selectedWorkoutId;
    final fresh = selectedId == null
        ? null
        : days.where((w) => w.id == selectedId).firstOrNull;
    if (fresh != null) {
      final copy = WorkoutDraft.fromExisting(fresh);
      final snapshot = _savedSnapshot;
      if (snapshot != null && copy.sameContentAs(snapshot)) return;
      _draft = copy;
      _savedSnapshot = WorkoutDraft.fromExisting(fresh);
      _draftRevision++;
      return;
    }
    if (landOnFirstDay && days.isNotEmpty) {
      _open(days.first);
    } else if (selectedId != null) {
      _selectedWorkoutId = null;
      _draft = null;
      _savedSnapshot = null;
    }
  }

  void _resetDayState() {
    _allWorkouts = [];
    _exerciseLibrary = [];
    _selectedWorkoutId = null;
    _draft = null;
    _savedSnapshot = null;
    _dayError = null;
  }

  // ── Selecting a plan ─────────────────────────────────────────────────────

  /// Switches the builder to one of [plans] and opens its first day, or
  /// shows "no days yet" if it has none. Callers must confirm with the
  /// trainer first when [isDraftDirty] is true — this always discards
  /// whatever draft exists, the same as [selectDay].
  void selectPlan(String planId) {
    if (planId == _selectedPlanId) return;
    if (!_plans.any((p) => p.id == planId)) return;
    _selectedPlanId = planId;
    _planError = null;
    _dayError = null;
    final days = planWorkouts;
    if (days.isEmpty) {
      _selectedWorkoutId = null;
      _draft = null;
      _savedSnapshot = null;
    } else {
      _open(days.first);
    }
    notifyListeners();
  }

  // ── Selecting / starting a day ───────────────────────────────────────────

  /// Selects an existing day for editing, or starts a new one when [workout]
  /// is null. Callers must confirm with the trainer first when
  /// [isDraftDirty] is true — this always discards whatever draft exists.
  void selectDay(ClientWorkout? workout) {
    _open(workout);
    notifyListeners();
  }

  void _open(ClientWorkout? workout) {
    _dayError = null;
    if (workout == null) {
      _selectedWorkoutId = null;
      _draft = WorkoutDraft.blank();
      _savedSnapshot = null;
    } else {
      _selectedWorkoutId = workout.id;
      _draft = WorkoutDraft.fromExisting(workout);
      _savedSnapshot = WorkoutDraft.fromExisting(workout);
    }
  }

  /// Throws away the open day's unsaved edits without opening another day:
  /// an existing day goes back to what was last saved, and a new one gives
  /// way to the plan's first day, as [load] would land, or to none.
  ///
  /// The phone's day editor leaves this way. [closeDayEditor] would do for
  /// the phone's list, which shows no draft — but a window widened past the
  /// desktop breakpoint afterwards would then open on no day at all, rather
  /// than on the day the trainer was just looking at.
  void discardDraftEdits() {
    final selectedId = _selectedWorkoutId;
    final saved = selectedId == null
        ? null
        : planWorkouts.where((w) => w.id == selectedId).firstOrNull;
    final landing = saved ?? planWorkouts.firstOrNull;
    if (landing != null) {
      _open(landing);
    } else {
      _selectedWorkoutId = null;
      _draft = null;
      _savedSnapshot = null;
      _dayError = null;
    }
    _draftRevision++;
    notifyListeners();
  }

  void closeDayEditor() {
    _selectedWorkoutId = null;
    _draft = null;
    _savedSnapshot = null;
    notifyListeners();
  }

  // ── Editing the draft ────────────────────────────────────────────────────

  @override
  void updateDayName(String name) {
    _draft?.name = name;
    notifyListeners();
  }

  @override
  void updateDayDescription(String? description) {
    _draft?.description = description;
    notifyListeners();
  }

  @override
  void updateDayDifficulty(int difficulty) {
    _draft?.difficulty = difficulty;
    notifyListeners();
  }

  @override
  void updateDayDuration(int minutes) {
    _draft?.estimatedDurationMinutes = minutes;
    notifyListeners();
  }

  @override
  void addExercise(ClientExerciseOption option) {
    _draft?.addExercise(option);
    notifyListeners();
  }

  @override
  void removeExercise(int index) {
    _draft?.removeExercise(index);
    notifyListeners();
  }

  @override
  void moveExercise(int oldIndex, int newIndex) {
    _draft?.moveExercise(oldIndex, newIndex);
    notifyListeners();
  }

  @override
  void updateExerciseNote(int index, String? note) {
    _draft?.updateExerciseNote(index, note);
    notifyListeners();
  }

  @override
  void addSet(int exerciseIndex) {
    _draft?.addSet(exerciseIndex);
    notifyListeners();
  }

  @override
  void removeSet(int exerciseIndex, int setIndex) {
    _draft?.removeSet(exerciseIndex, setIndex);
    notifyListeners();
  }

  @override
  void updateSetReps(int exerciseIndex, int setIndex, String reps) {
    _draft?.updateSetReps(exerciseIndex, setIndex, reps);
    notifyListeners();
  }

  // ── Saving / deleting a day ──────────────────────────────────────────────

  /// Saves [draft] — creating it under the current plan if it's new,
  /// otherwise rewriting the existing day. Returns true on success.
  Future<bool> saveDraft(String clientId) async {
    final draft = _draft;
    final planId = currentPlan?.id;
    if (draft == null) return false;
    if (draft.name.trim().isEmpty) {
      _dayError = ConsoleError.workoutNameRequired;
      notifyListeners();
      return false;
    }

    final exercises = draft.toExerciseRequests();

    _dayError = null;
    return _write(
      clientId,
      busy: (busy) => _isSavingDay = busy,
      send: () => draft.isNew
          ? _repository.createClientWorkout(
              clientId,
              name: draft.name.trim(),
              description: _trimmedOrNull(draft.description),
              difficulty: draft.difficulty,
              estimatedDurationMinutes: draft.estimatedDurationMinutes,
              planId: planId,
              exercises: exercises,
            )
          : _repository.updateClientWorkout(
              clientId,
              draft.workoutId!,
              name: draft.name.trim(),
              description: _trimmedOrNull(draft.description),
              difficulty: draft.difficulty,
              estimatedDurationMinutes: draft.estimatedDurationMinutes,
              exercises: exercises,
            ),
      applied: (saved) {
        _allWorkouts = [
          for (final w in _allWorkouts)
            if (w.id != saved.id) w,
          saved,
        ];
        // The trainer may have left this draft while it was being sent —
        // discarded it, or opened another day. The save still happened, so
        // the day is in the list; but the editor is theirs, and is not moved
        // back onto a draft they walked away from.
        if (!identical(_draft, draft)) return true;
        _selectedWorkoutId = saved.id;
        _draft = WorkoutDraft.fromExisting(saved);
        _savedSnapshot = WorkoutDraft.fromExisting(saved);
        return true;
      },
      failed: (error) {
        _dayError = error is WorkoutSaveException
            ? switch (error.failure) {
                WorkoutSaveFailure.hasLoggedHistory =>
                  ConsoleError.workoutHasHistory,
                WorkoutSaveFailure.unknownExercise =>
                  ConsoleError.unknownExercise,
                WorkoutSaveFailure.other => ConsoleError.saveWorkout,
              }
            : ConsoleError.saveWorkout;
        return false;
      },
      dropped: false,
    );
  }

  Future<bool> deleteCurrentDay(String clientId) async {
    final workoutId = _selectedWorkoutId;
    if (workoutId == null) return false;

    _dayError = null;
    return _write(
      clientId,
      busy: (busy) => _isDeletingDay = busy,
      send: () => _repository.deleteClientWorkout(clientId, workoutId),
      applied: (_) {
        _allWorkouts = [
          for (final w in _allWorkouts)
            if (w.id != workoutId) w,
        ];
        closeDayEditor();
        return true;
      },
      failed: (error) {
        _dayError = error is WorkoutSaveException &&
                error.failure == WorkoutSaveFailure.hasLoggedHistory
            ? ConsoleError.workoutHasHistory
            : ConsoleError.deleteWorkout;
        return false;
      },
      dropped: false,
    );
  }

  // ── Creating a new exercise for the trainer's own library ───────────────

  bool _isCreatingExercise = false;
  bool get isCreatingExercise => _isCreatingExercise;

  Future<ClientExerciseOption?> createExercise(
    String clientId, {
    required String name,
    String? description,
  }) async {
    if (name.trim().isEmpty) {
      _dayError = ConsoleError.exerciseNameRequired;
      notifyListeners();
      return null;
    }

    _dayError = null;
    return _write<ClientExerciseOption, ClientExerciseOption?>(
      clientId,
      busy: (busy) => _isCreatingExercise = busy,
      send: () => _repository.createTrainerExercise(
        clientId,
        name: name.trim(),
        description: _trimmedOrNull(description),
      ),
      applied: (created) {
        _exerciseLibrary = [created, ..._exerciseLibrary];
        return created;
      },
      failed: (_) {
        _dayError = ConsoleError.createExercise;
        return null;
      },
      dropped: null,
    );
  }

  // ── Plan create/assign flow (unchanged) ──────────────────────────────────

  void startNewPlan() {
    if (_isNew) return;
    _isNew = true;
    notifyListeners();
  }

  void cancelNewPlan() {
    // Nothing to go back to if they have no plan at all.
    if (!_isNew || _plans.isEmpty) return;
    _isNew = false;
    notifyListeners();
  }

  /// Creates and assigns a plan. Returns true on success so the screen can
  /// confirm; the error is exposed via [error] on failure.
  Future<bool> createPlan({
    required String clientId,
    required String name,
    String? description,
    PlanSchedule? schedule,
  }) async {
    if (name.trim().isEmpty) {
      _error = ConsoleError.planNameRequired;
      notifyListeners();
      return false;
    }

    _error = null;
    final created = await _write(
      clientId,
      busy: (busy) => _isSaving = busy,
      send: () => _repository.createClientWorkoutPlan(
        clientId: clientId,
        name: name.trim(),
        description: description?.trim(),
        schedule: schedule ?? PlanSchedule.freeChoice(DateTime.now()),
      ),
      applied: (plan) {
        // Mirrors the server: a new plan is active by default, and the
        // server clears every other plan of the client's in the same save.
        _plans = [
          plan,
          for (final p in _plans) p.copyWith(isActive: false),
        ];
        _selectedPlanId = plan.id;
        _isNew = false;
        // A clean draft belonged to whatever plan was open before — it isn't
        // this one's day, so it's closed and `loadDays` below lands on the
        // new plan's first day (there is none yet, but the empty state is
        // correct either way). A dirty draft is the trainer's unsaved edit
        // and is left exactly as it is.
        if (!isDraftDirty) {
          _selectedWorkoutId = null;
          _draft = null;
          _savedSnapshot = null;
        }
        return true;
      },
      failed: (_) {
        _error = ConsoleError.createPlan;
        return false;
      },
      dropped: false,
    );
    // After the write has settled, not inside it: a refresh it owes runs as
    // it settles, and the days read, started after, is the one that wins.
    if (created) unawaited(loadDays(clientId));
    return created;
  }

  /// The trainer's programmes: they are only a starting point for a new plan,
  /// and a library that failed to load must not take the whole builder down
  /// with it.
  /// Null when they can't be read, which is not the same as none.
  Future<List<ProgrammeSummary>?> _ownProgrammes() async {
    try {
      return await _repository.getProgrammes();
    } catch (_) {
      return null;
    }
  }

  /// One of the trainer's programmes with its days, for the schedule step of
  /// starting a plan from it. Null when it can't be read.
  Future<Programme?> readProgramme(String programmeId) async {
    try {
      return await _repository.getProgramme(programmeId);
    } catch (_) {
      return null;
    }
  }

  /// A failed read keeps the list that was there and says it failed.
  void _takeProgrammes(List<ProgrammeSummary>? read) {
    _programmesFailed = read == null;
    if (read != null) _programmes = read;
  }

  /// Reads the programmes again, for the create flow's retry and for when the
  /// builder is shown again after the trainer was in the Programmes section.
  Future<void> reloadProgrammes() async {
    if (!_isNew && !_programmesFailed) return;
    _takeProgrammes(await _ownProgrammes());
    notifyListeners();
  }

  /// Takes up a plan that was just made for [clientId] elsewhere — a programme
  /// assigned from the library — as the open plan, where [createPlan] would have
  /// left a new one: the plan is the current one (the assign made it so), and
  /// its days are read.
  ///
  /// Only while [clientId] is still the client shown. The plan exists either
  /// way, and is listed when the trainer next opens that client.
  Future<void> takeAssignedPlan(String clientId, WorkoutPlanSummary plan) async {
    if (_loadedClientId != clientId) return;
    // The plan is the client's active one when the assign made it so; the server
    // cleared the others in the same save.
    _plans = [
      plan,
      for (final p in _plans)
        if (p.id != plan.id) plan.isActive ? p.copyWith(isActive: false) : p,
    ];
    _selectedPlanId = plan.id;
    _isNew = false;
    // A clean draft belonged to whatever plan was open before; a dirty one is
    // the trainer's unsaved edit and is left exactly as it is (see createPlan).
    if (!isDraftDirty) {
      _selectedWorkoutId = null;
      _draft = null;
      _savedSnapshot = null;
    }
    notifyListeners();
    await loadDays(clientId);
  }

  /// Gives the open plan [schedule] (its slots the plan's workout ids). The
  /// answer replaces the plan; the sessions it laid or removed are the
  /// client's calendar, which the builder doesn't show.
  Future<bool> setPlanSchedule(String clientId, PlanSchedule schedule) async {
    final plan = currentPlan;
    if (plan == null) return false;

    _planError = null;
    return _write(
      clientId,
      busy: (busy) => _isSchedulingPlan = busy,
      send: () => _repository.setClientPlanSchedule(clientId, plan.id, schedule),
      applied: (updated) {
        _plans = [for (final p in _plans) p.id == updated.id ? updated : p];
        return true;
      },
      failed: (_) {
        _planError = ConsoleError.scheduleWorkoutPlan;
        return false;
      },
      dropped: false,
    );
  }

  /// Lengthens the open plan's Cycle by [weeks]. The target is counted from the
  /// plan's start and is never earlier than today, so a plan that ran out some
  /// time ago is extended from now — the server lays nothing in the past
  /// either. The days read again afterwards: the plan's end has moved.
  Future<bool> extendPlan(String clientId, int weeks) async {
    final plan = currentPlan;
    if (plan == null) return false;
    final today = DateTime.now();
    final sinceStart = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(plan.startDate.year, plan.startDate.month, plan.startDate.day))
        .inDays;
    final current = plan.durationDays ?? 0;
    final target = (current > sinceStart ? current : sinceStart) + weeks * 7;

    _planError = null;
    final extended = await _write(
      clientId,
      busy: (busy) => _isExtendingPlan = busy,
      send: () => _repository.extendClientPlanSchedule(clientId, plan.id, target),
      applied: (updated) {
        _plans = [for (final p in _plans) p.id == updated.id ? updated : p];
        return true;
      },
      failed: (_) {
        _planError = ConsoleError.scheduleWorkoutPlan;
        return false;
      },
      dropped: false,
    );
    // After the write settles, as createPlan does: the end the banner shows is the
    // summary's, and it has just moved.
    if (extended) unawaited(refresh(clientId));
    return extended;
  }

  /// Makes the builder's currently open plan the client's active one,
  /// clearing every other plan of theirs — the server enforces at most one
  /// active plan per client.
  Future<bool> activatePlan(String clientId) async {
    final plan = currentPlan;
    if (plan == null) return false;

    _planError = null;
    return _write(
      clientId,
      busy: (busy) => _isActivatingPlan = busy,
      send: () => _repository.activateClientWorkoutPlan(clientId, plan.id),
      applied: (_) {
        _plans = [
          for (final p in _plans) p.copyWith(isActive: p.id == plan.id),
        ];
        return true;
      },
      failed: (_) {
        _planError = ConsoleError.activatePlan;
        return false;
      },
      dropped: false,
    );
  }

  /// Deletes the open plan. The plan's days stay with the client — only the
  /// grouping goes away. Lands on another of the client's plans if one
  /// remains, or the create flow if that was their last.
  Future<bool> deletePlan(String clientId) async {
    final plan = currentPlan;
    if (plan == null) return false;

    _planError = null;
    return _write(
      clientId,
      busy: (busy) => _isDeletingPlan = busy,
      send: () => _repository.deleteClientWorkoutPlan(clientId, plan.id),
      applied: (_) {
        _plans = [for (final p in _plans) if (p.id != plan.id) p];
        if (_plans.isEmpty) {
          _selectedPlanId = null;
          _isNew = true;
          _resetDayState();
          return true;
        }
        final stillActive = _plans.where((p) => p.isActive);
        _selectedPlanId =
            (stillActive.isEmpty ? _plans.first : stillActive.first).id;
        // Only the day-editor selection resets — `_allWorkouts` and the
        // exercise library still hold everything, including the other
        // plan's days, so there's no need to refetch either.
        _selectedWorkoutId = null;
        _draft = null;
        _savedSnapshot = null;
        _dayError = null;
        if (planWorkouts.isNotEmpty) _open(planWorkouts.first);
        return true;
      },
      failed: (_) {
        _planError = ConsoleError.deletePlan;
        return false;
      },
      dropped: false,
    );
  }

  /// Runs one of the trainer's writes to [clientId]'s plan, days or library,
  /// and puts its outcome on screen only if the builder is still in the
  /// generation it began in ([_clientGeneration]) when the answer arrives.
  ///
  /// [send] makes the request. [applied] takes its answer and [failed] its
  /// error, and each is called only if the trainer hasn't switched client, or
  /// selected this one again, since the write began; otherwise the write
  /// returns [dropped] and changes nothing. [busy] marks it in flight, and is
  /// cleared when it settles — by the write itself if the builder is still
  /// in its generation, and otherwise by the [load] that moved it on.
  ///
  /// Every write went through [PaneReads.write] already, so a refresh it
  /// overlapped is read again once it settles. What none of them checked at
  /// first was *whose* builder they were writing into. A delete of client A's
  /// plan that answered after the trainer had switched to client B cleared
  /// B's plan and opened the create flow over it, and a plan created there
  /// was B's second; A's saved day landed in B's list and opened in B's
  /// editor; A's new exercise joined B's library; A's new plan read A's days
  /// as a load over B. A failure was no better: an error about A shown on B.
  /// And a write's `finally` cleared its busy flag on whichever client was
  /// shown by then, which could be one with a write of its own in flight.
  /// The check lives here so a write added later can't forget it.
  Future<T> _write<R, T>(
    String clientId, {
    required void Function(bool busy) busy,
    required Future<R> Function() send,
    required T Function(R answer) applied,
    required T Function(Object error) failed,
    required T dropped,
  }) {
    final generation = _clientGeneration;
    bool stillShown() => generation == _clientGeneration;
    return _reads.write(() async {
      busy(true);
      notifyListeners();
      try {
        final R answer;
        try {
          answer = await send();
        } catch (error) {
          return stillShown() ? failed(error) : dropped;
        }
        return stillShown() ? applied(answer) : dropped;
      } finally {
        if (stillShown()) busy(false);
        notifyListeners();
      }
    });
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
