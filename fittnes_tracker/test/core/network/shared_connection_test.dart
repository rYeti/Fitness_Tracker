import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/shared_http_adapter.dart';

/// Every API client the app builds shares one connection pool.
///
/// One app start opened 24 HTTPS connections to the API. Each answer was about
/// 1 KB, but each connection began with a full TLS handshake — about 7 KB of
/// Google's certificate chain — so most of the 294 KB the start cost was
/// handshakes (docs/mobile-data-usage.md §10). Every `ApiClient` had a Dio of
/// its own, and every Dio a connection pool of its own, closed after 3 s idle.
///
/// The API here is a real loopback server, so a connection is a real TCP
/// connection: each distinct client port the server sees is one more
/// connection the phone would have paid a handshake for.
void main() {
  late HttpServer server;
  late String baseUrl;
  late Set<int> connections;
  var answerAfter = Duration.zero;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await SecureTokenStorage.clear();
    await SecureTokenStorage.saveSession(
      token: 'access-1',
      refreshToken: 'refresh-1',
      userJson: '{}',
    );
    connections = {};
    answerAfter = Duration.zero;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.host}:${server.port}/';
    server.listen((request) async {
      await request.drain<void>();
      connections.add(request.connectionInfo!.remotePort);
      await Future<void>.delayed(answerAfter);
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write('{}');
      await request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  test('separate clients reuse one connection', () async {
    // What a start builds: the backend client, the push's and the pull's.
    final clients = [
      for (var i = 0; i < 3; i++) ApiClient(baseUrl: baseUrl),
    ];

    for (final client in clients) {
      await client.get('api/Sync/changes');
    }

    expect(connections, hasLength(1));
  });

  test('a connection outlives a pause between two bursts', () async {
    await ApiClient(baseUrl: baseUrl).get('api/TrainerClient/status');
    // Longer than the 3 s Dio closes an idle connection after by default.
    await Future<void>.delayed(const Duration(seconds: 4));
    await ApiClient(baseUrl: baseUrl).get('api/Sync/changes');

    expect(connections, hasLength(1));
  });

  test('a burst of parallel requests shares a few connections', () async {
    // Long enough that all ten are in flight at once.
    answerAfter = const Duration(milliseconds: 100);
    final client = ApiClient(baseUrl: baseUrl);

    await Future.wait([
      for (var i = 0; i < 10; i++) client.get('api/TrainerConsole/roster'),
    ]);

    expect(connections.length, lessThanOrEqualTo(4));
  });

  test('a plain Dio given the shared adapter joins the same pool', () async {
    // AccessProvider's status check uses a Dio of its own, without the
    // ApiClient interceptors.
    final dio = Dio(BaseOptions(baseUrl: baseUrl))
      ..httpClientAdapter = sharedHttpAdapter!;

    await dio.get<void>('api/TrainerClient/status');
    await ApiClient(baseUrl: baseUrl).get('api/Sync/changes');

    expect(connections, hasLength(1));
  });
}
