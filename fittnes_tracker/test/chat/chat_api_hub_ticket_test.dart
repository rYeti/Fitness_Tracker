import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/chat/data/chat_api.dart';

/// Answers every POST with one canned status and body.
class _CannedClient extends ApiClient {
  _CannedClient(this.status, [this.body]) : super(baseUrl: 'http://localhost');

  final int status;
  final Object? body;
  final List<String> paths = [];

  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    paths.add(path);
    final request = RequestOptions(path: path);
    final response = Response(
      requestOptions: request,
      statusCode: status,
      data: body,
    );
    if (status >= 400) {
      throw DioException(
        requestOptions: request,
        response: response,
        type: DioExceptionType.badResponse,
      );
    }
    return response;
  }
}

/// FF-SEC-010: how the app reads `POST api/chat/hub-ticket`.
/// See docs/chat-key-continuity.md §8.
void main() {
  test('a ticket is read from the answer', () async {
    final client = _CannedClient(200, {'ticket': 't', 'expiresInSeconds': 60});

    expect(await ChatApi(client: client).fetchHubTicket(), 't');
    expect(client.paths, ['api/chat/hub-ticket']);
  });

  test('an API without the endpoint (404) answers null', () async {
    expect(await ChatApi(client: _CannedClient(404)).fetchHubTicket(), isNull);
  });

  test('any other failure is thrown, not read as "no tickets"', () async {
    await expectLater(
      ChatApi(client: _CannedClient(401)).fetchHubTicket(),
      throwsA(isA<DioException>()),
    );
    await expectLater(
      ChatApi(client: _CannedClient(503)).fetchHubTicket(),
      throwsA(isA<DioException>()),
    );
  });
}
