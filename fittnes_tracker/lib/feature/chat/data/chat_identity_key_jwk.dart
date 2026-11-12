import 'dart:convert';
import 'dart:typed_data';

import 'package:webcrypto/webcrypto.dart';

import 'package:ForgeForm/feature/chat/data/chat_identity_key.dart' show ChatIdentityKey;
import 'package:ForgeForm/feature/chat/data/chat_key_store.dart' show ChatKeyStore;
import 'package:ForgeForm/feature/chat/data/chat_key_vault.dart';

/// The private key as a JWK in the platform keystore: everywhere but the web.
class JwkIdentityKey implements ChatIdentityKey {
  JwkIdentityKey(this._key, this._jwk);

  final EcdhPrivateKey _key;
  final String _jwk;

  @override
  Future<Uint8List> deriveBits(EcdhPublicKey peer) => _key.deriveBits(256, peer);
}

Future<ChatIdentityKey?> loadIdentity(ChatKeyVault vault) async {
  final jwk = await vault.read(ChatKeyStore.identityKeyEntry);
  if (jwk == null) return null;
  final key = await EcdhPrivateKey.importJsonWebKey(
    jsonDecode(jwk) as Map<String, dynamic>,
    EllipticCurve.p256,
  );
  return JwkIdentityKey(key, jwk);
}

Future<(ChatIdentityKey, String)> generateIdentity() async {
  final pair = await EcdhPrivateKey.generateKey(EllipticCurve.p256);
  final privateJwk = jsonEncode(await pair.privateKey.exportJsonWebKey());
  final publicJwk = jsonEncode(await pair.publicKey.exportJsonWebKey());
  return (JwkIdentityKey(pair.privateKey, privateJwk), publicJwk);
}

Future<void> storeIdentity(ChatKeyVault vault, ChatIdentityKey key) =>
    vault.write(ChatKeyStore.identityKeyEntry, (key as JwkIdentityKey)._jwk);

Future<void> deleteIdentity(ChatKeyVault vault) =>
    vault.delete(ChatKeyStore.identityKeyEntry);
