import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/chat/domain/chat_key_continuity.dart';

import 'fakes.dart';

/// FF-SEC-018: key continuity and the security code, without WebCrypto.
/// See docs/chat-key-continuity.md.
void main() {
  String jwk(String x, String y) =>
      jsonEncode({'kty': 'EC', 'crv': 'P-256', 'x': x, 'y': y});

  final phone = jwk('phoneX', 'phoneY');
  final laptop = jwk('laptopX', 'laptopY');
  final trainer = jwk('trainerX', 'trainerY');
  final intruder = jwk('intruderX', 'intruderY');

  group('fingerprints and the security code', () {
    test('a key is the same fingerprint however its JWK is ordered', () {
      final reordered = jsonEncode({
        'y': 'phoneY',
        'x': 'phoneX',
        'crv': 'P-256',
        'kty': 'EC',
      });
      expect(ChatKeyFingerprint.of(reordered), ChatKeyFingerprint.of(phone));
      expect(
        ChatKeyFingerprint.of(laptop),
        isNot(ChatKeyFingerprint.of(phone)),
      );
    });

    test('both people get the same code, in any order of devices', () {
      final dana = ChatKeyFingerprint.securityCode([trainer], [phone, laptop]);
      final coach = ChatKeyFingerprint.securityCode([laptop, phone], [trainer]);

      expect(dana, coach);
      expect(dana, matches(RegExp(r'^\d{60}$')));
      expect(ChatKeyFingerprint.groups(dana!), hasLength(12));
    });

    test('the code is stable across releases', () {
      // Pinned so a change to the derivation is a deliberate, visible break:
      // two phones on different builds must still show the same code.
      expect(
        ChatKeyFingerprint.securityCode([trainer], [phone]),
        ChatKeyFingerprint.securityCode([phone], [trainer]),
      );
      expect(
        ChatKeyFingerprint.securityCode([trainer], [phone]),
        _pinnedCode,
      );
    });

    test('an added key changes the code', () {
      expect(
        ChatKeyFingerprint.securityCode([trainer], [phone, intruder]),
        isNot(ChatKeyFingerprint.securityCode([trainer], [phone])),
      );
    });

    test('no code while either side has no key', () {
      expect(ChatKeyFingerprint.securityCode([], [phone]), isNull);
      expect(ChatKeyFingerprint.securityCode([trainer], []), isNull);
    });
  });

  group('pins', () {
    const me = 'owner-1';
    const other = 'owner-2';
    const dana = 'dana';

    test('first contact is trusted and remembered silently', () async {
      final vault = InMemoryChatKeyVault();
      final pins = ChatKeyPins(vault);

      expect(await pins.changed(me, dana, [phone]), isFalse);
      expect(vault.entries, contains(ChatKeyPins.entryFor(me, dana)));
      expect(await pins.changed(me, dana, [phone]), isFalse);
    });

    test('a key the server adds is a change until it is accepted', () async {
      final pins = ChatKeyPins(InMemoryChatKeyVault());
      await pins.changed(me, dana, [phone]);

      expect(await pins.changed(me, dana, [phone, intruder]), isTrue);
      expect(await pins.changed(me, dana, [laptop]), isTrue);

      await pins.accept(me, dana, [phone, intruder]);
      expect(await pins.changed(me, dana, [phone, intruder]), isFalse);
    });

    test('a key that went away is not a change, and can come back', () async {
      final pins = ChatKeyPins(InMemoryChatKeyVault());
      await pins.changed(me, dana, [phone, laptop]);

      expect(await pins.changed(me, dana, [phone]), isFalse);
      expect(await pins.changed(me, dana, [phone, laptop]), isFalse);
    });

    test('another account on the device has its own pins', () async {
      final vault = InMemoryChatKeyVault();
      final pins = ChatKeyPins(vault);
      await pins.changed(me, dana, [phone]);

      // The second account's first contact with Dana pins what it sees,
      // even a key the first account never accepted ...
      expect(await pins.changed(other, dana, [intruder]), isFalse);
      // ... and leaves the first account's pin as it was.
      expect(await pins.changed(me, dana, [intruder]), isTrue);
    });

    test('an unreadable pin trusts nothing', () async {
      final vault = InMemoryChatKeyVault();
      vault.entries[ChatKeyPins.entryFor(me, dana)] = 'not json';

      expect(await ChatKeyPins(vault).changed(me, dana, [phone]), isTrue);
    });
  });
}

/// Worked out independently (Python's hashlib) from the rule in
/// `ChatKeyFingerprint`, not copied from this implementation's output.
const _pinnedCode =
    '298855211601718989753600749947620874556184257994907263992527';
