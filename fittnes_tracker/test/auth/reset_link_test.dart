
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/auth/data/reset_link.dart';

/// Issue #199: the reset email points at a verified App Link
/// (`https://app.forgeform.de/reset#token=…`). The older shapes stay readable,
/// because links already mailed and builds already shipped use them.
/// docs/email-confirmation-and-app-links.md §2.
void main() {
  group('on a device', () {
    String? read(String link) => resetTokenFromLink(Uri.parse(link), web: false);

    test('reads the App Link, the token in the fragment', () {
      expect(read('https://app.forgeform.de/reset#token=a%2Bb%2Fc%3D'), 'a+b/c=');
    });

    test('still reads the package-named scheme link', () {
      expect(read('forgeform://reset-password?token=abc'), 'abc');
    });

    test('ignores another host, another path, and a link with no token', () {
      expect(read('https://evil.example/reset#token=abc'), isNull);
      expect(read('https://app.forgeform.de/other#token=abc'), isNull);
      expect(read('https://app.forgeform.de/reset'), isNull);
      expect(read('https://app.forgeform.de/reset#token='), isNull);
      expect(read('https://app.forgeform.de/reset?token=abc'), isNull);
      expect(read('forgeform://join-trainer?code=ABCD2345'), isNull);
      expect(read('https://app.forgeform.de/#reset=abc'), isNull);
    });

    test('a malformed fragment is no token, not a crash', () {
      expect(read('https://app.forgeform.de/reset#token=%E0%A4%A'), isNull);
    });
  });

  group('in the web app', () {
    String? read(String link) => resetTokenFromLink(Uri.parse(link), web: true);

    test('reads the new path on whatever host serves the bundle', () {
      expect(read('https://app.forgeform.de/reset#token=abc'), 'abc');
      expect(read('http://localhost:8080/reset#token=abc'), 'abc');
    });

    test('still reads the API page\'s /#reset=', () {
      expect(read('https://app.forgeform.de/#reset=abc'), 'abc');
    });

    test('an ordinary address is not a reset', () {
      expect(read('https://app.forgeform.de/'), isNull);
      expect(read('https://app.forgeform.de/?invite=ABCD2345'), isNull);
    });
  });

}
