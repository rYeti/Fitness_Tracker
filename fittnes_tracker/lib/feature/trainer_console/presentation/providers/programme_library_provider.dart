import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/day_draft_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/pane_reads.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/request_failure.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_draft.dart';

/// The trainer's programme library: the programmes they have built, the one
/// open, and an editable draft of whichever of its days is open.
///
/// Like the Workout Builder's provider it holds a draft of one day that nothing
/// sends until [saveDraft], so switching away or discarding costs nothing, and
/// it implements [DayDraftEditor] so the same day editor edits it. Unlike it,
/// it is not about a client — the library is the trainer's own — so nothing
/// here is keyed by a client, and no live event refreshes it: nobody else
/// writes to a trainer's library, and a second console of the same trainer is
/// last write wins (`docs/trainer-programme-library.md`).
///
/// **The server stores a programme as one document, and a day is saved by
/// sending all of it.** That is what makes a write here carry the whole state,
/// and three rules follow from it, each from `docs/trainer-console-loading.md`
/// or the nutrient pins:
///
/// * the body is built *inside* the write, from the programme the server last
///   confirmed ([_programme]), never from what was on screen when the button
///   was pressed;
/// * writes go one at a time ([_writing]): a second save sent while the first
///   is in flight would be built from the same stale copy and take the first's
///   day back out;
/// * a failed write changes nothing on screen: the draft stays as the trainer
///   left it, and [_programme] is still what the server confirmed.
class ProgrammeLibraryProvider extends ChangeNotifier implements DayDraftEditor {
  final TrainerConsoleRepository _repository;

  ProgrammeLibraryProvider({TrainerConsoleRepository? repository})
    : _repository = repository ?? TrainerConsoleRepository();

  final PaneReads _reads = PaneReads();

  // ── The library ──────────────────────────────────────────────────────────

  List<ProgrammeSummary> _programmes = [];
  List<ClientExerciseOption> _exerciseLibrary = [];
  bool _isLoading = false;
  bool _loaded = false;
  ConsoleError? _error;

  List<ProgrammeSummary> get programmes => _programmes;
  bool get isLoading => _isLoading;

  /// Whether the library has come back at least once.
  bool get hasLoaded => _loaded;
  ConsoleError? get error => _error;

  @override
  List<ClientExerciseOption> get exerciseLibrary => _exerciseLibrary;

  @override
  String? mediaExerciseIdFor(String exerciseId) => null;

  /// Reads the programmes and the exercises they may use.
  Future<void> load() async {
    final read = _reads.start();
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait<Object>([
        _repository.getProgrammes(),
        _repository.getLibraryExercises(),
      ]);
      if (!read.settle()) return;
      _programmes = _byName(results[0] as List<ProgrammeSummary>);
      _exerciseLibrary = results[1] as List<ClientExerciseOption>;
      _loaded = true;
    } catch (_) {
      if (!read.settle(failed: true)) return;
      _error = ConsoleError.loadProgrammes;
    }
    _isLoading = false;
    notifyListeners();
  }

  // ── The open programme ───────────────────────────────────────────────────

  /// The open programme as the server last confirmed it. Every write is built
  /// from this, never from the screen.
  Programme? _programme;
  String? _selectedProgrammeId;
  bool _isLoadingProgramme = false;
  ConsoleError? _programmeError;

  /// Bumped whenever the open programme changes (another is opened, or it is
  /// closed). A write belongs to the one it began in, and its answer is applied
  /// only while it is still shown — the Workout Builder's client generation,
  /// for a library.
  int _generation = 0;

  String? get selectedProgrammeId => _selectedProgrammeId;
  Programme? get programme => _programme;
  bool get isLoadingProgramme => _isLoadingProgramme;
  ConsoleError? get programmeError => _programmeError;

  /// The open programme's days, in the programme's order.
  List<ClientWorkout> get days => _programme?.days ?? const [];

  /// Opens a programme and its first day. Callers must confirm with the
  /// trainer first when [isDraftDirty] is true — this discards the draft.
  Future<void> selectProgramme(String programmeId) async {
    final generation = ++_generation;
    _selectedProgrammeId = programmeId;
    _programme = null;
    _programmeError = null;
    _isLoadingProgramme = true;
    _resetDay();
    _writeError = null;
    notifyListeners();

    final read = _reads.start();
    try {
      final programme = await _repository.getProgramme(programmeId);
      if (!read.settle() || generation != _generation) return;
      _programme = programme;
      if (programme.days.isNotEmpty) _openDay(programme.days.first);
    } catch (_) {
      if (!read.settle(failed: true) || generation != _generation) return;
      _programmeError = ConsoleError.loadProgrammes;
    }
    _isLoadingProgramme = false;
    notifyListeners();
  }

  /// Opens the open programme again after it failed to load.
  Future<void> retryProgramme() {
    final id = _selectedProgrammeId;
    return id == null ? Future.value() : selectProgramme(id);
  }

  /// Closes the open programme: the phone's list is showing again.
  void closeProgramme() {
    _generation++;
    _selectedProgrammeId = null;
    _programme = null;
    _programmeError = null;
    _isLoadingProgramme = false;
    _resetDay();
    notifyListeners();
  }

  // ── Creating, renaming and deleting a programme ──────────────────────────

  bool _writing = false;
  bool _isSavingProgramme = false;
  bool _isDeletingProgramme = false;
  ConsoleError? _writeError;

  /// The id the programme being created is sent under, kept from a create
  /// that may have reached the server so its retry names the same programme.
  String? _createId;

  bool get isSavingProgramme => _isSavingProgramme;
  bool get isDeletingProgramme => _isDeletingProgramme;

  /// Why the last write to a programme, or its day, failed.
  ConsoleError? get writeError => _writeError;

  /// Creates a programme with no days and opens it. Returns whether it was
  /// created; the error is [writeError] when it was not.
  Future<bool> createProgramme({
    required String name,
    String? description,
  }) async {
    if (_writing) return false;
    if (name.trim().isEmpty) {
      _writeError = ConsoleError.programmeNameRequired;
      notifyListeners();
      return false;
    }

    _writing = true;
    _isSavingProgramme = true;
    _writeError = null;
    final id = _createId ??= const Uuid().v4();
    notifyListeners();

    Programme? created;
    try {
      created = await _repository.createProgramme(
        id: id,
        name: name.trim(),
        description: _trimmedOrNull(description),
        days: const [],
      );
      _createId = null;
    } catch (e) {
      // The id is kept only where the programme may exist, so the retry
      // resolves to it; after a refusal it would only be refused again.
      if (!mayHaveReachedServer(e)) _createId = null;
      _writeError = _writeErrorFor(e);
    }
    _writing = false;
    _isSavingProgramme = false;

    if (created == null) {
      notifyListeners();
      return false;
    }
    _programmes = _byName([
      for (final p in _programmes)
        if (p.id != created.id) p,
      created.summary,
    ]);
    notifyListeners();
    // Opened last: it is a navigation, and starts its own read.
    await selectProgramme(created.id);
    return true;
  }

  /// Renames the open programme, or changes its description. Every day goes
  /// with it, as the server last confirmed them.
  Future<bool> updateDetails({required String name, String? description}) async {
    if (name.trim().isEmpty) {
      _writeError = ConsoleError.programmeNameRequired;
      notifyListeners();
      return false;
    }
    final programmeId = _selectedProgrammeId;
    if (programmeId == null) return false;

    return _write(
      busy: (busy) => _isSavingProgramme = busy,
      send: (programme) => _repository.updateProgramme(
        programmeId,
        name: name.trim(),
        description: _trimmedOrNull(description),
        days: [for (final day in programme.days) _dayDraftOf(day)],
      ),
      applied: (saved) {
        _confirm(saved);
        return true;
      },
    );
  }

  /// Deletes the open programme. Plans already assigned from it are the
  /// clients' own and are not touched.
  Future<bool> deleteProgramme() async {
    final programmeId = _selectedProgrammeId;
    if (programmeId == null) return false;

    return _write(
      busy: (busy) => _isDeletingProgramme = busy,
      send: (_) async => _repository.deleteProgramme(programmeId),
      failure: ConsoleError.deleteProgramme,
      applied: (_) {
        _programmes = [
          for (final p in _programmes)
            if (p.id != programmeId) p,
        ];
        closeProgramme();
        return true;
      },
    );
  }

  // ── The open day ─────────────────────────────────────────────────────────

  String? _selectedDayId; // null while editing a brand-new day
  WorkoutDraft? _draft;
  WorkoutDraft? _savedSnapshot; // what `_draft` looked like after open/save
  int _draftRevision = 0;
  bool _isSavingDay = false;
  bool _isDeletingDay = false;
  bool _isCreatingExercise = false;
  ConsoleError? _dayError;

  String? get selectedDayId => _selectedDayId;

  @override
  WorkoutDraft? get draft => _draft;

  @override
  int get draftRevision => _draftRevision;

  @override
  bool get isSavingDay => _isSavingDay;

  @override
  bool get isDeletingDay => _isDeletingDay;

  bool get isCreatingExercise => _isCreatingExercise;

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

  /// Opens an existing day, or starts a new one when [day] is null. Callers
  /// must confirm with the trainer first when [isDraftDirty] is true.
  void selectDay(ClientWorkout? day) {
    _openDay(day);
    notifyListeners();
  }

  void _openDay(ClientWorkout? day) {
    _dayError = null;
    if (day == null) {
      _selectedDayId = null;
      _draft = WorkoutDraft.blank();
      _savedSnapshot = null;
    } else {
      _selectedDayId = day.id;
      _draft = WorkoutDraft.fromExisting(day);
      _savedSnapshot = WorkoutDraft.fromExisting(day);
    }
  }

  void _resetDay() {
    _selectedDayId = null;
    _draft = null;
    _savedSnapshot = null;
    _dayError = null;
  }

  /// Throws away the open day's unsaved edits: an existing day goes back to
  /// what was last saved, and a new one gives way to the first day, or none.
  void discardDraftEdits() {
    final selectedId = _selectedDayId;
    final saved = selectedId == null
        ? null
        : days.where((d) => d.id == selectedId).firstOrNull;
    final landing = saved ?? days.firstOrNull;
    if (landing != null) {
      _openDay(landing);
    } else {
      _resetDay();
    }
    _draftRevision++;
    notifyListeners();
  }

  void closeDayEditor() {
    _resetDay();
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

  // ── Saving and deleting a day ────────────────────────────────────────────

  /// Saves the open day into the programme — a new day is added after the
  /// others, an existing one rewritten — by sending the whole programme.
  /// Returns whether it was saved.
  Future<bool> saveDraft() async {
    final draft = _draft;
    final programmeId = _selectedProgrammeId;
    if (draft == null || programmeId == null) return false;
    if (draft.name.trim().isEmpty) {
      _dayError = ConsoleError.workoutNameRequired;
      notifyListeners();
      return false;
    }

    _dayError = null;
    return _write(
      busy: (busy) => _isSavingDay = busy,
      onDay: true,
      send: (programme) {
        final edited = ProgrammeDayDraft(
          id: draft.workoutId,
          name: draft.name.trim(),
          description: _trimmedOrNull(draft.description),
          difficulty: draft.difficulty,
          estimatedDurationMinutes: draft.estimatedDurationMinutes,
          exercises: draft.toExerciseRequests(),
        );
        final known = {for (final d in programme.days) d.id};
        return _repository.updateProgramme(
          programmeId,
          name: programme.name,
          description: _trimmedOrNull(programme.description),
          days: [
            for (final day in programme.days)
              if (day.id == draft.workoutId) edited else _dayDraftOf(day),
            // A day the programme doesn't hold yet goes last.
            if (draft.workoutId == null || !known.contains(draft.workoutId))
              ProgrammeDayDraft(
                name: edited.name,
                description: edited.description,
                difficulty: edited.difficulty,
                estimatedDurationMinutes: edited.estimatedDurationMinutes,
                exercises: edited.exercises,
              ),
          ],
        );
      },
      applied: (saved) {
        final before = {for (final d in days) d.id};
        _confirm(saved);
        // The trainer may have left this draft while it was being sent. The save
        // still happened, so the day is in the programme; but the editor is
        // theirs, and is not moved back onto a draft they walked away from.
        if (!identical(_draft, draft)) return true;
        final savedDay = draft.isNew
            ? saved.days.where((d) => !before.contains(d.id)).lastOrNull
            : saved.days.where((d) => d.id == draft.workoutId).firstOrNull;
        if (savedDay != null) {
          _selectedDayId = savedDay.id;
          _draft = WorkoutDraft.fromExisting(savedDay);
          _savedSnapshot = WorkoutDraft.fromExisting(savedDay);
        }
        return true;
      },
    );
  }

  /// Takes the open day out of the programme.
  Future<bool> deleteCurrentDay() async {
    final dayId = _selectedDayId;
    final programmeId = _selectedProgrammeId;
    if (dayId == null || programmeId == null) return false;

    _dayError = null;
    return _write(
      busy: (busy) => _isDeletingDay = busy,
      onDay: true,
      failure: ConsoleError.deleteWorkout,
      send: (programme) => _repository.updateProgramme(
        programmeId,
        name: programme.name,
        description: _trimmedOrNull(programme.description),
        days: [
          for (final day in programme.days)
            if (day.id != dayId) _dayDraftOf(day),
        ],
      ),
      applied: (saved) {
        _confirm(saved);
        closeDayEditor();
        return true;
      },
    );
  }

  /// Adds an exercise of the trainer's own to the library, for the picker.
  /// Null when it could not be.
  Future<ClientExerciseOption?> createExercise(String name) async {
    if (name.trim().isEmpty) {
      _dayError = ConsoleError.exerciseNameRequired;
      notifyListeners();
      return null;
    }

    _dayError = null;
    _isCreatingExercise = true;
    notifyListeners();
    ClientExerciseOption? created;
    try {
      created = await _repository.createLibraryExercise(name: name.trim());
      _exerciseLibrary = [created, ..._exerciseLibrary];
    } catch (_) {
      _dayError = ConsoleError.createExercise;
    }
    _isCreatingExercise = false;
    notifyListeners();
    return created;
  }

  // ── Writes ───────────────────────────────────────────────────────────────

  /// Runs one write to the open programme, and puts its outcome on screen only
  /// while that programme is still the one shown ([_generation]).
  ///
  /// [send] makes the request, from the programme the server last confirmed —
  /// read here, once the write is running, not when the button was pressed.
  /// Only one write runs at a time: another asked for meanwhile is refused (the
  /// buttons that start one are disabled while one is busy, so this is the
  /// double tap and the two-tab race, not a path of normal use).
  ///
  /// A failure leaves what is shown as it is and says why: [writeError] for a
  /// programme's own writes, [dayError] ([onDay]) for a day's, where the editor
  /// is showing it.
  Future<bool> _write({
    required void Function(bool busy) busy,
    required Future<Object?> Function(Programme programme) send,
    required bool Function(Programme saved) applied,
    ConsoleError failure = ConsoleError.saveProgramme,
    bool onDay = false,
  }) async {
    final programme = _programme;
    if (_writing || programme == null) return false;
    final generation = _generation;
    bool stillShown() => generation == _generation;

    _writing = true;
    busy(true);
    notifyListeners();
    try {
      final Object? answer;
      try {
        answer = await send(_programme ?? programme);
      } catch (e) {
        if (stillShown()) {
          final error = _writeErrorFor(e, otherwise: failure);
          if (onDay) {
            _dayError = _dayErrorFor(e, error);
          } else {
            _writeError = error;
          }
        }
        return false;
      }
      if (!stillShown()) return false;
      return applied(answer is Programme ? answer : _programme ?? programme);
    } finally {
      // Cleared whichever programme is shown by now: only one write runs at a
      // time, so the flag is this write's alone — and an applied delete has
      // already closed the programme it ran in.
      _writing = false;
      busy(false);
      notifyListeners();
    }
  }

  /// Takes the server's copy of the open programme as the one shown, and brings
  /// the list's row for it into step.
  void _confirm(Programme saved) {
    _programme = saved;
    _programmes = _byName([
      for (final p in _programmes)
        if (p.id != saved.id) p,
      saved.summary,
    ]);
  }

  ConsoleError _writeErrorFor(
    Object e, {
    ConsoleError otherwise = ConsoleError.saveProgramme,
  }) {
    if (isLicenceLapsed(e)) return ConsoleError.licenceLapsed;
    return otherwise;
  }

  ConsoleError _dayErrorFor(Object e, ConsoleError fallback) {
    if (e is WorkoutSaveException &&
        e.failure == WorkoutSaveFailure.unknownExercise) {
      return ConsoleError.unknownExercise;
    }
    return fallback == ConsoleError.saveProgramme
        ? ConsoleError.saveWorkout
        : fallback;
  }

  /// A day the server holds, as the programme's save sends it back: its own
  /// content untouched — not trimmed or tidied the way an edited draft is — so
  /// saving one day never alters another.
  static ProgrammeDayDraft _dayDraftOf(ClientWorkout day) => ProgrammeDayDraft(
    id: day.id,
    name: day.name,
    description: day.description,
    difficulty: day.difficulty,
    estimatedDurationMinutes: day.estimatedDurationMinutes,
    exercises: [
      for (final e in day.exercises)
        ClientWorkoutExerciseDraft(
          id: e.id,
          exerciseId: e.exerciseId,
          notes: e.notes,
          supersetGroupId: e.supersetGroupId,
          targetReps: [for (final s in e.sets) s.targetReps],
        ),
    ],
  );

  static String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static List<ProgrammeSummary> _byName(List<ProgrammeSummary> programmes) =>
      [...programmes]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
