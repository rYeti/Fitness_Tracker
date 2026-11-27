import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/providers/access_provider.dart';

/// A restored session's status check waits for the token's renewal, which can
/// outlast a sign-out (docs/startup-performance.md). Its answer is the signed-out
/// account's and must not land on the next one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a status answer for a signed-out session is not kept', () async {
    SharedPreferences.setMockInitialValues({});
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'isTrainer': true, 'isTrainerClient': false}));
      await request.response.close();
    });
    final baseUrl = 'http://${server.address.host}:${server.port}/';
    final access = AccessProvider();
    final token = Completer<String>();

    final restored = access.initialize(
      userId: 'mara',
      serverBaseUrl: baseUrl,
      bearerToken: token.future,
    );
    await access.reset(); // signed out while the renewal was out
    token.complete('renewed');
    await restored;

    expect(access.isTrainer, isFalse);
    expect(access.roleResolved, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('access_cached_user_id'), isNull);
  });
}
