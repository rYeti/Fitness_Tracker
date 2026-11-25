import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/token_refresh_service.dart';
import 'package:ForgeForm/feature/auth/data/repositories/auth_repository.dart';
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';

/// A start with an expired access token shows the stored session at once and
/// renews it behind the first frame (docs/startup-performance.md).
void main() {
  late HttpServer server;
  late String baseUrl;
  late Completer<void> answer;
  var refreshStatus = 200;
  var refreshes = 0;

  Map<String, dynamic> session(String token, DateTime expiration) => {
    'id': 'u1',
    'token': token,
    'expiration': expiration.toIso8601String(),
    'refreshToken': 'refresh-$token',
    'username': 'mara',
    'email': 'mara@example.com',
    'firstName': 'Mara',
    'lastName': 'Klein',
    'dateOfBirth': '1990-04-02T00:00:00.000',
  };

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await SecureTokenStorage.clear();
    final stale = session('old', DateTime.now().subtract(const Duration(hours: 3)));
    await SecureTokenStorage.saveSession(
      token: 'old',
      refreshToken: 'refresh-old',
      userJson: jsonEncode(stale),
    );
    answer = Completer<void>();
    refreshStatus = 200;
    refreshes = 0;

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.host}:${server.port}/';
    server.listen((request) async {
      await request.drain<void>();
      refreshes++;
      await answer.future; // the cold API, still starting
      final response = request.response..statusCode = refreshStatus;
      if (refreshStatus == 200) {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(
          session('new', DateTime.now().add(const Duration(hours: 1))),
        ));
      }
      await response.close();
    });
  });

  tearDown(() => server.close(force: true));

  AuthNotifier notifier() =>
      AuthNotifier(AuthRepository(ApiClient(baseUrl: baseUrl)));

  test('the stored session is shown before the renewal answers, then renewed', () async {
    final auth = notifier();

    await auth.restoreSession();

    expect(auth.state.user?.token, 'old');
    answer.complete();
    await auth.sessionRenewal;
    expect(auth.state.user?.token, 'new');
    expect(await SecureTokenStorage.getRefreshToken(), 'refresh-new');
    expect(refreshes, 1);
  });

  test('signing out while the renewal is out keeps the user signed out', () async {
    final auth = notifier();

    await auth.restoreSession();
    await auth.logout();
    answer.complete();
    await auth.sessionRenewal;

    expect(auth.state.user, isNull);
    expect(await SecureTokenStorage.getToken(), isNull);
    expect(await SecureTokenStorage.getRefreshToken(), isNull);
  });

  test('a refused refresh token ends the session through onAuthExpired', () async {
    refreshStatus = 401;
    var expiries = 0;
    final sub = TokenRefreshService.instance.onAuthExpired.listen((_) => expiries++);
    addTearDown(sub.cancel);
    final auth = notifier();

    await auth.restoreSession();
    answer.complete();
    await auth.sessionRenewal;
    await pumpEventQueue();

    expect(expiries, 1);
    expect(await SecureTokenStorage.getToken(), isNull);
  });
}
