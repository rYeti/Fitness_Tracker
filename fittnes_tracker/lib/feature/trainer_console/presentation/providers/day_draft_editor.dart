import 'package:flutter/foundation.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_draft.dart';

/// What the day editor (`widgets/day_editor.dart`) needs of whoever holds the
/// day being edited: the draft, and the edits to it.
///
/// Two providers hold one — the Workout Builder's, for a day of a client's
/// plan, and the programme library's, for a day of a programme — and the
/// editor is the same widgets for both. Saving, deleting and creating an
/// exercise are not here: they need a client, or a programme, and so reach the
/// editor as callbacks from the screen that knows which it is.
abstract interface class DayDraftEditor implements Listenable {
  /// The open day, or null when none is.
  WorkoutDraft? get draft;

  /// Bumped when a refresh replaces the open day with the server's copy, so
  /// an editor built from the old one is built again.
  int get draftRevision;

  bool get isDraftDirty;
  bool get isSavingDay;
  bool get isDeletingDay;
  ConsoleError? get dayError;

  /// Every exercise the day may name.
  List<ClientExerciseOption> get exerciseLibrary;

  /// The id a demo video for [exerciseId] is filed under, or null where none can
  /// be: the exercise is the client's own, or demos are off. A programme has no
  /// client, so its editor never has one.
  String? mediaExerciseIdFor(String exerciseId);

  void updateDayName(String name);
  void updateDayDescription(String? description);
  void updateDayDifficulty(int difficulty);
  void updateDayDuration(int minutes);
  void addExercise(ClientExerciseOption option);
  void removeExercise(int index);
  void moveExercise(int oldIndex, int newIndex);
  void updateExerciseNote(int index, String? note);
  void addSet(int exerciseIndex);
  void removeSet(int exerciseIndex, int setIndex);
  void updateSetReps(int exerciseIndex, int setIndex, String reps);
}
