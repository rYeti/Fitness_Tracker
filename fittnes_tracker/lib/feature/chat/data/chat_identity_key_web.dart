import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'package:webcrypto/webcrypto.dart';

import 'package:ForgeForm/feature/chat/data/chat_identity_key.dart' show ChatIdentityKey;
import 'package:ForgeForm/feature/chat/data/chat_key_store.dart' show ChatKeyStore;
import 'package:ForgeForm/feature/chat/data/chat_key_vault.dart';

/// The private key as a non-extractable `CryptoKey`, kept in IndexedDB (which
/// stores the key object itself; the browser holds the key material and never
/// hands it back to script). Made with `crypto.subtle` directly because the
/// `webcrypto` package's keys are always extractable and keep their `CryptoKey`
/// to themselves.
class WebIdentityKey implements ChatIdentityKey {
  WebIdentityKey(this._key);

  final web.CryptoKey _key;

  /// Always false for a key this file made or moved; what its test checks.
  bool get extractable => _key.extractable;

  @override
  Future<Uint8List> deriveBits(EcdhPublicKey peer) async {
    // The peer key is public, so passing it through its JWK costs nothing secret.
    final peerKey = await _subtle
        .importKey('jwk', (await peer.exportJsonWebKey()).jsify()! as web.JsonWebKey,
            _ecdh, true, <JSString>[].toJS)
        .toDart;
    final bits = await _subtle
        .deriveBits(_params({'name': 'ECDH'})..setProperty('public'.toJS, peerKey), _key, 256)
        .toDart;
    return bits.toDart.asUint8List();
  }
}

web.SubtleCrypto get _subtle => web.window.crypto.subtle;

// Plain objects: the pinned `package:web` has no typed WebCrypto dictionaries.
JSObject _params(Map<String, String> fields) => fields.jsify()! as JSObject;

final _ecdh = _params({'name': 'ECDH', 'namedCurve': 'P-256'});

const _database = 'forgeform_chat';
const _store = 'keys';
const _identity = 'identity';

Future<ChatIdentityKey?> loadIdentity(ChatKeyVault vault) async {
  final held = await _request<JSAny?>((s) => s.get(_identity.toJS), 'readonly');
  if (held != null) return WebIdentityKey(held as web.CryptoKey);

  // A browser that kept the JWK before this change: the same key, moved into
  // IndexedDB as non-extractable, so its identity and its history survive.
  final jwk = await vault.read(ChatKeyStore.identityKeyEntry);
  if (jwk == null) return null;
  final key = await _subtle
      .importKey('jwk', (jsonDecode(jwk) as Map<String, dynamic>).jsify()! as web.JsonWebKey,
          _ecdh, false, ['deriveBits'.toJS].toJS)
      .toDart;
  final identity = WebIdentityKey(key);
  await storeIdentity(vault, identity);
  await vault.delete(ChatKeyStore.identityKeyEntry);
  return identity;
}

Future<(ChatIdentityKey, String)> generateIdentity() async {
  final pair = await _subtle.generateKey(_ecdh, false, ['deriveBits'.toJS].toJS).toDart as JSObject;
  final privateKey = pair.getProperty<web.CryptoKey>('privateKey'.toJS);
  // The public half is always extractable, and the server and every peer need it.
  final publicJwk = await _subtle.exportKey('jwk', pair.getProperty<web.CryptoKey>('publicKey'.toJS)).toDart;
  return (WebIdentityKey(privateKey), jsonEncode(publicJwk.dartify()));
}

Future<void> storeIdentity(ChatKeyVault vault, ChatIdentityKey key) =>
    _request((s) => s.put((key as WebIdentityKey)._key, _identity.toJS), 'readwrite');

Future<void> deleteIdentity(ChatKeyVault vault) async {
  await _request((s) => s.delete(_identity.toJS), 'readwrite');
  await vault.delete(ChatKeyStore.identityKeyEntry);
}

/// One request against the key store, opening the database (and creating the
/// store on first use) each time; it is touched once per app start.
Future<T> _request<T extends JSAny?>(
  web.IDBRequest Function(web.IDBObjectStore store) run,
  String mode,
) async {
  final open = web.window.indexedDB.open(_database, 1);
  open.onupgradeneeded = ((web.Event _) {
    (open.result as web.IDBDatabase).createObjectStore(_store);
  }).toJS;
  final db = await _complete<web.IDBDatabase>(open);
  try {
    final store = db.transaction(_store.toJS, mode).objectStore(_store);
    return await _complete<T>(run(store));
  } finally {
    db.close();
  }
}

Future<T> _complete<T extends JSAny?>(web.IDBRequest request) {
  final done = Completer<T>();
  request.onsuccess = ((web.Event _) => done.complete(request.result as T)).toJS;
  request.onerror = ((web.Event _) =>
          done.completeError(StateError('IndexedDB: ${request.error?.message}')))
      .toJS;
  return done.future;
}
