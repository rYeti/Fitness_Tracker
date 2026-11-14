/// Trust on first use for chat keys: which keys this device has already
/// agreed to encrypt to for each conversation partner, and the security code
/// two people compare to check the server handed out the right ones.
///
/// Pure Dart (SHA-256 from `package:crypto`, no WebCrypto), so every rule
/// here is testable under `flutter test` without key material. See
/// docs/chat-key-continuity.md.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:ForgeForm/feature/chat/data/chat_key_vault.dart';

/// Thrown by `ChatCrypto.encrypt` when the partner's key list holds a key
/// this account has not accepted yet. The message is not sent: it waits in
/// the outbox until the user accepts (`ChatCrypto.acceptPeerKey`).
class ChatKeyChangedException implements Exception {
  final String otherPartyId;

  const ChatKeyChangedException(this.otherPartyId);

  @override
  String toString() => 'ChatKeyChangedException($otherPartyId)';
}

/// Fingerprints and the security code.
class ChatKeyFingerprint {
  ChatKeyFingerprint._();

  /// Groups of five digits in a code: two halves of six, one per person.
  static const groupCount = 12;

  /// SHA-256 over the key's curve and coordinates, in hex.
  ///
  /// Read from the parsed JWK rather than hashed as a string, so the same key
  /// serialised with its members in another order is the same fingerprint.
  /// A JWK that doesn't parse is hashed whole: it is still one value, and a
  /// different one from any real key.
  static String of(String publicKeyJwk) {
    String canonical;
    try {
      final jwk = jsonDecode(publicKeyJwk) as Map<String, dynamic>;
      canonical = '${jwk['crv']}:${jwk['x']}:${jwk['y']}';
    } catch (_) {
      canonical = publicKeyJwk;
    }
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  /// The 60-digit code for a conversation, or null if either side has no key.
  ///
  /// Each person's half is 30 digits derived from every device key they
  /// have, in any order; the two halves are put in sorted order, so both
  /// people see the same code whichever of them is "mine".
  static String? securityCode(
    Iterable<String> myKeys,
    Iterable<String> theirKeys,
  ) {
    final mine = _half(myKeys);
    final theirs = _half(theirKeys);
    if (mine == null || theirs == null) return null;
    final halves = [mine, theirs]..sort();
    return halves.join();
  }

  /// [code] in groups of five, for display and for a screen reader.
  static List<String> groups(String code) => [
    for (var i = 0; i < code.length; i += 5) code.substring(i, i + 5),
  ];

  static String? _half(Iterable<String> keys) {
    final prints = {for (final key in keys) of(key)}.toList()..sort();
    if (prints.isEmpty) return null;
    final digest =
        sha256.convert(utf8.encode('forgeform-chat-code-v1|${prints.join('|')}')).bytes;
    final out = StringBuffer();
    // Six 40-bit chunks, each to five digits. Built by multiplying, never by
    // shifting: an int is 32 bits for shifts in a browser
    // (docs/test-phone-findings-2026-10.md), and 2^40 is well inside the
    // 53 bits a web int holds exactly.
    for (var chunk = 0; chunk < 6; chunk++) {
      var value = 0;
      for (var i = 0; i < 5; i++) {
        value = value * 256 + digest[chunk * 5 + i];
      }
      out.write((value % 100000).toString().padLeft(5, '0'));
    }
    return out.toString();
  }
}

/// The keys this account has accepted for each partner, in the key vault.
///
/// One entry per (account, partner): `chat_key_pins:<ownerId>:<partnerId>`,
/// a JSON list of fingerprints. Keyed by the owner so a second account on the
/// device starts with its own, and *not* cleared when the account changes or
/// signs out (`ChatKeyStore._forgetEverything` deletes other prefixes): like
/// the device id, a pin outlives a sign-out, so signing back in doesn't make
/// every partner a first contact again.
class ChatKeyPins {
  static const prefix = 'chat_key_pins:';

  final ChatKeyVault _vault;

  const ChatKeyPins(this._vault);

  static String entryFor(String ownerId, String otherPartyId) =>
      '$prefix$ownerId:$otherPartyId';

  /// Whether [publicKeys] holds a key not accepted for [otherPartyId].
  ///
  /// First contact (nothing pinned yet) pins [publicKeys] and answers false.
  /// A list that only lost keys answers false and leaves the pin alone: an
  /// evicted device that comes back with the same key is not a change.
  Future<bool> changed(
    String ownerId,
    String otherPartyId,
    Iterable<String> publicKeys,
  ) async {
    final current = {for (final key in publicKeys) ChatKeyFingerprint.of(key)};
    final entry = entryFor(ownerId, otherPartyId);
    final stored = await _vault.read(entry);
    if (stored == null) {
      if (current.isNotEmpty) await _write(entry, current);
      return false;
    }
    final pinned = _read(stored);
    return current.any((print) => !pinned.contains(print));
  }

  /// Accepts [publicKeys] as [otherPartyId]'s keys from now on.
  Future<void> accept(
    String ownerId,
    String otherPartyId,
    Iterable<String> publicKeys,
  ) => _write(entryFor(ownerId, otherPartyId), {
    for (final key in publicKeys) ChatKeyFingerprint.of(key),
  });

  Future<void> _write(String entry, Set<String> prints) =>
      _vault.write(entry, jsonEncode(prints.toList()..sort()));

  static Set<String> _read(String stored) {
    try {
      return {for (final p in jsonDecode(stored) as List) p as String};
    } catch (_) {
      // An unreadable pin trusts nothing, so the next send asks.
      return const {};
    }
  }
}
