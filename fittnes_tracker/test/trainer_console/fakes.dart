import 'dart:async';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:provider/provider.dart';
import 'package:flutter/widgets.dart';

import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import '../check_in/fakes.dart' show builtInAnswers, builtInQuestions;

/// Stands in for the network layer so each screen's states can be driven
/// deterministically. Shared across the console's tests so a repository change
/// only has to be absorbed in one place.
class FakeTrainerConsoleRepository implements TrainerConsoleRepository {
  final List<TrainerRosterEntry> rosterWithStats;
  final List<ClientSessionSummary> sessions;
  final TrainerDashboardKpis? kpis;
  /// Not final, so a test can change what the server holds between two
  /// reads — a client logging a meal while the console is open, or being
  /// given a plan.
  ClientNutritionSummary? nutrition;
  ClientWorkoutSummary? workoutSummary;
  final List<ClientWeightEntry> weightHistory;

  /// Not final, so a test can change what the server holds between two reads.
  ClientMeasurements measurements;
  ProgressPhotoList photos = const ProgressPhotoList(
    enabled: true,
    maxImageBytes: 8 * 1024 * 1024,
    photos: [],
  );
  final List<Programme> programmes;
  final List<ClientWorkout> clientWorkouts;
  final List<ClientExerciseOption> exerciseLibrary;

  /// Set to make the matching call throw, for error-state tests. All but the
  /// exercise library's can be flipped after the first load, to fail a
  /// refresh of something already on screen — or to let one succeed after a
  /// load that failed.
  bool throwOnSessions;
  bool throwOnDashboard;
  bool throwOnNutrition;
  bool throwOnRoster;
  bool throwOnClientWorkouts;
  bool throwOnWorkoutSummary = false;
  bool throwOnMeasurements = false;
  bool throwOnPhotos = false;
  final bool throwOnExerciseLibrary;

  /// Set to make the next `createClientWorkout`/`updateClientWorkout` call
  /// throw this instead of succeeding, for the conflict/unknown-exercise
  /// error-state tests.
  final WorkoutSaveException? saveWorkoutFailure;

  /// Completers that hold a fetch open so a test can look at a loading state.
  ///
  /// One per concern, deliberately. [gate] holds a *screen's own* client-scoped data —
  /// sessions, nutrition, workout summary, templates. The roster and the KPIs have their
  /// own, because they are shell-level and load independently of any one screen.
  ///
  /// The roster in particular must not sit behind [gate]: every per-client screen's
  /// `_pump` **awaits** `ActiveClientProvider.loadClients()` before pumping the widget,
  /// since there is nothing to render until an active client exists. A gate covering both
  /// deadlocks those tests — the completer is only completed after `_pump` returns.
  ///
  /// [gate] can be set after the first load, to hold a refresh open.
  Completer<void>? gate;
  final Completer<void>? rosterGate;
  final Completer<void>? kpiGate;

  /// How many times each fetch was made, so a test can assert that a section nobody has
  /// opened never fetched, and that revisiting one doesn't re-fetch.
  final Map<String, int> calls = {};

  /// Records what createClientWorkoutPlan was called with.
  final List<({String clientId, String name, PlanSchedule schedule})> createdPlans = [];

  /// Records every setClientPlanSchedule call, newest last.
  final List<({String planId, PlanSchedule schedule})> schedules = [];

  /// Thrown, once, by the next setClientPlanSchedule.
  Object? scheduleFailure;

  /// Records every createClientWorkout/updateClientWorkout call, newest last.
  final List<({String clientId, String? workoutId, String name, List<ClientWorkoutExerciseDraft> exercises})>
  savedWorkouts = [];

  final List<String> deletedWorkoutIds = [];

  /// Records every deleteClientWorkoutPlan call's plan id.
  final List<String> deletedPlanIds = [];

  /// Records every activateClientWorkoutPlan call's plan id.
  final List<String> activatedPlanIds = [];

  /// Holds every Workout Builder write — a plan or day created, saved or
  /// deleted, an exercise created — until it completes. Completing it with an
  /// error fails the writes it held.
  Completer<void>? writeGate;

  /// Records what createTrainerExercise was called with.
  final List<({String clientId, String name})> createdExercises = [];

  FakeTrainerConsoleRepository({
    this.rosterWithStats = const [],
    this.sessions = const [],
    this.kpis,
    this.nutrition,
    this.workoutSummary,
    this.weightHistory = const [],
    this.measurements = const ClientMeasurements(),
    List<Programme> programmes = const [],
    List<ClientWorkout> clientWorkouts = const [],
    this.exerciseLibrary = const [],
    this.throwOnSessions = false,
    this.throwOnDashboard = false,
    this.throwOnNutrition = false,
    this.throwOnRoster = false,
    this.throwOnClientWorkouts = false,
    this.throwOnExerciseLibrary = false,
    this.saveWorkoutFailure,
    this.gate,
    this.rosterGate,
    this.kpiGate,
  }) : clientWorkouts = List.of(clientWorkouts),
       programmes = List.of(programmes);

  void _record(String name) => calls[name] = (calls[name] ?? 0) + 1;

  @override
  Future<List<TrainerRosterEntry>> getRosterWithStats() async {
    _record('roster');
    if (rosterGate != null) await rosterGate!.future;
    if (throwOnRoster) throw Exception('boom');
    return rosterWithStats;
  }

  @override
  Future<TrainerDashboardKpis> getDashboardKpis() async {
    _record('kpis');
    if (kpiGate != null) await kpiGate!.future;
    if (throwOnDashboard) throw Exception('boom');
    return kpis ??
        const TrainerDashboardKpis(
          activeClientCount: 0,
          avgAdherencePercent: 0,
          sessionsThisWeek: 0,
          alertCount: 0,
        );
  }

  @override
  Future<List<ClientSessionSummary>> getClientSessionHistory(
    String clientId, {
    int count = 10,
  }) async {
    _record('sessions');
    if (gate != null) await gate!.future;
    if (throwOnSessions) throw Exception('boom');
    return sessions;
  }

  @override
  Future<ClientNutritionSummary> getClientNutritionSummary(
    String clientId,
    DateTime date,
  ) async {
    _record('nutrition');
    if (gate != null) await gate!.future;
    if (throwOnNutrition) throw Exception('boom');
    if (nutrition == null) throw StateError('no nutrition fixture supplied');
    return nutrition!;
  }

  /// Records every pin-set write, newest last, so a test can assert what was
  /// sent without a real backend.
  final List<({String clientId, List<String> nutrientKeys})> savedNutrientPins = [];

  /// Set to make the next `setClientNutrientPins` call throw, for the
  /// pin-toggle-failure/revert test.
  bool throwOnSetNutrientPins = false;

  /// Holds a pin write open, so a test can read the summary while one is in
  /// flight.
  Completer<void>? pinGate;

  @override
  Future<void> setClientNutrientPins(String clientId, List<String> nutrientKeys) async {
    _record('setNutrientPins');
    if (pinGate != null) await pinGate!.future;
    if (throwOnSetNutrientPins) throw Exception('boom');
    savedNutrientPins.add((clientId: clientId, nutrientKeys: nutrientKeys));
  }

  /// Every targets write, newest last: the targets sent, or null for a clear.
  final List<({String clientId, NutritionTargets? targets})> savedTargets = [];

  /// Set to make the next targets write throw, for the failure tests.
  Object? targetsFailure;

  /// Holds a targets write open, so a test can look at it in flight.
  Completer<void>? targetsGate;

  @override
  Future<NutritionTargets> setClientNutritionTargets(
    String clientId,
    NutritionTargets targets,
  ) async {
    _record('setTargets');
    if (targetsGate != null) await targetsGate!.future;
    if (targetsFailure != null) throw targetsFailure!;
    savedTargets.add((clientId: clientId, targets: targets));
    return targets;
  }

  @override
  Future<void> clearClientNutritionTargets(String clientId) async {
    _record('clearTargets');
    if (targetsGate != null) await targetsGate!.future;
    if (targetsFailure != null) throw targetsFailure!;
    savedTargets.add((clientId: clientId, targets: null));
  }

  /// The trainer's console meal library, for the send sheet.
  List<TrainerMealTemplate> mealTemplates = const [];
  bool throwOnMealTemplates = false;

  /// Every library write, newest last: `create`, `update` or `delete`, with the
  /// id it named and the body it sent (null for a delete).
  final List<({String op, String id, Map<String, dynamic>? body})> templateWrites = [];

  /// Set to make the next library write throw.
  Object? templateWriteFailure;

  /// Every send, newest last.
  final List<({String clientId, String templateId, String copyId})> sentTemplates = [];

  /// Set to make the next send throw.
  Object? sendTemplateFailure;

  /// Holds a send open, so a test can tap again while it is in flight.
  Completer<void>? sendTemplateGate;

  @override
  Future<List<TrainerMealTemplate>> getMealTemplates() async {
    _record('mealTemplates');
    if (throwOnMealTemplates) throw Exception('boom');
    return mealTemplates;
  }

  void _templateWrite(String op, String id, Map<String, dynamic>? body) {
    _record('${op}MealTemplate');
    templateWrites.add((op: op, id: id, body: body));
    final failure = templateWriteFailure;
    templateWriteFailure = null;
    if (failure != null) throw failure;
  }

  @override
  Future<void> createMealTemplate(Map<String, dynamic> body) async =>
      _templateWrite('create', body['id'] as String, body);

  @override
  Future<void> updateMealTemplate(String id, Map<String, dynamic> body) async =>
      _templateWrite('update', id, body);

  @override
  Future<void> deleteMealTemplate(String id) async =>
      _templateWrite('delete', id, null);

  @override
  Future<void> sendMealTemplate(
    String clientId, {
    required String templateId,
    required String copyId,
  }) async {
    _record('sendMealTemplate');
    sentTemplates.add((clientId: clientId, templateId: templateId, copyId: copyId));
    if (sendTemplateGate != null) await sendTemplateGate!.future;
    final failure = sendTemplateFailure;
    sendTemplateFailure = null;
    if (failure != null) throw failure;
  }

  // ── Weekly check-ins ──────────────────────────────────────────────────────

  /// What the inbox answers; set to change what the server holds between reads.
  List<CheckInInboxRow> checkInInbox = const [];
  bool throwOnCheckInInbox = false;

  /// Each client's check-in, by client id, and by week for the stepper. A client
  /// with none gets "check-ins off".
  final Map<String, TrainerCheckIn> checkIns = {};
  final Map<(String, DateTime), TrainerCheckIn> checkInWeeks = {};
  bool throwOnCheckIn = false;

  /// Set to make the next check-in write throw this.
  Object? checkInWriteFailure;

  /// Holds a check-in write open until completed.
  Completer<void>? checkInWriteGate;

  /// Every client question save (null: back on the standard set), newest last.
  final List<({String clientId, List<CheckInQuestion>? questions})> savedClientQuestions = [];

  /// The trainer's standard questions, and every save of them.
  List<CheckInQuestion> standardQuestions = const [];
  final List<List<CheckInQuestion>> savedStandardQuestions = [];
  bool throwOnStandardQuestions = false;

  /// Every settings save and every review, newest last.
  final List<({String clientId, int? day, CheckInMacro macro})> savedCheckInSettings = [];
  final List<({String clientId, DateTime weekEnding})> reviewedCheckIns = [];

  /// The weeks asked for, so a test can see a refresh keep the week on screen.
  final List<({String clientId, DateTime? weekEnding})> checkInReads = [];

  @override
  Future<List<CheckInInboxRow>> getCheckInInbox() async {
    _record('checkInInbox');
    if (throwOnCheckInInbox) throw Exception('boom');
    return checkInInbox;
  }

  @override
  Future<TrainerCheckIn> getClientCheckIn(String clientId, {DateTime? weekEnding}) async {
    _record('checkIn');
    checkInReads.add((clientId: clientId, weekEnding: weekEnding));
    if (throwOnCheckIn) throw Exception('boom');
    if (weekEnding != null && checkInWeeks[(clientId, weekEnding)] != null) {
      return checkInWeeks[(clientId, weekEnding)]!;
    }
    return checkIns[clientId] ?? const TrainerCheckIn();
  }

  @override
  Future<void> setClientCheckInSettings(
    String clientId, {
    required int? day,
    required CheckInMacro macro,
  }) async {
    _record('setCheckInSettings');
    if (checkInWriteGate != null) await checkInWriteGate!.future;
    final failure = checkInWriteFailure;
    checkInWriteFailure = null;
    if (failure != null) throw failure;
    savedCheckInSettings.add((clientId: clientId, day: day, macro: macro));
    final current = checkIns[clientId] ?? const TrainerCheckIn();
    checkIns[clientId] = TrainerCheckIn(
      checkInDay: day,
      macro: macro,
      status: day == null ? CheckInStatus.notScheduled : CheckInStatus.due,
      weekEnding: day == null ? null : current.weekEnding ?? DateTime(2026, 8, 23),
      stats: day == null ? null : current.stats,
      questions: current.questions,
      hasCustomQuestions: current.hasCustomQuestions,
    );
  }

  @override
  Future<void> setClientCheckInQuestions(String clientId, List<CheckInQuestion>? questions) async {
    _record('setClientCheckInQuestions');
    if (checkInWriteGate != null) await checkInWriteGate!.future;
    final failure = checkInWriteFailure;
    checkInWriteFailure = null;
    if (failure != null) throw failure;
    savedClientQuestions.add((clientId: clientId, questions: questions));
    final current = checkIns[clientId] ?? const TrainerCheckIn();
    checkIns[clientId] = TrainerCheckIn(
      checkInDay: current.checkInDay,
      macro: current.macro,
      status: current.status,
      weekEnding: current.weekEnding,
      stats: current.stats,
      questions: questions ?? standardQuestions,
      hasCustomQuestions: questions != null,
      submission: current.submission,
    );
  }

  @override
  Future<List<CheckInQuestion>> getCheckInQuestions() async {
    _record('checkInQuestions');
    if (throwOnStandardQuestions) throw Exception('boom');
    return standardQuestions;
  }

  @override
  Future<List<CheckInQuestion>> setCheckInQuestions(List<CheckInQuestion> questions) async {
    _record('setCheckInQuestions');
    final failure = checkInWriteFailure;
    checkInWriteFailure = null;
    if (failure != null) throw failure;
    savedStandardQuestions.add(questions);
    return standardQuestions = questions;
  }

  @override
  Future<TrainerCheckIn> markCheckInReviewed(String clientId, DateTime weekEnding) async {
    _record('markCheckInReviewed');
    if (checkInWriteGate != null) await checkInWriteGate!.future;
    final failure = checkInWriteFailure;
    checkInWriteFailure = null;
    if (failure != null) throw failure;
    reviewedCheckIns.add((clientId: clientId, weekEnding: weekEnding));
    final current = checkIns[clientId]!;
    final submission = current.submission!;
    return checkIns[clientId] = TrainerCheckIn(
      checkInDay: current.checkInDay,
      macro: current.macro,
      status: CheckInStatus.reviewed,
      weekEnding: current.weekEnding,
      previousWeekEnding: current.previousWeekEnding,
      nextWeekEnding: current.nextWeekEnding,
      stats: current.stats,
      questions: current.questions,
      hasCustomQuestions: current.hasCustomQuestions,
      submission: CheckInSubmission(
        answers: submission.answers,
        submittedAt: submission.submittedAt,
        reviewedAt: DateTime(2026, 8, 24, 9),
      ),
    );
  }

  @override
  Future<ClientWorkoutSummary> getClientWorkoutSummary(String clientId) async {
    _record('workoutSummary');
    if (gate != null) await gate!.future;
    if (throwOnWorkoutSummary) throw Exception('boom');
    return workoutSummary ??
        const ClientWorkoutSummary(attendance: [], strengthProgression: []);
  }

  @override
  Future<List<ClientWeightEntry>> getClientWeightHistory(String clientId) async {
    _record('weightHistory');
    return weightHistory;
  }

  @override
  Future<ClientMeasurements> getClientMeasurements(String clientId) async {
    _record('measurements');
    if (throwOnMeasurements) throw Exception('boom');
    return measurements;
  }

  @override
  Future<ProgressPhotoList> getClientPhotos(String clientId) async {
    _record('photos');
    if (throwOnPhotos) throw Exception('boom');
    return photos;
  }

  // ── Programme library ────────────────────────────────────────────────────

  /// Makes the programme list's read throw, for the library's error state.
  bool throwOnProgrammes = false;

  /// Thrown by the next programme create, update or delete instead of
  /// succeeding, then forgotten — so a test can fail one write and let its retry
  /// through.
  Object? programmeWriteFailure;

  /// Thrown by the next assign, then forgotten.
  Object? assignFailure;

  /// Holds every assign until it completes, to look at a send in flight.
  Completer<void>? assignGate;

  /// Records every programme create or update, newest last.
  final List<({String programmeId, String name, List<ProgrammeDayDraft> days})>
  programmeSaves = [];

  final List<String> deletedProgrammeIds = [];

  /// Records every assign, newest last.
  final List<({String programmeId, String clientId, String planId, bool makeActive, PlanSchedule? schedule})>
  assigned = [];

  /// Records what createLibraryExercise was called with.
  final List<String> createdLibraryExercises = [];

  var _dayCounter = 0;

  @override
  Future<List<ProgrammeSummary>> getProgrammes() async {
    _record('programmes');
    if (gate != null) await gate!.future;
    if (throwOnProgrammes) throw Exception('boom');
    return [for (final p in programmes) p.summary];
  }

  @override
  Future<Programme> getProgramme(String programmeId) async {
    _record('programme');
    if (gate != null) await gate!.future;
    return programmes.firstWhere((p) => p.id == programmeId);
  }

  void _failWrite() {
    final failure = programmeWriteFailure;
    programmeWriteFailure = null;
    if (failure != null) throw failure;
  }

  @override
  Future<Programme> createProgramme({
    required String id,
    required String name,
    String? description,
    required List<ProgrammeDayDraft> days,
  }) async {
    if (writeGate != null) await writeGate!.future;
    // Recorded before it can fail: what the console sent, whether or not it took.
    programmeSaves.add((programmeId: id, name: name, days: days));
    _failWrite();
    // A retry of a create names the same id and lands on the programme made.
    final existing = programmes.where((p) => p.id == id).firstOrNull;
    if (existing != null) return existing;
    final created = Programme(
      id: id,
      name: name,
      description: description ?? '',
      days: _programmeDays(days),
    );
    programmes.add(created);
    return created;
  }

  @override
  Future<Programme> updateProgramme(
    String programmeId, {
    required String name,
    String? description,
    required List<ProgrammeDayDraft> days,
  }) async {
    if (writeGate != null) await writeGate!.future;
    programmeSaves.add((programmeId: programmeId, name: name, days: days));
    _failWrite();
    final updated = Programme(
      id: programmeId,
      name: name,
      description: description ?? '',
      days: _programmeDays(days),
    );
    programmes
      ..removeWhere((p) => p.id == programmeId)
      ..add(updated);
    return updated;
  }

  @override
  Future<void> deleteProgramme(String programmeId) async {
    if (writeGate != null) await writeGate!.future;
    _failWrite();
    deletedProgrammeIds.add(programmeId);
    programmes.removeWhere((p) => p.id == programmeId);
  }

  @override
  Future<List<ClientExerciseOption>> getLibraryExercises() async {
    _record('libraryExercises');
    if (gate != null) await gate!.future;
    return exerciseLibrary;
  }

  @override
  Future<ClientExerciseOption> createLibraryExercise({
    required String name,
    String? description,
  }) async {
    if (writeGate != null) await writeGate!.future;
    createdLibraryExercises.add(name);
    return ClientExerciseOption(
      id: 'library-exercise-${createdLibraryExercises.length}',
      name: name,
      description: description,
      isTrainerOwned: true,
    );
  }

  @override
  Future<WorkoutPlanSummary> assignProgramme(
    String programmeId, {
    required String clientId,
    required String planId,
    required bool makeActive,
    PlanSchedule? schedule,
  }) async {
    if (assignGate != null) await assignGate!.future;
    assigned.add((
      programmeId: programmeId,
      clientId: clientId,
      planId: planId,
      makeActive: makeActive,
      schedule: schedule,
    ));
    final failure = assignFailure;
    assignFailure = null;
    if (failure != null) throw failure;
    final programme = programmes.firstWhere((p) => p.id == programmeId);
    // The client's copy: their own days under the plan the console named.
    for (final day in programme.days) {
      clientWorkouts.add(
        ClientWorkout(
          id: '$planId-${day.id}',
          name: day.name,
          description: day.description,
          difficulty: day.difficulty,
          estimatedDurationMinutes: day.estimatedDurationMinutes,
          planIds: [planId],
          exercises: day.exercises,
        ),
      );
    }
    return WorkoutPlanSummary(
      id: planId,
      name: programme.name,
      description: programme.description,
      isActive: makeActive,
      startDate: DateTime(2026, 10, 7),
      isFreeChoice: schedule == null,
      assignedByTrainer: true,
    );
  }

  /// The days the server would hold for [days]: a day sent with an id keeps it,
  /// a new one is given one.
  List<ClientWorkout> _programmeDays(List<ProgrammeDayDraft> days) => [
    for (final d in days)
      ClientWorkout(
        id: d.id ?? 'programme-day-${++_dayCounter}',
        name: d.name,
        description: d.description,
        difficulty: d.difficulty,
        estimatedDurationMinutes: d.estimatedDurationMinutes,
        planIds: const [],
        exercises: _draftsToExercises(d.exercises),
      ),
  ];

  @override
  Future<WorkoutPlanSummary> createClientWorkoutPlan({
    required String clientId,
    required String name,
    String? description,
    required PlanSchedule schedule,
  }) async {
    if (writeGate != null) await writeGate!.future;
    createdPlans.add((clientId: clientId, name: name, schedule: schedule));
    return WorkoutPlanSummary(
      id: 'plan-new',
      name: name,
      description: description,
      isActive: true,
      startDate: schedule.startDate,
      isFreeChoice: schedule.isFreeChoice,
      durationDays: schedule.isFreeChoice ? null : schedule.weeks * 7,
      assignedByTrainer: true,
    );
  }

  /// Records every extendClientPlanSchedule call, newest last.
  final List<({String planId, int toDurationDays})> extensions = [];

  @override
  Future<WorkoutPlanSummary> extendClientPlanSchedule(
    String clientId,
    String planId,
    int toDurationDays,
  ) async {
    if (writeGate != null) await writeGate!.future;
    extensions.add((planId: planId, toDurationDays: toDurationDays));
    final failure = scheduleFailure;
    scheduleFailure = null;
    if (failure != null) throw failure;
    final plan = (workoutSummary?.effectivePlans ?? const <WorkoutPlanSummary>[])
        .firstWhere((p) => p.id == planId);
    return WorkoutPlanSummary(
      id: plan.id,
      name: plan.name,
      description: plan.description,
      isActive: plan.isActive,
      startDate: plan.startDate,
      isFreeChoice: false,
      durationDays: toDurationDays,
      assignedByTrainer: true,
      slots: plan.slots,
    );
  }

  @override
  Future<WorkoutPlanSummary> setClientPlanSchedule(
    String clientId,
    String planId,
    PlanSchedule schedule,
  ) async {
    if (writeGate != null) await writeGate!.future;
    schedules.add((planId: planId, schedule: schedule));
    final failure = scheduleFailure;
    scheduleFailure = null;
    if (failure != null) throw failure;
    final plan = (workoutSummary?.effectivePlans ?? const <WorkoutPlanSummary>[])
        .firstWhere((p) => p.id == planId);
    final start = schedule.startDate;
    return WorkoutPlanSummary(
      id: plan.id,
      name: plan.name,
      description: plan.description,
      isActive: plan.isActive,
      startDate: schedule.isFreeChoice ? plan.startDate : DateTime.utc(start.year, start.month, start.day),
      isFreeChoice: schedule.isFreeChoice,
      durationDays: schedule.isFreeChoice ? null : schedule.weeks * 7,
      assignedByTrainer: true,
      slots: schedule.isFreeChoice ? const [] : schedule.slots,
    );
  }

  @override
  Future<List<ClientWorkout>> getClientWorkouts(String clientId) async {
    _record('clientWorkouts');
    if (gate != null) await gate!.future;
    if (throwOnClientWorkouts) throw Exception('boom');
    return clientWorkouts;
  }

  @override
  Future<List<ClientExerciseOption>> getClientExerciseLibrary(String clientId) async {
    _record('exerciseLibrary');
    if (gate != null) await gate!.future;
    if (throwOnExerciseLibrary) throw Exception('boom');
    return exerciseLibrary;
  }

  @override
  Future<ClientExerciseOption> createTrainerExercise(
    String clientId, {
    required String name,
    String? description,
  }) async {
    if (writeGate != null) await writeGate!.future;
    createdExercises.add((clientId: clientId, name: name));
    return ClientExerciseOption(
      id: 'exercise-${createdExercises.length}',
      name: name,
      description: description,
      isTrainerOwned: true,
    );
  }

  @override
  Future<ClientWorkout> createClientWorkout(
    String clientId, {
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    String? planId,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) async {
    if (writeGate != null) await writeGate!.future;
    if (saveWorkoutFailure != null) throw saveWorkoutFailure!;
    savedWorkouts.add((
      clientId: clientId,
      workoutId: null,
      name: name,
      exercises: exercises,
    ));
    final workout = ClientWorkout(
      id: 'workout-${savedWorkouts.length}',
      name: name,
      description: description,
      difficulty: difficulty,
      estimatedDurationMinutes: estimatedDurationMinutes,
      planIds: [if (planId != null) planId],
      exercises: _draftsToExercises(exercises),
    );
    clientWorkouts.add(workout);
    return workout;
  }

  @override
  Future<ClientWorkout> updateClientWorkout(
    String clientId,
    String workoutId, {
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) async {
    if (writeGate != null) await writeGate!.future;
    if (saveWorkoutFailure != null) throw saveWorkoutFailure!;
    savedWorkouts.add((
      clientId: clientId,
      workoutId: workoutId,
      name: name,
      exercises: exercises,
    ));
    final existing = clientWorkouts.firstWhere((w) => w.id == workoutId);
    final updated = ClientWorkout(
      id: workoutId,
      name: name,
      description: description,
      difficulty: difficulty,
      estimatedDurationMinutes: estimatedDurationMinutes,
      planIds: existing.planIds,
      exercises: _draftsToExercises(exercises),
    );
    clientWorkouts
      ..removeWhere((w) => w.id == workoutId)
      ..add(updated);
    return updated;
  }

  @override
  Future<void> deleteClientWorkout(String clientId, String workoutId) async {
    if (writeGate != null) await writeGate!.future;
    if (saveWorkoutFailure != null) throw saveWorkoutFailure!;
    deletedWorkoutIds.add(workoutId);
    clientWorkouts.removeWhere((w) => w.id == workoutId);
  }

  @override
  Future<void> deleteClientWorkoutPlan(String clientId, String planId) async {
    if (writeGate != null) await writeGate!.future;
    deletedPlanIds.add(planId);
  }

  @override
  Future<void> activateClientWorkoutPlan(String clientId, String planId) async {
    if (writeGate != null) await writeGate!.future;
    activatedPlanIds.add(planId);
  }

  List<ClientWorkoutExercise> _draftsToExercises(
    List<ClientWorkoutExerciseDraft> drafts,
  ) {
    var i = 0;
    return drafts
        .map(
          (d) => ClientWorkoutExercise(
            id: d.id ?? 'we-${++i}',
            exerciseId: d.exerciseId,
            exerciseName: exerciseLibrary
                .where((e) => e.id == d.exerciseId)
                .map((e) => e.name)
                .firstOrNull ??
                d.exerciseId,
            notes: d.notes,
            sets: [
              for (var s = 0; s < d.targetReps.length; s++)
                ClientWorkoutSet(
                  id: 'set-$s',
                  setNumber: s + 1,
                  targetReps: d.targetReps[s],
                ),
            ],
          ),
        )
        .toList();
  }

  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

TrainerRosterEntry fakeRosterEntry({
  String id = 'client-1',
  String name = 'Robert Meyer',
  String? program = 'Push / Pull / Legs',
  double? adherence = 86,
  DateTime? lastSession,
  DateTime? planEndsOn,
}) => TrainerRosterEntry(
  clientId: id,
  clientName: name,
  programLabel: program,
  adherencePercent: adherence,
  lastSessionDate: lastSession ?? DateTime(2026, 8, 17),
  planEndsOn: planEndsOn,
);

ClientSessionSummary fakeSession({
  String id = 'sess-1',
  String name = 'Push Day A',
  SessionStatus status = SessionStatus.done,
  bool isPr = false,
  String? note,
  List<SessionExerciseLog> exercises = const [],
}) => ClientSessionSummary(
  scheduledWorkoutId: id,
  date: DateTime(2026, 8, 17),
  workoutName: name,
  status: status,
  isPr: isPr,
  totalVolume: 8420,
  avgRpe: 8.2,
  clientNote: note,
  exercises: exercises,
);

ClientNutritionSummary fakeNutrition({
  int totalCalories = 1850,
  int goal = 2200,
  List<LoggedMeal> meals = const [],
  List<DailyCalorieTotal>? trend,
  ExtendedNutrients? micronutrients,
  // Defaults locked: none of the existing screen tests are about
  // micronutrients, so they see the same upgrade-prompt card a Free-tier
  // trainer would. Tests of the tracked-nutrients card itself pass
  // `micronutrientsLocked: false` explicitly.
  bool micronutrientsLocked = true,
  List<String> pinnedNutrients = const [],
  NutritionTargets? targets,
  DayTargets? dayTargets,
  bool? isTrainingDay,
}) => ClientNutritionSummary(
  date: DateTime(2026, 8, 20),
  calorieGoal: goal,
  targets: targets,
  dayTargets: dayTargets,
  isTrainingDay: isTrainingDay,
  totalCalories: totalCalories,
  macros: const MacroTotals(protein: 140, carbs: 190, fat: 60),
  loggedMeals: meals,
  sevenDayTrend: trend ??
      [
        for (var i = 6; i >= 0; i--)
          DailyCalorieTotal(
            date: DateTime(2026, 8, 20).subtract(Duration(days: i)),
            totalCalories: 1800 + i * 90,
            goal: goal,
          ),
      ],
  micronutrients: micronutrients,
  micronutrientsLocked: micronutrientsLocked,
  pinnedNutrients: pinnedNutrients,
);

/// A check-in as the console reads it, defaulting to one the client answered
/// and nobody has reviewed.
TrainerCheckIn fakeTrainerCheckIn({
  CheckInStatus status = CheckInStatus.submitted,
  int? day = 7,
  CheckInMacro macro = CheckInMacro.protein,
  DateTime? weekEnding,
  DateTime? previous,
  DateTime? next,
  CheckInWeekStats? stats,
  CheckInSubmission? submission,
}) {
  final week = weekEnding ?? DateTime(2026, 8, 23);
  return TrainerCheckIn(
    checkInDay: day,
    macro: macro,
    status: status,
    weekEnding: week,
    previousWeekEnding: previous,
    nextWeekEnding: next,
    questions: builtInQuestions,
    stats: stats ??
        CheckInWeekStats(
          firstDay: DateTime(week.year, week.month, week.day - 6),
          lastDay: week,
          sessionsPlanned: 4,
          sessionsCompleted: 3,
          daysLogged: 6,
          averageCalories: 2140,
          averageCalorieTarget: 2300,
          macro: macro,
          macroDaysHit: 5,
          weightChangeKg: -0.4,
        ),
    submission: submission ??
        (status.isAnswered
            ? CheckInSubmission(
                answers: builtInAnswers(note: 'Knee felt better on Thursday.'),
                submittedAt: DateTime.utc(2026, 8, 23, 19),
              )
            : null),
  );
}

CheckInInboxRow fakeInboxRow(
  String id,
  String name, {
  CheckInStatus status = CheckInStatus.submitted,
  int? day = 7,
}) => CheckInInboxRow(
  clientId: id,
  clientName: name,
  checkInDay: day,
  status: status,
  weekEnding: DateTime(2026, 8, 23),
  submittedAt: status.isAnswered ? DateTime.utc(2026, 8, 23, 19) : null,
);

/// A library meal with one item, so a test has something to edit and send.
TrainerMealTemplate fakeMealTemplate({
  String id = 'tpl-oats',
  String name = 'Overnight oats',
}) => TrainerMealTemplate(
  id: id,
  name: name,
  category: 'Breakfast',
  items: [
    MealTemplateItem(
      templateId: -1,
      foodId: 0,
      foodName: 'Oats',
      quantity: 80,
      unit: 'g',
      calories: 520,
      protein: 32,
      carbs: 64,
      fat: 14,
    ),
  ],
);


/// A signed-in account's state above the console, as the app provides it at
/// the root: the Dashboard's email-confirmation notice reads it. Pass as a
/// `MaterialApp.builder`.
Widget withAccount(BuildContext context, Widget? child) =>
    ChangeNotifierProvider<AccessProvider>.value(
      value: AccessProvider.withState(),
      child: child ?? const SizedBox.shrink(),
    );
