import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:dio/dio.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_api.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';

class TrainerConsoleRepository {
  final TrainerConsoleApi _api;

  TrainerConsoleRepository({TrainerConsoleApi? api})
    : _api = api ?? TrainerConsoleApi();

  /// The trainer's active clients with their training stats. The single roster read for
  /// the whole console — the client switcher and the Dashboard both render from it.
  ///
  /// The server already filters to active relationships, so there's no status filter here.
  Future<List<TrainerRosterEntry>> getRosterWithStats() async {
    final raw = await _api.fetchRoster();
    return raw.map(TrainerRosterEntry.fromJson).toList();
  }

  Future<TrainerDashboardKpis> getDashboardKpis() async {
    return TrainerDashboardKpis.fromJson(await _api.fetchDashboardKpis());
  }

  Future<ClientWorkoutSummary> getClientWorkoutSummary(String clientId) async {
    return ClientWorkoutSummary.fromJson(
      await _api.fetchClientWorkoutSummary(clientId),
    );
  }

  Future<List<ClientWeightEntry>> getClientWeightHistory(String clientId) async {
    final raw = await _api.fetchClientWeightHistory(clientId);
    final entries = raw.map(ClientWeightEntry.fromJson).toList();
    // Oldest-first so the chart reads left-to-right; the endpoint doesn't
    // promise an order.
    entries.sort((a, b) => a.date.compareTo(b.date));
    return entries;
  }

  Future<ClientMeasurements> getClientMeasurements(String clientId) async {
    return ClientMeasurements.fromJson(
      await _api.fetchClientMeasurements(clientId),
    );
  }

  Future<ProgressPhotoList> getClientPhotos(String clientId) async {
    return ProgressPhotoList.fromJson(await _api.fetchClientPhotos(clientId));
  }

  Future<ClientNutritionSummary> getClientNutritionSummary(
    String clientId,
    DateTime date,
  ) async {
    return ClientNutritionSummary.fromJson(
      await _api.fetchClientNutritionSummary(clientId, date),
    );
  }

  Future<void> setClientNutrientPins(String clientId, List<String> nutrientKeys) =>
      _api.setClientNutrientPins(clientId, nutrientKeys);

  /// Sets [clientId]'s nutrition targets and returns them as the server
  /// stored them.
  Future<NutritionTargets> setClientNutritionTargets(
    String clientId,
    NutritionTargets targets,
  ) async {
    final stored = NutritionTargets.fromJson(
      await _api.setClientNutritionTargets(clientId, targets.toJson()),
    );
    // A 200 always carries the targets; an answer that doesn't parse is
    // reported as what it is rather than shown as "no targets".
    if (stored == null) throw const FormatException('nutrition targets');
    return stored;
  }

  Future<void> clearClientNutritionTargets(String clientId) =>
      _api.clearClientNutritionTargets(clientId);

  /// The check-in inbox, answers waiting for the trainer first and each group
  /// by name.
  Future<List<CheckInInboxRow>> getCheckInInbox() async {
    final raw = await _api.fetchCheckInInbox();
    return raw.map(CheckInInboxRow.fromJson).toList()..sort((a, b) {
      final byRank = a.sortRank.compareTo(b.sortRank);
      return byRank != 0
          ? byRank
          : a.clientName.toLowerCase().compareTo(b.clientName.toLowerCase());
    });
  }

  /// [clientId]'s check-in for the week ending on [weekEnding], or their
  /// current week when null.
  Future<TrainerCheckIn> getClientCheckIn(
    String clientId, {
    DateTime? weekEnding,
  }) async => TrainerCheckIn.fromJson(
    await _api.fetchClientCheckIn(
      clientId,
      weekEnding: weekEnding == null ? null : checkInDayParam(weekEnding),
    ),
  );

  Future<void> setClientCheckInSettings(
    String clientId, {
    required int? day,
    required CheckInMacro macro,
  }) => _api.setClientCheckInSettings(clientId, day: day, macro: macro.name);

  /// The trainer's standard check-in questions: what a client without their
  /// own set is asked.
  Future<List<CheckInQuestion>> getCheckInQuestions() async =>
      CheckInQuestion.listFromJson(await _api.fetchCheckInQuestions());

  Future<List<CheckInQuestion>> setCheckInQuestions(
    List<CheckInQuestion> questions,
  ) async => CheckInQuestion.listFromJson(
    await _api.setCheckInQuestions([for (final q in questions) q.toJson()]),
  );

  /// [questions] null puts the client back on the standard set.
  Future<void> setClientCheckInQuestions(
    String clientId,
    List<CheckInQuestion>? questions,
  ) => _api.setClientCheckInQuestions(
    clientId,
    questions == null ? null : [for (final q in questions) q.toJson()],
  );

  Future<TrainerCheckIn> markCheckInReviewed(
    String clientId,
    DateTime weekEnding,
  ) async => TrainerCheckIn.fromJson(
    await _api.markCheckInReviewed(clientId, checkInDayParam(weekEnding)),
  );

  /// The trainer's console meal library, by name.
  Future<List<TrainerMealTemplate>> getMealTemplates() async {
    final raw = await _api.fetchMealTemplates();
    return raw.map(TrainerMealTemplate.fromJson).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// [body] carries the id the console minted (`TrainerMealTemplate.requestBody`).
  Future<void> createMealTemplate(Map<String, dynamic> body) =>
      _api.createMealTemplate(body);

  Future<void> updateMealTemplate(String id, Map<String, dynamic> body) =>
      _api.updateMealTemplate(id, body);

  Future<void> deleteMealTemplate(String id) => _api.deleteMealTemplate(id);

  /// Sends [clientId] a copy of [templateId]. [copyId] is the id the copy is
  /// stored under: the same one for a retry of a send that failed, so a send
  /// whose answer was lost can't leave the client two copies.
  Future<void> sendMealTemplate(
    String clientId, {
    required String templateId,
    required String copyId,
  }) => _api.sendMealTemplate(clientId, templateId: templateId, copyId: copyId);

  /// Creates a plan for [clientId].
  ///
  /// Only plan-level metadata crosses the wire — `WorkoutPlanRequestDto` has no
  /// exercises/sets, and there's no trainer-scoped endpoint for a client's
  /// workouts, so the per-exercise editor in the design can't be saved yet.
  ///
  /// A Cycle is created with its length and start but no days: the plan has
  /// none yet. [setClientPlanSchedule] lays it out once it has.
  Future<WorkoutPlanSummary> createClientWorkoutPlan({
    required String clientId,
    required String name,
    String? description,
    required PlanSchedule schedule,
  }) async {
    final start = schedule.startDate;
    final response = await _api.createClientWorkoutPlan(clientId, {
      'name': name,
      'description': description,
      'startDate': DateTime.utc(start.year, start.month, start.day).toIso8601String(),
      'cyclePatternJson': schedule.isFreeChoice ? '' : '[]',
      'isFreeChoice': schedule.isFreeChoice,
      'durationDays': schedule.isFreeChoice ? null : schedule.weeks * 7,
    });
    return WorkoutPlanSummary.fromJson(response);
  }

  /// Gives one of [clientId]'s trainer plans [schedule], whose slots are the
  /// plan's workout ids. Sessions from its start that nobody trained are
  /// replaced to match; the answer is the plan as it now is.
  Future<WorkoutPlanSummary> setClientPlanSchedule(
    String clientId,
    String planId,
    PlanSchedule schedule,
  ) async => WorkoutPlanSummary.fromJson(
    await _api.setClientPlanSchedule(clientId, planId, schedule.toJson()),
  );

  /// Lengthens one of [clientId]'s trainer Cycles to [toDurationDays] in total,
  /// adding the sessions its days put on the new dates and removing none. A
  /// target, not an amount: a retry after a lost answer adds nothing.
  Future<WorkoutPlanSummary> extendClientPlanSchedule(
    String clientId,
    String planId,
    int toDurationDays,
  ) async => WorkoutPlanSummary.fromJson(
    await _api.extendClientPlanSchedule(clientId, planId, toDurationDays),
  );

  /// The client's recent sessions, newest first, each already carrying its
  /// full exercise/set detail — status/volume/avgRpe/PR are derived
  /// server-side (see trainer_console_models.dart), so this is a straight
  /// `ClientSessionSummary.fromJson` map with no computation.
  Future<List<ClientSessionSummary>> getClientSessionHistory(
    String clientId, {
    int count = 10,
  }) async {
    final raw = await _api.fetchClientSessionHistory(clientId, count: count);
    return raw.map(ClientSessionSummary.fromJson).toList();
  }

  // ── Workout Builder: create/edit a client's workouts ────────────────────

  Future<List<ClientWorkout>> getClientWorkouts(String clientId) async {
    final raw = await _api.fetchClientWorkouts(clientId);
    return raw.map(ClientWorkout.fromJson).toList();
  }

  /// System exercises, the client's own, and the trainer's own (the last
  /// flagged `isTrainerOwned` — see `ClientExerciseOption`).
  Future<List<ClientExerciseOption>> getClientExerciseLibrary(String clientId) async {
    final raw = await _api.fetchClientExerciseLibrary(clientId);
    return raw.map(ClientExerciseOption.fromJson).toList();
  }

  /// Adds an exercise to the trainer's own library, for use across their
  /// whole roster. Returns it as a [ClientExerciseOption] the picker can drop
  /// straight into its list — freshly created, so always trainer-owned.
  Future<ClientExerciseOption> createTrainerExercise(
    String clientId, {
    required String name,
    String? description,
  }) async {
    final response = await _api.createTrainerExercise(
      clientId,
      _newExerciseBody(name, description),
    );
    return _createdExerciseOption(response, name);
  }

  Map<String, dynamic> _newExerciseBody(String name, String? description) => {
    'name': name,
    'description': description ?? '',
    'type': 0,
    'targetMuscleGroups': '',
    'imageUrl': '',
    'isCustom': true,
    // No German name: null, which the API stores as "". (It sent "" while
    // the API refused a null.)
    'nameDe': null,
    'descriptionDe': null,
  };

  ClientExerciseOption _createdExerciseOption(
    Map<String, dynamic> response,
    String name,
  ) => ClientExerciseOption(
    id: response['id'] as String,
    name: response['name'] as String? ?? name,
    description: response['description'] as String?,
    isTrainerOwned: true,
    // Freshly made and the trainer's own, so a demo is filed under it.
    mediaExerciseId: response['id'] as String,
  );

  /// Throws a [WorkoutSaveException] when the server declines the write —
  /// the workout has logged history (409) or the prescription names an
  /// exercise the client still can't see (400, which per
  /// `docs/trainer-workout-builder.md` should only happen for a stale
  /// picker selection, since a valid pick is always resolvable).
  Future<ClientWorkout> createClientWorkout(
    String clientId, {
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    String? planId,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) async {
    try {
      final response = await _api.createClientWorkout(
        clientId,
        _workoutRequestBody(
          name: name,
          description: description,
          difficulty: difficulty,
          estimatedDurationMinutes: estimatedDurationMinutes,
          planId: planId,
          exercises: exercises,
        ),
      );
      return ClientWorkout.fromJson(response);
    } on DioException catch (e) {
      throw _asWorkoutSaveException(e);
    }
  }

  /// See [createClientWorkout] for the exceptions this can throw.
  Future<ClientWorkout> updateClientWorkout(
    String clientId,
    String workoutId, {
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) async {
    try {
      final response = await _api.updateClientWorkout(
        clientId,
        workoutId,
        _workoutRequestBody(
          name: name,
          description: description,
          difficulty: difficulty,
          estimatedDurationMinutes: estimatedDurationMinutes,
          planId: null,
          exercises: exercises,
        ),
      );
      return ClientWorkout.fromJson(response);
    } on DioException catch (e) {
      throw _asWorkoutSaveException(e);
    }
  }

  /// Throws [WorkoutSaveException] with [WorkoutSaveFailure.hasLoggedHistory]
  /// when the client has logged sets against this day (409) — it's kept
  /// server-side rather than deleted, per `WorkoutDeleteResult`.
  Future<void> deleteClientWorkout(String clientId, String workoutId) async {
    try {
      await _api.deleteClientWorkout(clientId, workoutId);
    } on DioException catch (e) {
      throw _asWorkoutSaveException(e);
    }
  }

  /// Deletes [planId] for [clientId]. The plan's days — and any logged history under
  /// them — stay with the client; only the plan grouping goes away.
  Future<void> deleteClientWorkoutPlan(String clientId, String planId) async {
    await _api.deleteClientWorkoutPlan(clientId, planId);
  }

  /// Makes [planId] [clientId]'s active plan, clearing every other one of
  /// theirs — the server enforces at most one active plan per client.
  Future<void> activateClientWorkoutPlan(String clientId, String planId) async {
    await _api.activateClientWorkoutPlan(clientId, planId);
  }

  WorkoutSaveException _asWorkoutSaveException(DioException e) {
    return switch (e.response?.statusCode) {
      409 => const WorkoutSaveException(WorkoutSaveFailure.hasLoggedHistory),
      400 => const WorkoutSaveException(WorkoutSaveFailure.unknownExercise),
      _ => const WorkoutSaveException(WorkoutSaveFailure.other),
    };
  }

  // ── Programme library ────────────────────────────────────────────────────

  /// The trainer's own programmes, by name.
  Future<List<ProgrammeSummary>> getProgrammes() async {
    final raw = await _api.fetchProgrammes();
    return raw.map(ProgrammeSummary.fromJson).toList();
  }

  Future<Programme> getProgramme(String programmeId) async =>
      Programme.fromJson(await _api.fetchProgramme(programmeId));

  /// Creates a programme under [id], the id the console minted for it. A retry
  /// of a create whose answer was lost names the same one and gets the
  /// programme that is already there.
  ///
  /// Throws a [WorkoutSaveException] ([WorkoutSaveFailure.unknownExercise]) when
  /// a day names an exercise the trainer can't use.
  Future<Programme> createProgramme({
    required String id,
    required String name,
    String? description,
    required List<ProgrammeDayDraft> days,
  }) async {
    try {
      return Programme.fromJson(
        await _api.createProgramme(
          _programmeBody(name: name, description: description, days: days)
            ..['id'] = id,
        ),
      );
    } on DioException catch (e) {
      throw _unknownExerciseOr(e);
    }
  }

  /// Replaces the whole programme with [days]. See [createProgramme] for the
  /// exception.
  Future<Programme> updateProgramme(
    String programmeId, {
    required String name,
    String? description,
    required List<ProgrammeDayDraft> days,
  }) async {
    try {
      return Programme.fromJson(
        await _api.updateProgramme(
          programmeId,
          _programmeBody(name: name, description: description, days: days),
        ),
      );
    } on DioException catch (e) {
      throw _unknownExerciseOr(e);
    }
  }

  Future<void> deleteProgramme(String programmeId) =>
      _api.deleteProgramme(programmeId);

  /// The system catalogue and the trainer's own exercises: what a programme's
  /// days may name.
  Future<List<ClientExerciseOption>> getLibraryExercises() async {
    final raw = await _api.fetchLibraryExercises();
    return raw.map(ClientExerciseOption.fromJson).toList();
  }

  Future<ClientExerciseOption> createLibraryExercise({
    required String name,
    String? description,
  }) async {
    final response = await _api.createLibraryExercise(
      _newExerciseBody(name, description),
    );
    return _createdExerciseOption(response, name);
  }

  /// Gives [clientId] their own copy of the programme as plan [planId], the id
  /// the console minted for it: the same one for a retry of an assign that may
  /// have reached the server, so a lost answer can't leave the client two
  /// plans. Answers the client's plan.
  ///
  /// Throws a [WorkoutSaveException] ([WorkoutSaveFailure.unknownExercise]) when
  /// a day names an exercise that no longer exists, in which case nothing was
  /// created.
  Future<WorkoutPlanSummary> assignProgramme(
    String programmeId, {
    required String clientId,
    required String planId,
    required bool makeActive,
    PlanSchedule? schedule,
  }) async {
    try {
      return WorkoutPlanSummary.fromJson(
        await _api.assignProgramme(
          programmeId,
          clientId: clientId,
          planId: planId,
          makeActive: makeActive,
          schedule: schedule?.toAssignJson(),
        ),
      );
    } on DioException catch (e) {
      throw _unknownExerciseOr(e);
    }
  }

  Map<String, dynamic> _programmeBody({
    required String name,
    String? description,
    required List<ProgrammeDayDraft> days,
  }) => {
    'name': name,
    'description': description,
    'days': days.map((d) => d.toJson()).toList(),
  };

  /// A 400 that names `unknownExerciseIds` is an exercise the trainer can't use.
  /// Any other failure, a model-validation 400 included, is thrown as it came,
  /// unconverted: whether the request may have reached the server (no answer, or
  /// a 5xx) decides whether a create or an assign is retried under the same id,
  /// and [WorkoutSaveFailure.other] would hide it.
  Object _unknownExerciseOr(DioException e) {
    final body = e.response?.data;
    return e.response?.statusCode == 400 &&
            body is Map &&
            body.containsKey('unknownExerciseIds')
        ? const WorkoutSaveException(WorkoutSaveFailure.unknownExercise)
        : e;
  }

  Map<String, dynamic> _workoutRequestBody({
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    String? planId,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) {
    return {
      'name': name,
      'description': description,
      'difficulty': difficulty,
      'estimatedDurationMinutes': estimatedDurationMinutes,
      'planId': planId,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }
}

/// One exercise's prescription as the builder is about to save it — the
/// request-side counterpart of [ClientWorkoutExercise]. A plain draft rather
/// than reusing the read model because [id] is optional here (null means
/// "new entry") and [targetReps] is edited as a list of strings, not
/// [ClientWorkoutSet] objects.
class ClientWorkoutExerciseDraft {
  final String? id;
  final String exerciseId;
  final String? notes;
  final int? supersetGroupId;
  final List<String> targetReps;

  const ClientWorkoutExerciseDraft({
    this.id,
    required this.exerciseId,
    this.notes,
    this.supersetGroupId,
    required this.targetReps,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'exerciseId': exerciseId,
    'notes': notes,
    'supersetGroupId': supersetGroupId,
    'targetReps': targetReps,
  };
}

/// One day of a programme as the library is about to save it. Unlike a client's
/// day, it is sent inside the whole programme, so it carries its own id (null
/// for a new one) to be kept rather than replaced.
class ProgrammeDayDraft {
  final String? id;
  final String name;
  final String? description;
  final int difficulty;
  final int estimatedDurationMinutes;
  final List<ClientWorkoutExerciseDraft> exercises;

  const ProgrammeDayDraft({
    this.id,
    required this.name,
    this.description,
    required this.difficulty,
    required this.estimatedDurationMinutes,
    required this.exercises,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'difficulty': difficulty,
    'estimatedDurationMinutes': estimatedDurationMinutes,
    'exercises': exercises.map((e) => e.toJson()).toList(),
  };
}

/// Why a write to a client's workout was declined by the server. See
/// [TrainerConsoleRepository.createClientWorkout].
enum WorkoutSaveFailure { hasLoggedHistory, unknownExercise, other }

class WorkoutSaveException implements Exception {
  final WorkoutSaveFailure failure;
  const WorkoutSaveException(this.failure);
}
