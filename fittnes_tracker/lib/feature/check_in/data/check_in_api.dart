import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:dio/dio.dart';

/// Why a check-in submission was refused.
enum CheckInSubmitError {
  /// Someone — this phone, a second tap, another device — already answered.
  alreadySubmitted,

  /// The week closed, or the coach changed the day, while the screen was open.
  weekClosed,

  /// The coach changed the questions while the screen was open.
  questionsChanged,

  /// Anything else: offline, a server error.
  failed,
}

/// The trainee's half of the weekly check-in, online-only like
/// `NutrientPinsApi`: nothing about it is stored on the device. See
/// docs/trainer-weekly-check-in.md.
class CheckInApi {
  final ApiClient _client;

  CheckInApi({ApiClient? client})
    : _client = client ?? sl<ApiClient>(instanceName: backendApiClient);

  /// The caller's current check-in as of [today], their own calendar date —
  /// the server can't know which day it is for them. Null when they have no
  /// trainer.
  Future<MyCheckIn?> fetchCurrent(DateTime today) async {
    try {
      final response = await _client.get(
        'api/CheckIn/current',
        queryParameters: {'today': checkInDayParam(today)},
      );
      return MyCheckIn.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Sends the answers for the week ending on [weekEnding], one per question
  /// the client was shown. Throws a [CheckInSubmitError] when refused.
  Future<MyCheckIn> submit({
    required DateTime weekEnding,
    required List<CheckInAnswer> answers,
  }) async {
    try {
      final response = await _client.post(
        'api/CheckIn',
        data: {
          'weekEnding': checkInDayParam(weekEnding),
          'answers': [
            for (final a in answers)
              {
                'questionId': a.question.id,
                'rating': a.rating,
                'yes': a.yes,
                'text': (a.text == null || a.text!.trim().isEmpty)
                    ? null
                    : a.text!.trim(),
              },
          ],
        },
      );
      return MyCheckIn.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final data = e.response?.data;
      final code = data is Map ? data['error'] : null;
      throw switch (e.response?.statusCode) {
        409 when code == 'questions_changed' =>
          CheckInSubmitError.questionsChanged,
        409 => CheckInSubmitError.alreadySubmitted,
        400 || 404 => CheckInSubmitError.weekClosed,
        _ => CheckInSubmitError.failed,
      };
    }
  }
}
