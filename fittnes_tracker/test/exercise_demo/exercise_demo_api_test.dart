import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';

/// A client that answers every call with one canned response, so the API's
/// reading of a refusal can be tested without a server.
class _CannedClient extends ApiClient {
  _CannedClient({this.status = 200, this.body})
    : super(baseUrl: 'http://localhost');

  final int status;
  final Object? body;
  final List<String> paths = [];

  Future<Response> _answer(String method, String path) async {
    paths.add('$method $path');
    final options = RequestOptions(path: path);
    final response = Response(
      requestOptions: options,
      statusCode: status,
      data: body,
    );
    if (status >= 400) {
      throw DioException(
        requestOptions: options,
        response: response,
        type: DioExceptionType.badResponse,
      );
    }
    return response;
  }

  @override
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) => _answer('GET', path);

  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) => _answer('POST', path);

  @override
  Future<Response> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) => _answer('PUT', path);

  @override
  Future<Response> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) => _answer('DELETE', path);
}

Future<ExerciseDemoException> _refusedWith(int status, [String? code]) async {
  final api = ExerciseDemoApi(
    client: _CannedClient(
      status: status,
      body: code == null ? null : {'error': code},
    ),
  );
  try {
    await api.confirm('m');
  } on ExerciseDemoException catch (e) {
    return e;
  }
  fail('expected a refusal');
}

void main() {
  group('how a refusal is read', () {
    test('402 is a lapsed plan', () async {
      expect(
        (await _refusedWith(402, 'licence_lapsed')).failure,
        DemoFailure.licenceLapsed,
      );
    });

    test('403 is the plan not covering demos', () async {
      expect(
        (await _refusedWith(403, 'paid_plan_required')).failure,
        DemoFailure.paidPlanRequired,
      );
    });

    test('404 is an exercise or video that is not there', () async {
      expect(
        (await _refusedWith(404, 'not_found')).failure,
        DemoFailure.notFound,
      );
    });

    test('the file problems the server names are kept apart', () async {
      expect(
        (await _refusedWith(400, 'unsupported_type')).failure,
        DemoFailure.unsupportedType,
      );
      expect(
        (await _refusedWith(400, 'too_large')).failure,
        DemoFailure.tooLarge,
      );
      expect(
        (await _refusedWith(400, 'too_long')).failure,
        DemoFailure.tooLong,
      );
    });

    test('503 is the feature being off', () async {
      expect((await _refusedWith(503)).failure, DemoFailure.disabled);
    });

    test('anything else is an upload that did not finish', () async {
      expect((await _refusedWith(500)).failure, DemoFailure.uploadFailed);
      expect(
        (await _refusedWith(409, 'upload_missing')).failure,
        DemoFailure.uploadFailed,
      );
    });

    test(
      'the server\'s code is kept for the two the caller reacts to',
      () async {
        expect(
          (await _refusedWith(409, 'upload_missing')).code,
          'upload_missing',
        );
        expect((await _refusedWith(409, 'id_in_use')).code, 'id_in_use');
      },
    );
  });

  group('requests', () {
    test('each call goes to its own route', () async {
      final client = _CannedClient(
        body: {
          'id': 'm',
          'exerciseId': 'e',
          'uploadUrl': 'https://x.test/u',
          'url': 'https://x.test/p',
          'enabled': true,
        },
      );
      final api = ExerciseDemoApi(client: client);

      await api.capabilities();
      await api.confirm('m');
      await api.setCues('m', 'x');
      await api.delete('m');
      await api.url('m');
      await api.mint(
        id: 'm',
        exerciseId: 'e',
        byteLength: 1,
        contentType: 'video/mp4',
        durationMs: 1,
        width: 1,
        height: 1,
      );

      expect(client.paths, [
        'GET api/exercise-media/capabilities',
        'POST api/exercise-media/m/confirm',
        'PUT api/exercise-media/m/cues',
        'DELETE api/exercise-media/m',
        'GET api/exercise-media/m/url',
        'POST api/exercise-media',
      ]);
    });
  });

  group('for-me', () {
    test('reads the trainee\'s list, filed under their own exercise ids', () async {
      final client = _CannedClient(
        body: [
          {
            'exerciseId': 'ex-1',
            'mediaId': 'm-1',
            'contentType': 'video/mp4',
            'byteLength': 1000,
            'durationMs': 18000,
            'width': 1080,
            'height': 1920,
            'cues': 'Brace first',
            'updatedAt': '2026-10-07T10:00:00Z',
          },
        ],
      );
      final list = await ExerciseDemoApi(client: client).forMe();

      expect(client.paths, ['GET api/exercise-media/for-me']);
      expect(list.single.exerciseId, 'ex-1');
      expect(list.single.mediaId, 'm-1');
      expect(list.single.cues, 'Brace first');
      expect(list.single.duration, const Duration(seconds: 18));
      expect(list.single.aspectRatio, closeTo(9 / 16, 0.001));
    });

    test('an empty answer is no trainer, or no videos', () async {
      final list = await ExerciseDemoApi(
        client: _CannedClient(body: <Object>[]),
      ).forMe();
      expect(list, isEmpty);
    });

    test('a size the trainer\'s device never reported is shown as 16:9', () async {
      final list = await ExerciseDemoApi(
        client: _CannedClient(
          body: [
            {
              'exerciseId': 'ex-1',
              'mediaId': 'm-1',
              'width': 0,
              'height': 0,
              'updatedAt': 'not a date',
            },
          ],
        ),
      ).forMe();
      expect(list.single.aspectRatio, closeTo(16 / 9, 0.001));
    });
  });
}
