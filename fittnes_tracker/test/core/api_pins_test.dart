import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_pinning_io.dart';
import 'package:ForgeForm/core/network/api_pins.dart';

/// docs/device-encryption-and-pinning.md §2.
void main() {
  group('pinsApplyTo', () {
    final production = Uri.parse('https://$pinnedApiHost/');

    test('pins production on a phone', () {
      expect(pinsApplyTo(production, mobile: true), isTrue);
      expect(
        pinsApplyTo(
          Uri.parse('https://$pinnedApiHost/hubs/chat'),
          mobile: true,
        ),
        isTrue,
      );
    });

    test('leaves the web and desktop alone', () {
      expect(pinsApplyTo(production, mobile: false), isFalse);
    });

    test('leaves a local or review API alone', () {
      for (final dev in [
        'http://127.0.0.1:5080/',
        'http://10.0.2.2:5080/',
        'https://localhost:5001/',
        'http://$pinnedApiHost/',
      ]) {
        expect(pinsApplyTo(Uri.parse(dev), mobile: true), isFalse, reason: dev);
      }
    });

    test('leaves every other host alone', () {
      for (final other in [
        'https://abc.r2.cloudflarestorage.com/chat/x',
        'https://api.revenuecat.com/v1',
        'https://world.openfoodfacts.org/api',
        'https://fcm.googleapis.com/',
      ]) {
        expect(
          pinsApplyTo(Uri.parse(other), mobile: true),
          isFalse,
          reason: other,
        );
      }
    });

  });

  group('the pin set', () {
    test('holds at least two independent keys and no duplicates', () {
      expect(apiPins.length, greaterThanOrEqualTo(2));
      expect(
        apiPins.map((p) => p.spkiSha256).toSet(),
        hasLength(apiPins.length),
      );
    });

  });

  group('a pinned connection', () {
    final dir = '${Directory.current.path}/test/core/pinning_fixtures';
    String read(String name) => File('$dir/$name').readAsStringSync();
    final trustedRoot = ApiPin('test root', '', read('trusted-ca.pem'));

    Future<HttpServer> serve(String leaf) async {
      final context =
          SecurityContext()
            ..useCertificateChainBytes(utf8.encode(read('$leaf-leaf.pem')))
            ..usePrivateKeyBytes(utf8.encode(read('$leaf-leaf.key')));
      final server = await HttpServer.bindSecure('localhost', 0, context);
      server.listen(
        (r) =>
            r.response
              ..write('ok')
              ..close(),
      );
      return server;
    }

    Future<String> get(HttpServer server, Iterable<ApiPin> pins) async {
      final client = HttpClient(context: pinnedSecurityContext(pins));
      try {
        final request = await client.getUrl(
          Uri.parse('https://localhost:${server.port}/'),
        );
        final response = await request.close();
        return await response.transform(utf8.decoder).join();
      } finally {
        client.close(force: true);
      }
    }

    test('succeeds when the chain ends in a pinned key', () async {
      final server = await serve('trusted');
      addTearDown(server.close);

      expect(await get(server, [trustedRoot]), 'ok');
    });

    test('succeeds through an intermediate, as a real chain is shaped',
        () async {
      // root -> intermediate -> leaf, the server sending leaf + intermediate
      // and only the root pinned: what Cloud Run serves under a GTS root.
      final server = await serve('chain');
      addTearDown(server.close);
      final root = ApiPin('chain root', '', read('chain-ca.pem'));

      expect(await get(server, [root]), 'ok');
      await expectLater(
        get(server, [trustedRoot]),
        throwsA(isA<HandshakeException>()),
      );
    });

    test('is refused when the chain ends in any other key', () async {
      // An interception proxy with its own root, which a phone may trust.
      final server = await serve('interceptor');
      addTearDown(server.close);

      await expectLater(
        get(server, [trustedRoot]),
        throwsA(isA<HandshakeException>()),
      );
    });

    test(
      'the production pins refuse a certificate Google did not issue',
      () async {
        final server = await serve('trusted');
        addTearDown(server.close);

        await expectLater(
          get(server, apiPins),
          throwsA(isA<HandshakeException>()),
        );
      },
    );
  });
}

