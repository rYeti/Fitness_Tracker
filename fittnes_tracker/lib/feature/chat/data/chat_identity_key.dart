import 'dart:typed_data';

import 'package:webcrypto/webcrypto.dart';

// Where this device's chat private key is kept, by platform:
//
// * Mobile and desktop: the JWK in the keystore (`ChatKeyVault`), as always.
// * Web: a non-extractable `CryptoKey` in IndexedDB. `flutter_secure_storage`
//   on the web is `localStorage` encrypted with a key kept beside it, so a JWK
//   there could be read out by any script in the page or anyone with the
//   browser profile. A non-extractable key can be used by the page but never
//   read (docs/security-medium-findings.md, FF-SEC-009).
//
// Every implementation exports the same four functions over [ChatIdentityKey]:
//
//   Future<ChatIdentityKey?> loadIdentity(ChatKeyVault vault)
//   Future<(ChatIdentityKey, String publicJwk)> generateIdentity()
//   Future<void> storeIdentity(ChatKeyVault vault, ChatIdentityKey key)
//   Future<void> deleteIdentity(ChatKeyVault vault)
export 'chat_identity_key_jwk.dart'
    if (dart.library.io) 'chat_identity_key_jwk.dart'
    if (dart.library.js_interop) 'chat_identity_key_web.dart';

/// This device's chat private key, by what it can do rather than what it is:
/// the one operation the chat needs from it is an ECDH agreement with a peer.
abstract class ChatIdentityKey {
  /// The 256-bit ECDH shared secret with [peer].
  Future<Uint8List> deriveBits(EcdhPublicKey peer);
}
