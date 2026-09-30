import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/token_refresh_service.dart';

/// A session that has ended must cost one request, not one per pending row.
///
/// The API is a real loopback [HttpServer] rather than a stubbed client: the
/// behaviour under test lives in Dio's interceptors, and a fake that overrides
/// `post` would step around exactly that. See docs/auth-session-expiry.md.
void main() {
  late HttpServer server;
  late String baseUrl;
  late List<String> hits;

  // What the fake API answers with; each test sets what it needs.
  var dataStatus = 401;
  var challenge = true;
  var refreshStatus = 401;

  late StreamSubscription<void> expirySub;
  late int expiries;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await SecureTokenStorage.clear(); // also drops the in-memory token cache
    await SecureTokenStorage.saveSession(
      token: 'access-1',
      refreshToken: 'refresh-1',
      userJson: '{}',
    );

    dataStatus = 401;
    challenge = true;
    refreshStatus = 401;
    hits = [];
    expiries = 0;
    expirySub = TokenRefreshService.instance.onAuthExpired.listen(
      (_) => expiries++,
    );

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.host}:${server.port}/';
    server.listen((request) async {
      await request.drain<void>();
      hits.add(request.uri.path);
      final response = request.response;
      if (request.uri.path.endsWith('api/auth/refresh')) {
        response.statusCode = refreshStatus;
      } else {
        response.statusCode = dataStatus;
        if (dataStatus == 401 && challenge) {
          response.headers.set(
            'www-authenticate',
            'Bearer error="invalid_token", error_description="expired"',
          );
        }
      }
      await response.close();
    });
  });

  tearDown(() async {
    await expirySub.cancel();
    await server.close(force: true);
  });

  Future<int?> post(ApiClient client, [String path = 'api/ScheduledWorkout']) async {
    try {
      await client.post(path, data: {});
      return 200;
    } on DioException catch (e) {
      return e.response?.statusCode;
    }
  }

  Future<List<int?>> postFive(ApiClient client) async => [
    for (var i = 0; i < 5; i++) await post(client),
  ];

  test('a background client stops after the server rejects its token', () async {
    final client = ApiClient(baseUrl: baseUrl, allowTokenRefresh: false);

    final statuses = await postFive(client);

    expect(statuses, everyElement(401));
    expect(hits, ['/api/ScheduledWorkout'], reason: 'one request, not five');
  });

  test('a 401 without the auth challenge is a business 401 and latches nothing',
      () async {
    challenge = false; // what ChatController's bare Unauthorized() looks like
    final client = ApiClient(baseUrl: baseUrl, allowTokenRefresh: false);

    final statuses = await postFive(client);

    expect(statuses, everyElement(401));
    expect(hits, hasLength(5));
  });

  test('a foreground client refreshes once, ends the session, then stops',
      () async {
    final client = ApiClient(baseUrl: baseUrl);

    final statuses = await postFive(client);

    expect(statuses, everyElement(401));
    expect(hits, ['/api/ScheduledWorkout', '/api/auth/refresh']);
    expect(expiries, 1);
    expect(await SecureTokenStorage.getToken(), isNull);
    expect(await SecureTokenStorage.getRefreshToken(), isNull);
  });

  test('an access token with no refresh token is ended, not left to 401 forever',
      () async {
    // Only the access token survived — the state that used to be silent.
    // clear() first, so the in-memory token cache is dropped with the store.
    await SecureTokenStorage.clear();
    FlutterSecureStorage.setMockInitialValues({'token': 'access-1'});
    final client = ApiClient(baseUrl: baseUrl);

    final statuses = await postFive(client);

    expect(statuses, everyElement(401));
    expect(hits, ['/api/ScheduledWorkout'], reason: 'nothing to refresh with');
    expect(expiries, 1);
    expect(await SecureTokenStorage.getToken(), isNull);
  });

  test('signing in again reopens a client that had latched', () async {
    final client = ApiClient(baseUrl: baseUrl, allowTokenRefresh: false);
    await postFive(client);
    expect(hits, hasLength(1));

    await SecureTokenStorage.saveSession(
      token: 'access-2',
      refreshToken: 'refresh-2',
      userJson: '{}',
    );
    dataStatus = 200;

    expect(await post(client), 200);
    expect(hits, hasLength(2));
  });

  test('api/auth endpoints still go out while a client is latched', () async {
    final client = ApiClient(baseUrl: baseUrl, allowTokenRefresh: false);
    await post(client);
    dataStatus = 200;

    expect(await post(client, 'api/auth/login'), 200);
    expect(hits, ['/api/ScheduledWorkout', '/api/auth/login']);
  });

  test('a refresh that fails for a transient reason ends nothing', () async {
    refreshStatus = 503;
    final client = ApiClient(baseUrl: baseUrl);

    final statuses = await postFive(client);

    expect(statuses, everyElement(401));
    // Every row still tries (and refreshes): the session may be fine.
    expect(hits.where((p) => p == '/api/ScheduledWorkout'), hasLength(5));
    expect(expiries, 0);
    expect(await SecureTokenStorage.getToken(), 'access-1');
    expect(await SecureTokenStorage.getRefreshToken(), 'refresh-1');
  });
}
