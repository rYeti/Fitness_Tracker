import 'package:dio/dio.dart';

import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

/// A request the server refused, with the reason the UI should give.
class ExerciseDemoException implements Exception {
  final DemoFailure failure;
  final int? statusCode;

  /// The server's machine-readable `error`, kept for the log and for the two
  /// cases (`upload_missing`, `id_in_use`) the caller reacts to itself. Never
  /// shown: the API speaks English and the UI does not.
  final String? code;

  const ExerciseDemoException(this.failure, {this.statusCode, this.code});

  @override
  String toString() => 'ExerciseDemoException($failure, $statusCode, $code)';
}

/// `api/exercise-media`. Raw JSON in, typed models and [ExerciseDemoException]s out.
///
/// Resolves its client on first use rather than at construction, so a screen
/// that builds one in a test with nothing registered fails at the call, not at
/// build time.
class ExerciseDemoApi {
  ApiClient? _client;
  ExerciseDemoApi({ApiClient? client}) : _client = client;

  ApiClient get _http =>
      _client ??= sl<ApiClient>(instanceName: backendApiClient);

  Future<ExerciseMediaCapabilities> capabilities() async {
    final response = await _guard(
      () => _http.get('api/exercise-media/capabilities'),
    );
    return ExerciseMediaCapabilities.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<List<ExerciseMedia>> mine() async {
    final response = await _guard(() => _http.get('api/exercise-media/mine'));
    return (response.data as List)
        .cast<Map<String, dynamic>>()
        .map(ExerciseMedia.fromJson)
        .toList();
  }

  /// The videos of the caller's own Active trainer, under the caller's exercise
  /// ids. Empty with no trainer.
  Future<List<ClientExerciseMedia>> forMe() async {
    final response = await _guard(() => _http.get('api/exercise-media/for-me'));
    return (response.data as List)
        .cast<Map<String, dynamic>>()
        .map(ClientExerciseMedia.fromJson)
        .toList();
  }

  Future<ExerciseMediaMint> mint({
    required String id,
    required String exerciseId,
    required int byteLength,
    required String contentType,
    required int durationMs,
    required int width,
    required int height,
    String? cues,
  }) async {
    final response = await _guard(
      () => _http.post(
        'api/exercise-media',
        data: {
          'id': id,
          'exerciseId': exerciseId,
          'byteLength': byteLength,
          'contentType': contentType,
          'durationMs': durationMs,
          'width': width,
          'height': height,
          'cues': cues,
        },
      ),
    );
    return ExerciseMediaMint.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ExerciseMedia> confirm(String id) async {
    final response = await _guard(
      () => _http.post('api/exercise-media/$id/confirm'),
    );
    return ExerciseMedia.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ExerciseMedia> setCues(String id, String? cues) async {
    final response = await _guard(
      () => _http.put('api/exercise-media/$id/cues', data: {'cues': cues}),
    );
    return ExerciseMedia.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(String id) async {
    await _guard(() => _http.delete('api/exercise-media/$id'));
  }

  Future<ExerciseMediaUrl> url(String id) async {
    final response = await _guard(
      () => _http.get('api/exercise-media/$id/url'),
    );
    return ExerciseMediaUrl.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Response> _guard(Future<Response> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw _translate(e);
    }
  }

  /// Which refusal this was. 402 and the two 403s are the plan; the rest is
  /// the file or the network.
  static ExerciseDemoException _translate(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final code = data is Map ? data['error'] as String? : null;

    final failure = switch ((status, code)) {
      (402, _) => DemoFailure.licenceLapsed,
      (403, 'paid_plan_required') => DemoFailure.paidPlanRequired,
      (403, _) => DemoFailure.paidPlanRequired,
      (404, _) => DemoFailure.notFound,
      (400, 'unsupported_type') => DemoFailure.unsupportedType,
      (400, 'too_large') => DemoFailure.tooLarge,
      (400, 'too_long') => DemoFailure.tooLong,
      (503, _) => DemoFailure.disabled,
      _ => DemoFailure.uploadFailed,
    };
    return ExerciseDemoException(failure, statusCode: status, code: code);
  }
}
