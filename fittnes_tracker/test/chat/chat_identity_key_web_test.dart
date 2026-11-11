@TestOn('browser')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:webcrypto/webcrypto.dart';

import 'package:ForgeForm/feature/chat/data/chat_identity_key.dart';
import 'package:ForgeForm/feature/chat/data/chat_identity_key_web.dart' show WebIdentityKey;
import 'package:ForgeForm/feature/chat/data/chat_key_store.dart';
import 'package:ForgeForm/feature/chat/data/chat_key_vault.dart';

/// FF-SEC-009 (docs/security-medium-findings.md): in a browser the private key is a
/// non-extractable CryptoKey in IndexedDB, never a JWK in localStorage. A VM test can't
/// see this file at all; run with `flutter test -p chrome`.
class _MapVault implements ChatKeyVault {
  final entries = <String, String>{};
  @override
  Future<String?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, String value) async => entries[key] = value;
  @override
  Future<void> delete(String key) async => entries.remove(key);
  @override
  Future<void> deletePrefixed(String prefix) async =>
      entries.removeWhere((k, _) => k.startsWith(prefix));
}

void main() {
  setUp(() => deleteIdentity(_MapVault()));

  Future<EcdhPublicKey> publicOf(String jwk) => EcdhPublicKey.importJsonWebKey(
        jsonDecode(jwk) as Map<String, dynamic>, EllipticCurve.p256);

  test('a generated key agrees with a peer, survives a reload, and writes nothing to the vault',
      () async {
    final vault = _MapVault();
    final (key, publicJwk) = await generateIdentity();
    await storeIdentity(vault, key);
    final peer = await EcdhPrivateKey.generateKey(EllipticCurve.p256);

    final mine = await key.deriveBits(peer.publicKey);
    final theirs = await peer.privateKey.deriveBits(256, await publicOf(publicJwk));
    final reloaded = await (await loadIdentity(vault))!.deriveBits(peer.publicKey);

    expect(mine, theirs);
    expect(reloaded, theirs);
    expect(vault.entries, isEmpty);
  });

  test('the stored key cannot be exported', () async {
    final (key, _) = await generateIdentity();
    await storeIdentity(_MapVault(), key);
    final stored = (await loadIdentity(_MapVault()))! as WebIdentityKey;

    expect(stored.extractable, isFalse);
  });

  test('a JWK kept by an older build moves into IndexedDB as the same key', () async {
    // Same identity, so the history this browser could read stays readable.
    final legacy = await EcdhPrivateKey.generateKey(EllipticCurve.p256);
    final vault = _MapVault()
      ..entries[ChatKeyStore.identityKeyEntry] =
          jsonEncode(await legacy.privateKey.exportJsonWebKey());
    final peer = await EcdhPrivateKey.generateKey(EllipticCurve.p256);

    final moved = (await loadIdentity(vault))!;

    expect(vault.entries.containsKey(ChatKeyStore.identityKeyEntry), isFalse);
    expect(await moved.deriveBits(peer.publicKey),
        await legacy.privateKey.deriveBits(256, peer.publicKey));
    expect(await loadIdentity(_MapVault()), isNotNull); // now found without the JWK
  });

  test('deleting removes it from IndexedDB too', () async {
    final (key, _) = await generateIdentity();
    await storeIdentity(_MapVault(), key);

    await deleteIdentity(_MapVault());

    expect(await loadIdentity(_MapVault()), isNull);
  });
}
