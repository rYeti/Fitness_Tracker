import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_pinning_io.dart';
import 'package:ForgeForm/core/network/api_pins.dart';
import 'package:ForgeForm/core/network/server_config.dart';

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

    test('the pinned host is the one production builds talk to', () {
      // A default that moves (a custom domain, another region) without the
      // pin moving with it would leave the app unpinned, silently.
      const shipped = String.fromEnvironment('FORGE_API_URL');
      if (shipped.isEmpty) {
        expect(Uri.parse(serverUrlDefault).host, pinnedApiHost);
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

    for (final pin in apiPins) {
      test('${pin.name}: the certificate carries the key its hash names', () {
        final cert = _Certificate.parse(pin.pem);
        expect(
          base64.encode(sha256.convert(cert.subjectPublicKeyInfo).bytes),
          pin.spkiSha256,
        );
      });

      test('${pin.name}: is a CA, and outlives the review date', () {
        final cert = _Certificate.parse(pin.pem);
        expect(cert.notAfter.isAfter(pinsReviewBy), isTrue);
        expect(cert.selfSigned, isTrue, reason: 'roots only, never a leaf');
      });
    }

    test('has not passed its review date', () {
      expect(
        DateTime.now().toUtc().isBefore(pinsReviewBy),
        isTrue,
        reason:
            'Review the API pins (docs/device-encryption-and-pinning.md §2.5): '
            "check the live chain still ends in one of them, then move "
            'pinsReviewBy on a year.',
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

/// Just enough DER to read a certificate's SubjectPublicKeyInfo and validity.
class _Certificate {
  _Certificate(this.subjectPublicKeyInfo, this.notAfter, this.selfSigned);

  final List<int> subjectPublicKeyInfo;
  final DateTime notAfter;
  final bool selfSigned;

  static _Certificate parse(String pem) {
    final der = base64.decode(
      pem
          .replaceAll(RegExp(r'-----[A-Z ]+-----'), '')
          .replaceAll(RegExp(r'\s'), ''),
    );
    final cert = _Tlv.at(der, 0);
    var field = _Tlv.at(der, cert.start); // tbsCertificate
    final tbsEnd = field.end;
    field = _Tlv.at(der, field.start);
    if (field.tag == 0xa0) field = _Tlv.at(der, field.end); // version
    final serial = field;
    final signature = _Tlv.at(der, serial.end);
    final issuer = _Tlv.at(der, signature.end);
    final validity = _Tlv.at(der, issuer.end);
    final subject = _Tlv.at(der, validity.end);
    final spki = _Tlv.at(der, subject.end);
    assert(spki.end <= tbsEnd);
    final notBefore = _Tlv.at(der, validity.start);
    final notAfter = _Tlv.at(der, notBefore.end);
    return _Certificate(
      der.sublist(spki.offset, spki.end),
      _time(
        notAfter.tag,
        String.fromCharCodes(der, notAfter.start, notAfter.end),
      ),
      _same(der, issuer, subject),
    );
  }

  static bool _same(List<int> der, _Tlv a, _Tlv b) =>
      a.end - a.offset == b.end - b.offset &&
      List.generate(
        a.end - a.offset,
        (i) => der[a.offset + i] == der[b.offset + i],
      ).every((x) => x);

  static DateTime _time(int tag, String s) {
    // UTCTime YYMMDDHHMMSSZ (years 1950–2049), or GeneralizedTime YYYYMMDD….
    final full =
        tag == 0x17
            ? '${int.parse(s.substring(0, 2)) < 50 ? '20' : '19'}$s'
            : s;
    return DateTime.utc(
      int.parse(full.substring(0, 4)),
      int.parse(full.substring(4, 6)),
      int.parse(full.substring(6, 8)),
    );
  }
}

class _Tlv {
  _Tlv(this.tag, this.offset, this.start, this.end);

  final int tag;
  final int offset; // where the tag is
  final int start; // where the content is
  final int end;

  static _Tlv at(List<int> der, int offset) {
    final tag = der[offset];
    var i = offset + 1;
    var length = der[i++];
    if (length & 0x80 != 0) {
      final bytes = length & 0x7f;
      length = 0;
      for (var k = 0; k < bytes; k++) {
        length = (length << 8) | der[i++];
      }
    }
    return _Tlv(tag, offset, i, i + length);
  }
}
