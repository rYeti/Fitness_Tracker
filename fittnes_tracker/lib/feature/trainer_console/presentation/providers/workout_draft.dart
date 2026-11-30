import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';

/// One prescribed set as the editor holds it — just enough to render a row
/// and re-serialize it. Reps are edited free-text ("8-12", "10", …).
class ExerciseSetDraft {
  String targetReps;
  ExerciseSetDraft(this.targetReps);
}

/// One exercise entry as the editor holds it.
class WorkoutExerciseDraft {
  /// The existing `WorkoutExercise` id, or null for one just added in this
  /// session. Carried through untouched on save so the server can tell a
  /// kept entry from a new or swapped one — see
  /// `docs/trainer-workout-builder.md`.
  final String? id;
  final String exerciseId;
  final String exerciseName;
  final String? exerciseNameDe;
  String? notes;

  /// The superset this entry belongs to, if any. Nothing in the editor sets it,
  /// but it is carried through every save: the day is sent whole, and an entry
  /// sent without its group is an entry taken out of it (the server treats the
  /// request as the document). It used to be dropped here, so a builder save
  /// cleared every superset a client had.
  final int? supersetGroupId;

  /// The exercise this entry names no longer exists — only ever true for a day
  /// in the trainer's programme library, where the trainer can delete their own
  /// exercise after prescribing it.
  final bool isMissing;
  final List<ExerciseSetDraft> sets;

  WorkoutExerciseDraft({
    this.id,
    required this.exerciseId,
    required this.exerciseName,
    this.exerciseNameDe,
    this.notes,
    this.supersetGroupId,
    this.isMissing = false,
    required this.sets,
  });

  factory WorkoutExerciseDraft.fromExisting(ClientWorkoutExercise e) {
    return WorkoutExerciseDraft(
      id: e.id,
      exerciseId: e.exerciseId,
      exerciseName: e.exerciseName,
      exerciseNameDe: e.exerciseNameDe,
      notes: e.notes,
      supersetGroupId: e.supersetGroupId,
      isMissing: e.exerciseMissing,
      sets: e.sets.map((s) => ExerciseSetDraft(s.targetReps)).toList(),
    );
  }

  factory WorkoutExerciseDraft.fromOption(ClientExerciseOption option) {
    return WorkoutExerciseDraft(
      exerciseId: option.id,
      exerciseName: option.name,
      exerciseNameDe: option.nameDe,
      sets: [ExerciseSetDraft('10')],
    );
  }
}

/// The editable form of one day of a plan or programme — a "day" in the
/// Workout Builder. `workoutId == null` means this is a day being created;
/// otherwise it's the id of the day being edited.
///
/// The edit operations live here, on the data, so that the Workout Builder's
/// provider and the programme library's apply them the same way; each provider
/// only adds the `notifyListeners` that tells the screen.
class WorkoutDraft {
  final String? workoutId;
  String name;
  String? description;
  int difficulty;
  int estimatedDurationMinutes;
  final List<WorkoutExerciseDraft> exercises;

  WorkoutDraft({
    this.workoutId,
    required this.name,
    this.description,
    required this.difficulty,
    required this.estimatedDurationMinutes,
    required this.exercises,
  });

  factory WorkoutDraft.blank() => WorkoutDraft(
    name: '',
    difficulty: 1,
    estimatedDurationMinutes: 60,
    exercises: [],
  );

  factory WorkoutDraft.fromExisting(ClientWorkout w) => WorkoutDraft(
    workoutId: w.id,
    name: w.name,
    description: w.description,
    difficulty: w.difficulty,
    estimatedDurationMinutes: w.estimatedDurationMinutes,
    exercises: w.exercises.map(WorkoutExerciseDraft.fromExisting).toList(),
  );

  bool get isNew => workoutId == null;

  // ── Editing ──────────────────────────────────────────────────────────────

  void addExercise(ClientExerciseOption option) {
    exercises.add(WorkoutExerciseDraft.fromOption(option));
  }

  void removeExercise(int index) {
    if (index < 0 || index >= exercises.length) return;
    exercises.removeAt(index);
  }

  void moveExercise(int oldIndex, int newIndex) {
    if (newIndex < 0 || newIndex >= exercises.length) return;
    final item = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, item);
  }

  void updateExerciseNote(int index, String? note) {
    if (index < 0 || index >= exercises.length) return;
    exercises[index].notes = note;
  }

  void addSet(int exerciseIndex) {
    if (exerciseIndex < 0 || exerciseIndex >= exercises.length) return;
    exercises[exerciseIndex].sets.add(ExerciseSetDraft('10'));
  }

  void removeSet(int exerciseIndex, int setIndex) {
    final sets = _setsOf(exerciseIndex);
    if (sets == null || setIndex < 0 || setIndex >= sets.length) return;
    sets.removeAt(setIndex);
  }

  void updateSetReps(int exerciseIndex, int setIndex, String reps) {
    final sets = _setsOf(exerciseIndex);
    if (sets == null || setIndex < 0 || setIndex >= sets.length) return;
    sets[setIndex].targetReps = reps;
  }

  List<ExerciseSetDraft>? _setsOf(int exerciseIndex) =>
      exerciseIndex < 0 || exerciseIndex >= exercises.length
      ? null
      : exercises[exerciseIndex].sets;

  // ── Comparing and sending ────────────────────────────────────────────────

  /// Whether the two hold the same content — what "unsaved changes" means.
  /// Ids and exercise names are not content: a day saved and read back has
  /// the same content under ids it didn't have before.
  bool sameContentAs(WorkoutDraft other) {
    if (name != other.name) return false;
    if ((description ?? '') != (other.description ?? '')) return false;
    if (difficulty != other.difficulty) return false;
    if (estimatedDurationMinutes != other.estimatedDurationMinutes) {
      return false;
    }
    if (exercises.length != other.exercises.length) return false;
    for (var i = 0; i < exercises.length; i++) {
      final a = exercises[i];
      final b = other.exercises[i];
      if (a.exerciseId != b.exerciseId) return false;
      if ((a.notes ?? '') != (b.notes ?? '')) return false;
      if (a.sets.length != b.sets.length) return false;
      for (var j = 0; j < a.sets.length; j++) {
        if (a.sets[j].targetReps != b.sets[j].targetReps) return false;
      }
    }
    return true;
  }

  /// The exercises as the API takes them: notes and reps trimmed, blank reps
  /// dropped, and every entry's id and superset group carried through.
  List<ClientWorkoutExerciseDraft> toExerciseRequests() => [
    for (final e in exercises)
      ClientWorkoutExerciseDraft(
        id: e.id,
        exerciseId: e.exerciseId,
        notes: e.notes?.trim().isEmpty == true ? null : e.notes?.trim(),
        supersetGroupId: e.supersetGroupId,
        targetReps: [
          for (final s in e.sets)
            if (s.targetReps.trim().isNotEmpty) s.targetReps.trim(),
        ],
      ),
  ];
}
