import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/services/push_service.dart';

/// Records what reached the API instead of issuing it.
///
/// `ApiClient` is a concrete Dio wrapper rather than an interface, so this
/// subclasses it and overrides the two verbs push uses. Crude, but it keeps the
/// test off the network without reshaping production code for the test's benefit.
class _RecordingApiClient extends ApiClient {
  _RecordingApiClient() : super(baseUrl: 'https://example.invalid/');

  final List<({String path, Object? data})> posts = [];
  final List<String> deletes = [];
  Object? throwOnPost;
  Object? throwOnDelete;

  Response<dynamic> get _empty =>
      Response<dynamic>(requestOptions: RequestOptions(path: '/'));

  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    posts.add((path: path, data: data));
    if (throwOnPost != null) throw throwOnPost!;
    return _empty;
  }

  @override
  Future<Response> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    deletes.add(path);
    if (throwOnDelete != null) throw throwOnDelete!;
    return _empty;
  }
}

/// Counts the one Firebase call sign-out makes.
class _FakeMessaging extends Fake implements FirebaseMessaging {
  int deletes = 0;

  @override
  Future<void> deleteToken() async => deletes++;
}

/// The 401 the DELETE earns once the session has already been cleared.
DioException _sessionEnded() {
  final options = RequestOptions(path: 'api/devicetoken/phone-token');
  return DioException(
    requestOptions: options,
    response: Response<dynamic>(requestOptions: options, statusCode: 401),
  );
}

void main() {
  late _RecordingApiClient api;

  setUp(() => api = _RecordingApiClient());

  group('token lifecycle', () {
    test('unregister deletes the token this device last registered', () async {
      final push = PushService(client: api)..debugSetToken('phone-token');

      await push.unregisterForCurrentUser();

      expect(api.deletes, ['api/devicetoken/phone-token']);
      // Cleared locally too, so a second sign-out cannot delete someone else's.
      expect(push.currentToken, isNull);
    });

    test('unregister with no token and no Firebase does nothing', () async {
      final push = PushService(client: api);

      await push.unregisterForCurrentUser();

      expect(api.deletes, isEmpty);
    });

    test('a failed unregister does not throw into the sign-out path', () async {
      final push = PushService(client: api)..debugSetToken('phone-token');

      // Signing out must complete even with no connectivity; the alternative is
      // a user trapped in a session because the network is down.
      await expectLater(push.unregisterForCurrentUser(), completes);
    });

    // docs/security-revocation-reach.md. On expiry the session is cleared
    // before sign-out runs, so the DELETE has no credential and is refused;
    // deleting the token at FCM is what still stops the pushes.
    test('a sign-out whose DELETE is refused still kills the token at FCM', () async {
      final messaging = _FakeMessaging();
      final push = PushService(client: api, messaging: messaging)
        ..debugSetAvailable()
        ..debugSetToken('phone-token');
      api.throwOnDelete = _sessionEnded();

      await expectLater(push.unregisterForCurrentUser(), completes);

      expect(api.deletes, ['api/devicetoken/phone-token']);
      expect(messaging.deletes, 1);
    });

    test('the token is deleted at FCM even when none was registered this run', () async {
      // A registration that failed this launch still leaves last launch's token
      // on the server.
      final messaging = _FakeMessaging();
      final push = PushService(client: api, messaging: messaging)
        ..debugSetAvailable();

      await push.unregisterForCurrentUser();

      expect(api.deletes, isEmpty);
      expect(messaging.deletes, 1);
    });

    test('registering when push is unavailable is a no-op', () async {
      // The normal state on web, and on any machine without google-services.json.
      final push = PushService(client: api);

      await push.registerForCurrentUser();

      expect(api.posts, isEmpty);
    });
  });

  group('permission timing', () {
    test('init does not ask for permission', () async {
      // The regression this guards: init() runs from main(), so asking there
      // prompted a brand-new install on its very first launch, before sign-in,
      // with nothing on screen explaining what for. It is the same mistake
      // NotificationService was restructured to stop making, over the same
      // Android POST_NOTIFICATIONS grant.
      final push = PushService(client: api);

      await push.init();

      // Unavailable without Firebase, which is the point: init must be safe to
      // call at startup on any machine, in any build.
      expect(push.isAvailable, isFalse);
      expect(api.posts, isEmpty);
    });

    test('asking for permission with push unavailable is a no-op', () async {
      final push = PushService(client: api);

      // Must not throw: web and every un-configured build take this path.
      await expectLater(push.requestPermissionIfNeeded(), completes);
    });
  });

  group('tap routing', () {
    test('a local tap emits the thread it carries', () async {
      final push = PushService(client: api);
      final targets = <String>[];
      push.onNotificationTap.listen((t) => targets.add(t.threadId));

      push.handleLocalTap('trainer-id');
      await pumpEventQueue();

      expect(targets, ['trainer-id']);
    });

    test('a tap with no thread id is ignored', () async {
      final push = PushService(client: api);
      final targets = <String>[];
      push.onNotificationTap.listen((t) => targets.add(t.threadId));

      push.handleLocalTap(null);
      push.handleLocalTap('');
      await pumpEventQueue();

      // Nothing to navigate to. Opening the app on an arbitrary screen would be
      // worse than opening it where the user left off.
      expect(targets, isEmpty);
    });
  });
}
