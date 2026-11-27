import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';

/// Thin wrapper over `api/TrainerConsole` — raw JSON in, no domain mapping
/// (that's [TrainerConsoleRepository]'s job).
class TrainerConsoleApi {
  final ApiClient _client;

  TrainerConsoleApi({ApiClient? client})
    : _client = client ?? sl<ApiClient>(instanceName: backendApiClient);

  /// Active clients with the stats the Dashboard roster displays.
  Future<List<Map<String, dynamic>>> fetchRoster() async {
    final response = await _client.get('api/TrainerConsole/roster');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchDashboardKpis() async {
    final response = await _client.get('api/TrainerConsole/dashboard-kpis');
    return response.data as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchClientWeightHistory(String clientId) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/weight-history',
    );
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchClientMeasurements(String clientId) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/measurements',
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchClientPhotos(String clientId) async {
    final response = await _client.get('api/TrainerConsole/$clientId/photos');
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchClientWorkoutSummary(String clientId) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/workout-summary',
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchClientWorkoutHistory(
    String clientId,
    DateTime date,
  ) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/workout-history',
      queryParameters: {'date': _dateParam(date)},
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchClientNutritionSummary(
    String clientId,
    DateTime date,
  ) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/nutrition-summary',
      queryParameters: {'date': _dateParam(date)},
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createClientWorkoutPlan(
    String clientId,
    Map<String, dynamic> plan,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/$clientId/workout-plans',
      data: plan,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateClientWorkoutPlan(
    String clientId,
    String planId,
    Map<String, dynamic> plan,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/$clientId/workout-plans/$planId',
      data: plan,
    );
    return response.data as Map<String, dynamic>;
  }

  /// `GET api/TrainerConsole/{clientId}/session-history?count=` — returns
  /// `List<ClientSessionSummaryDto>` newest-first. `count` must be 1..50 or
  /// the controller 400s.
  Future<List<Map<String, dynamic>>> fetchClientSessionHistory(
    String clientId, {
    int count = 10,
  }) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/session-history',
      queryParameters: {'count': count},
    );
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> fetchClientWorkouts(String clientId) async {
    final response = await _client.get('api/TrainerConsole/$clientId/workouts');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> fetchClientExerciseLibrary(String clientId) async {
    final response = await _client.get('api/TrainerConsole/$clientId/exercises');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createTrainerExercise(
    String clientId,
    Map<String, dynamic> exercise,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/$clientId/exercises',
      data: exercise,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createClientWorkout(
    String clientId,
    Map<String, dynamic> workout,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/$clientId/workouts',
      data: workout,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateClientWorkout(
    String clientId,
    String workoutId,
    Map<String, dynamic> workout,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/$clientId/workouts/$workoutId',
      data: workout,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<void> deleteClientWorkout(String clientId, String workoutId) async {
    await _client.delete('api/TrainerConsole/$clientId/workouts/$workoutId');
  }

  Future<void> deleteClientWorkoutPlan(String clientId, String planId) async {
    await _client.delete('api/TrainerConsole/$clientId/workout-plans/$planId');
  }

  Future<void> activateClientWorkoutPlan(String clientId, String planId) async {
    await _client.post(
      'api/TrainerConsole/$clientId/workout-plans/$planId/activate',
    );
  }

  Future<Map<String, dynamic>> extendClientPlanSchedule(
    String clientId,
    String planId,
    int toDurationDays,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/$clientId/workout-plans/$planId/schedule/extend',
      data: {'toDurationDays': toDurationDays},
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> setClientPlanSchedule(
    String clientId,
    String planId,
    Map<String, dynamic> schedule,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/$clientId/workout-plans/$planId/schedule',
      data: schedule,
    );
    return response.data as Map<String, dynamic>;
  }

  /// Replaces the whole pinned-nutrients set for this client. The server
  /// treats this as a full replacement, never an add/remove — see
  /// `docs/trainer-console-micronutrients.md`.
  Future<void> setClientNutrientPins(String clientId, List<String> nutrientKeys) async {
    await _client.put(
      'api/TrainerConsole/$clientId/nutrient-pins',
      data: nutrientKeys,
    );
  }

  /// Sets the client's nutrition targets, replacing any already set — the
  /// body is the whole state, a rest day included or not.
  Future<Map<String, dynamic>> setClientNutritionTargets(
    String clientId,
    Map<String, dynamic> targets,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/$clientId/nutrition-targets',
      data: targets,
    );
    return response.data as Map<String, dynamic>;
  }

  /// Clears the client's nutrition targets, handing them back their own goal.
  Future<void> clearClientNutritionTargets(String clientId) async {
    await _client.delete('api/TrainerConsole/$clientId/nutrition-targets');
  }

  // ── Meal template library (`api/TrainerConsole/meal-templates`) ─────────

  /// The trainer's console library — not their diary templates.
  Future<List<Map<String, dynamic>>> fetchMealTemplates() async {
    final response = await _client.get('api/TrainerConsole/meal-templates');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<void> createMealTemplate(Map<String, dynamic> body) async {
    await _client.post('api/TrainerConsole/meal-templates', data: body);
  }

  Future<void> updateMealTemplate(
    String templateId,
    Map<String, dynamic> body,
  ) async {
    await _client.put(
      'api/TrainerConsole/meal-templates/$templateId',
      data: body,
    );
  }

  Future<void> deleteMealTemplate(String templateId) async {
    await _client.delete('api/TrainerConsole/meal-templates/$templateId');
  }

  /// Sends the client a copy of library meal [templateId], stored under [copyId].
  Future<void> sendMealTemplate(
    String clientId, {
    required String templateId,
    required String copyId,
  }) async {
    await _client.post(
      'api/TrainerConsole/meal-templates/$templateId/send',
      data: {'clientId': clientId, 'id': copyId},
    );
  }

  // ── Programme library (`api/TrainerConsole/programmes`) ────────────────

  Future<List<Map<String, dynamic>>> fetchProgrammes() async {
    final response = await _client.get('api/TrainerConsole/programmes');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchProgramme(String programmeId) async {
    final response = await _client.get(
      'api/TrainerConsole/programmes/$programmeId',
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createProgramme(Map<String, dynamic> body) async {
    final response = await _client.post(
      'api/TrainerConsole/programmes',
      data: body,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateProgramme(
    String programmeId,
    Map<String, dynamic> body,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/programmes/$programmeId',
      data: body,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<void> deleteProgramme(String programmeId) async {
    await _client.delete('api/TrainerConsole/programmes/$programmeId');
  }

  Future<List<Map<String, dynamic>>> fetchLibraryExercises() async {
    final response = await _client.get('api/TrainerConsole/programmes/exercises');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> createLibraryExercise(
    Map<String, dynamic> exercise,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/programmes/exercises',
      data: exercise,
    );
    return response.data as Map<String, dynamic>;
  }

  /// Gives [clientId] a copy of the programme, stored as plan [planId].
  Future<Map<String, dynamic>> assignProgramme(
    String programmeId, {
    required String clientId,
    required String planId,
    required bool makeActive,
    Map<String, dynamic>? schedule,
  }) async {
    final response = await _client.post(
      'api/TrainerConsole/programmes/$programmeId/assign',
      data: {
        'clientId': clientId,
        'planId': planId,
        'makeActive': makeActive,
        if (schedule != null) 'schedule': schedule,
      },
    );
    return response.data as Map<String, dynamic>;
  }

  /// Date-only, so a device in a timezone behind UTC doesn't ask the server
  /// for the previous day.
  static String _dateParam(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// One row per Active client: where their current check-in week stands.
  Future<List<Map<String, dynamic>>> fetchCheckInInbox() async {
    final response = await _client.get('api/TrainerConsole/check-ins');
    return (response.data as List).cast<Map<String, dynamic>>();
  }

  /// [clientId]'s check-in for the week ending on [weekEnding] (`yyyy-MM-dd`),
  /// or their current week when null.
  Future<Map<String, dynamic>> fetchClientCheckIn(
    String clientId, {
    String? weekEnding,
  }) async {
    final response = await _client.get(
      'api/TrainerConsole/$clientId/check-in',
      queryParameters: {if (weekEnding != null) 'weekEnding': weekEnding},
    );
    return response.data as Map<String, dynamic>;
  }

  /// Replaces [clientId]'s check-in day (ISO weekday, null for off) and macro.
  Future<void> setClientCheckInSettings(
    String clientId, {
    required int? day,
    required String macro,
  }) async {
    await _client.put(
      'api/TrainerConsole/$clientId/check-in-settings',
      data: {'day': day, 'macro': macro},
    );
  }

  /// The trainer's standard check-in questions.
  Future<List<dynamic>> fetchCheckInQuestions() async {
    final response = await _client.get('api/TrainerConsole/check-in-questions');
    return (response.data as Map<String, dynamic>)['questions'] as List? ?? const [];
  }

  /// Replaces the trainer's standard check-in questions; answers with the set
  /// as stored.
  Future<List<dynamic>> setCheckInQuestions(
    List<Map<String, dynamic>> questions,
  ) async {
    final response = await _client.put(
      'api/TrainerConsole/check-in-questions',
      data: {'questions': questions},
    );
    return (response.data as Map<String, dynamic>)['questions'] as List? ?? const [];
  }

  /// Gives [clientId] their own check-in questions, or with null puts them
  /// back on the trainer's standard set. Its own endpoint, never a field of
  /// check-in-settings: a shipped console sends that body without it.
  Future<void> setClientCheckInQuestions(
    String clientId,
    List<Map<String, dynamic>>? questions,
  ) async {
    await _client.put(
      'api/TrainerConsole/$clientId/check-in-questions',
      data: {'questions': questions},
    );
  }

  Future<Map<String, dynamic>> markCheckInReviewed(
    String clientId,
    String weekEnding,
  ) async {
    final response = await _client.post(
      'api/TrainerConsole/$clientId/check-ins/$weekEnding/reviewed',
    );
    return response.data as Map<String, dynamic>;
  }
}
