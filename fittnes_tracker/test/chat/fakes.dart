import 'dart:async';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:signalr_hub/signalr_client.dart'
    show
        AccessTokenFactory,
        ClosedCallback,
        HubConnection,
        MethodInvocationFunc,
        ReconnectedCallback,
        ReconnectingCallback;

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/feature/chat/data/attachment_store.dart';
import 'package:ForgeForm/feature/chat/data/chat_api.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_sender.dart';
import 'package:ForgeForm/feature/chat/data/chat_key_api.dart';
import 'package:ForgeForm/feature/chat/data/chat_key_vault.dart';
import 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart';
import 'package:ForgeForm/feature/chat/data/voice_recorder.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_crypto.dart';
import 'package:ForgeForm/feature/chat/domain/chat_crypto.dart';
import 'package:ForgeForm/feature/chat/domain/chat_key_continuity.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_capabilities.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_message.dart';

/// A real [AppDatabase] on an in-memory Sqlite file.
///
/// The outbox is the part of chat most worth testing directly (roadmap §1), and
/// it only behaves like itself against a real Drift executor — a hand-written
/// fake DAO would let the tests agree with themselves about ordering and
/// filtering rather than checking what Drift actually does.
AppDatabase newTestDatabase() => AppDatabase.test(NativeDatabase.memory());

/// Stands in for the SignalR connection.
///
/// Everything hard about chat happens in states a real socket won't reproduce on
/// demand: a send that never resolves, a send that throws, a reconnect firing at
/// an exact moment, the same message arriving twice. This fake makes each of
/// those a single line in a test, which is the whole reason [ChatSignalRClient]
/// is an interface rather than a concrete class.
class FakeChatSignalRClient implements ChatSignalRClient {
  final _incoming = StreamController<ChatMessage>.broadcast();
  final _reconnected = StreamController<void>.broadcast();
  final _status = StreamController<ChatConnectionStatus>.broadcast();
  final _joined = StreamController<List<String>>.broadcast();

  /// Every `send` in call order — the assertion target for replay ordering and
  /// for "the retry reused the original messageId".
  ///
  /// Records the envelope as well as the body, so a test can assert that the
  /// wire carried ciphertext and that a replay did not reuse an IV.
  final List<
    ({
      String otherPartyId,
      String messageId,
      String body,
      String? iv,
      int encryptionVersion,
      List<String>? attachmentIds,
    })
  >
  sent = [];

  /// Group membership calls, so a test can assert the previous client's group is
  /// left before the next is joined.
  final List<String> joined = [];
  final List<String> left = [];

  bool connected = false;

  /// When set, `send` throws this instead of acking. Simulates "no ack" — which
  /// from the client's side is indistinguishable from "the server never got it".
  Object? throwOnSend;

  /// When non-null, `send` waits on this before completing, so a test can hold a
  /// message in flight and act while it is still pending.
  Completer<void>? holdSend;

  /// Fails only the first [failFirstNSends] calls, then acks. Models a bounded
  /// outage rather than a permanent one.
  int failFirstNSends = 0;

  /// When set, `joinGroup` throws this.
  ///
  /// Joining is the first network call a thread makes and the one most likely to
  /// fail in practice — the socket may still be opening, or the hub may reject
  /// the pair outright — but nothing exercised that path, so a bug that pinned
  /// the screen in its loading state forever went unnoticed.
  Object? throwOnJoin;

  @override
  Future<void> connect() async {
    connected = true;
    _status.add(ChatConnectionStatus.connected);
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    _status.add(ChatConnectionStatus.disconnected);
  }

  @override
  Future<void> joinGroup(String otherPartyId) async {
    if (throwOnJoin != null) throw throwOnJoin!;
    joined.add(otherPartyId);
  }

  @override
  Future<void> leaveGroup(String otherPartyId) async => left.add(otherPartyId);

  /// What ChatRepository hands over to run after a reconnect, before the
  /// groups are joined again: the outbox replay.
  Future<void> Function()? _beforeRejoining;

  @override
  void beforeRejoining(Future<void> Function() work) =>
      _beforeRejoining = work;

  @override
  Future<ChatMessage> send({
    required String otherPartyId,
    required String messageId,
    required String body,
    required String? iv,
    required int encryptionVersion,
    List<String>? attachmentIds,
  }) async {
    sent.add((
      otherPartyId: otherPartyId,
      messageId: messageId,
      body: body,
      iv: iv,
      encryptionVersion: encryptionVersion,
      attachmentIds: attachmentIds,
    ));

    if (holdSend != null) await holdSend!.future;

    if (failFirstNSends > 0) {
      failFirstNSends--;
      throw StateError('connection lost');
    }
    if (throwOnSend != null) throw throwOnSend!;

    // Acks with what the server would have stored, envelope included. Returning
    // the plaintext here would hide the bug this whole layer exists to prevent:
    // a repository that builds its bubble from `ack.body` rather than from the
    // plaintext it already holds puts base64 on screen.
    return ack(
      messageId: messageId,
      otherPartyId: otherPartyId,
      body: body,
      iv: iv,
      encryptionVersion: encryptionVersion,
    );
  }

  @override
  Stream<ChatMessage> get incomingMessages => _incoming.stream;

  @override
  Stream<void> get onReconnected => _reconnected.stream;

  @override
  Stream<ChatConnectionStatus> get connectionStatus => _status.stream;

  @override
  Stream<List<String>> get conversationsJoined => _joined.stream;

  // ── Test controls ─────────────────────────────────────────────────────────

  /// Says these conversations' groups were just joined, as the real
  /// transport does once `JoinConversations` answers. Not fired by
  /// [joinGroup], so a test that doesn't ask for a catch-up read gets none.
  void fireJoined(List<String> otherPartyIds) => _joined.add(otherPartyIds);

  /// Fires the reconnect: the signal, and the outbox replay the real
  /// transport runs before it joins the groups again (roadmap §4).
  void fireReconnected() {
    _reconnected.add(null);
    unawaited(_beforeRejoining?.call());
  }

  void emitStatus(ChatConnectionStatus status) => _status.add(status);

  /// Delivers a message as the hub's `ReceiveMessage` broadcast would.
  void emitIncoming(ChatMessage message) => _incoming.add(message);

  Future<void> dispose() async {
    await _incoming.close();
    await _reconnected.close();
    await _status.close();
    await _joined.close();
  }

  /// Builds the DTO the hub returns/broadcasts. `senderId` defaults to the
  /// trainer, i.e. "mine" from the console's point of view.
  ChatMessage ack({
    required String messageId,
    required String otherPartyId,
    required String body,
    String? senderId,
    DateTime? sentAt,
    String? iv,
    int encryptionVersion = 0,
  }) {
    return ChatMessage(
      id: messageId,
      body: body,
      iv: iv,
      encryptionVersion: encryptionVersion,
      sentAt: sentAt ?? DateTime.now().toUtc(),
      senderId: senderId ?? trainerId,
      trainerId: trainerId,
      clientId: otherPartyId,
    );
  }

  /// Fixed id standing in for the signed-in trainer.
  static const trainerId = '11111111-1111-1111-1111-111111111111';
}

/// Serves canned history and conversation payloads without a network.
class FakeChatApi implements ChatApi {
  /// Raw history JSON per otherPartyId, in the shape `ChatMessageDto` serialises to.
  final Map<String, List<Map<String, dynamic>>> history;
  final List<Map<String, dynamic>> conversations;

  /// Set to make the matching call throw, for error-state tests.
  final bool throwOnHistory;
  final bool throwOnConversations;

  /// Fails the first N conversation fetches, then succeeds — so a test can check
  /// that a retry actually clears the error rather than only that it re-runs.
  int failConversationsTimes = 0;

  /// Completes only when a test says so, to hold a screen in its loading state.
  final Completer<void>? gate;

  /// Records `markRead` calls so a test can assert the endpoint was hit once.
  final List<String> markedRead = [];

  /// Every history read, in order, with the page size it asked for.
  final List<({String otherPartyId, int range})> historyReads = [];

  /// How many times the conversation list was read.
  int conversationReads = 0;

  /// Fails the next N history reads, then answers.
  int failHistoryTimes = 0;

  /// Holds history reads, and only them, until it completes.
  Completer<void>? historyGate;

  FakeChatApi({
    this.history = const {},
    this.conversations = const [],
    this.throwOnHistory = false,
    this.throwOnConversations = false,
    this.gate,
  });

  @override
  Future<List<Map<String, dynamic>>> fetchHistory(
    String otherPartyId, {
    int range = 50,
  }) async {
    historyReads.add((otherPartyId: otherPartyId, range: range));
    if (gate != null) await gate!.future;
    if (historyGate != null) await historyGate!.future;
    if (failHistoryTimes > 0) {
      failHistoryTimes--;
      throw Exception('boom');
    }
    if (throwOnHistory) throw Exception('boom');
    // The newest [range], oldest first, as the endpoint answers. The route
    // takes a GUID, so the id's case doesn't matter to it.
    final thread =
        history[otherPartyId] ?? history[otherPartyId.toLowerCase()] ?? const [];
    return thread.sublist(thread.length > range ? thread.length - range : 0);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchConversations() async {
    conversationReads++;
    if (gate != null) await gate!.future;
    if (failConversationsTimes > 0) {
      failConversationsTimes--;
      throw Exception('boom');
    }
    if (throwOnConversations) throw Exception('boom');
    return conversations;
  }

  @override
  Future<void> markRead(String otherPartyId) async =>
      markedRead.add(otherPartyId);

  @override
  Future<String?> fetchHubTicket() async => null;
}

/// One server-side message in the JSON shape `ChatMessageDto` serialises to.
///
/// Guids and DateTimes cross the wire as strings and `MediaType` as an int (the
/// API configures no `JsonStringEnumConverter`), so the fixtures use those types
/// rather than Dart-native ones — otherwise the tests would exercise a parser
/// that never sees real input.
/// One history row as `ChatMessageDto` serialises it.
///
/// Defaults to encryption version 0 — a legacy plaintext row — so a test that
/// does not care about encryption reads exactly as it did before there was any.
/// Pass [encryptionVersion] and [iv] to write a row the way a current client
/// would.
Map<String, dynamic> messageJson({
  required String id,
  required String body,
  required String senderId,
  required String clientId,
  String trainerId = FakeChatSignalRClient.trainerId,
  DateTime? sentAt,
  String? iv,
  int encryptionVersion = 0,
}) {
  return {
    'id': id,
    'body': body,
    'iv': iv,
    'encryptionVersion': encryptionVersion,
    'sentAt': (sentAt ?? DateTime.now().toUtc()).toIso8601String(),
    'senderId': senderId,
    'trainerId': trainerId,
    'clientId': clientId,
    'mediaType': null,
    'url': null,
    'thumbnailUrl': null,
  };
}

/// Writes an outbox row directly, for tests that need a pre-existing unsent
/// message (e.g. "a pending message from a previous launch is replayed").
Future<void> seedOutboxRow(
  AppDatabase db, {
  required String messageId,
  required String otherPartyId,
  required String body,
  required DateTime createdAt,
  ChatMessageStatus status = ChatMessageStatus.pending,
}) {
  return db.chatoutboxDao.insertMessagePending(
    ChatOutBoxTableCompanion.insert(
      messageId: messageId,
      otherPartyId: otherPartyId,
      body: body,
      createdAt: createdAt,
      chatMessageStatus: Value(status.index),
    ),
  );
}

/// Stands in for the encryption boundary.
///
/// Reversible and inspectable rather than real: the point of most chat tests is
/// the outbox, the dedup and the replay, and running actual key derivation
/// through them would slow every one of them down to prove something
/// `chat_crypto_test.dart` already proves.
///
/// The transform is deliberately *not* the identity. A repository that forgot to
/// encrypt, or that rendered `ack.body` instead of the plaintext it was holding,
/// passes an identity-transform test and ships base64 to a user.
class FakeChatCrypto implements ChatCrypto {
  static const _marker = 'enc:';

  /// The ciphertext this fake produces for [plaintext].
  ///
  /// Tests assert against this rather than against a literal, so the marker is
  /// stated in one place — and so an assertion reads as "the wire carried the
  /// encrypted form" rather than as an unexplained string prefix.
  static String sealed(String plaintext) => '$_marker$plaintext';

  /// Peers whose messages cannot be decrypted, whichever direction they go.
  /// Models the peer having reinstalled since this device cached their key.
  final Set<String> undecryptablePeers = {};

  /// Peers with no published key at all, so `encrypt` throws as the real one
  /// does rather than silently sending something unreadable.
  final Set<String> keylessPeers = {};

  /// Every peer passed to [forget], in call order.
  final List<String> forgotten = [];

  /// Peers whose key changed and hasn't been accepted: `encrypt` refuses
  /// them as the real one does, until [acceptPeerKey].
  final Set<String> changedKeyPeers = {};

  /// Every peer passed to [acceptPeerKey], in call order.
  final List<String> accepted = [];

  /// Bumped per call so two encryptions of the same text differ, the way a fresh
  /// IV makes them differ for real.
  int _ivCounter = 0;

  @override
  Future<EncryptedBody> encrypt({
    required String otherPartyId,
    required String plaintext,
  }) async {
    if (keylessPeers.contains(otherPartyId)) {
      throw StateError('$otherPartyId has no published chat key.');
    }
    if (changedKeyPeers.contains(otherPartyId)) {
      throw ChatKeyChangedException(otherPartyId);
    }
    return EncryptedBody(
      ciphertext: '$_marker$plaintext',
      iv: 'iv-${_ivCounter++}',
      version: ChatEncryption.ecdhP256AesGcm,
    );
  }

  @override
  Future<String?> decrypt({
    required String otherPartyId,
    required String? ciphertext,
    required String? iv,
    required int version,
  }) async {
    if (ciphertext == null) return null;
    if (version == ChatEncryption.none) return ciphertext;
    if (undecryptablePeers.contains(otherPartyId)) return null;
    if (!ciphertext.startsWith(_marker)) return null;
    return ciphertext.substring(_marker.length);
  }

  @override
  Future<void> forget(String otherPartyId) async {
    forgotten.add(otherPartyId);
    undecryptablePeers.remove(otherPartyId);
  }

  @override
  Future<bool> peerKeyChanged(String otherPartyId) async =>
      changedKeyPeers.contains(otherPartyId);

  @override
  Future<void> acceptPeerKey(String otherPartyId) async {
    accepted.add(otherPartyId);
    changedKeyPeers.remove(otherPartyId);
  }

  @override
  Future<String?> securityCode(String otherPartyId) async =>
      keylessPeers.contains(otherPartyId) ? null : '1' * 60;
}

/// Stands in for the raw AES-256-GCM primitive [WebCryptoAttachmentCrypto]
/// wraps.
///
/// Deliberately *not* the identity transform, for the same reason
/// [FakeChatCrypto] isn't: an [AttachmentCrypto] fake that returns its input
/// unchanged makes ciphertext and plaintext indistinguishable, and a bug that
/// renders one where the other belongs passes every assertion.
class FakeAttachmentCrypto implements AttachmentCrypto {
  static const _xorByte = 0x5A;
  int sealCount = 0;

  /// When set, [open] returns null regardless of input — models a GCM tag
  /// that fails to verify.
  bool failOpen = false;

  static Uint8List _xor(Uint8List bytes) =>
      Uint8List.fromList([for (final b in bytes) b ^ _xorByte]);

  @override
  Future<SealedAttachment> seal(Uint8List plaintext) async {
    sealCount++;
    final key = Uint8List.fromList(List.filled(32, sealCount));
    final iv = Uint8List.fromList(List.filled(12, sealCount));
    return SealedAttachment(ciphertext: _xor(plaintext), key: key, iv: iv);
  }

  @override
  Future<Uint8List?> open(
    Uint8List ciphertext, {
    required Uint8List key,
    required Uint8List iv,
  }) async {
    if (failOpen) return null;
    return _xor(ciphertext);
  }
}

/// Stands in for [ChatAttachmentSender] — the mint/upload/PUT triangle — with
/// everything held in memory. `uploadCount` is the assertion target for "a
/// replay does not re-upload": [ChatRepository.replayPending] re-encrypts the
/// message envelope on every attempt, but the sealed attachment itself is
/// only ever supposed to reach this fake's `upload` once.
class FakeChatAttachmentSender implements ChatAttachmentSender {
  int sealCount = 0;
  int uploadCount = 0;

  /// Every attachment id this fake has accepted a PUT for, mapped to the
  /// bytes it received.
  final Map<String, Uint8List> uploaded = {};

  /// A fake filesystem — local path to bytes, so [readSealedBytes] and
  /// [deleteSealedBytes] behave like the real disk-backed implementation
  /// without touching one.
  final Map<String, Uint8List> localFiles = {};

  /// When set, the next [upload] call throws this instead of succeeding.
  Object? throwOnUpload;

  /// What [upload] reports to its `onProgress` before it succeeds or throws,
  /// as `(sent, total)` pairs — a stand-in for the transfer's send progress.
  List<(int, int)> progressToReport = const [];

  /// What [capabilities] reports. Enabled by default so the existing send
  /// tests keep exercising the attachment path — a test that wants the
  /// disabled case sets this to [ChatAttachmentCapabilities.disabled].
  ChatAttachmentCapabilities reportedCapabilities =
      const ChatAttachmentCapabilities(
        enabled: true,
        maxImageBytes: 8 * 1024 * 1024,
        maxVideoBytes: 16 * 1024 * 1024,
        retentionDays: 45,
      );

  int capabilitiesCount = 0;

  @override
  Future<ChatAttachmentCapabilities> capabilities() async {
    capabilitiesCount++;
    return reportedCapabilities;
  }

  static const _xorByte = 0x5A;
  static Uint8List _xor(Uint8List bytes) =>
      Uint8List.fromList([for (final b in bytes) b ^ _xorByte]);

  @override
  Future<SealedAttachmentResult> seal({
    required Uint8List plaintext,
    required MediaType kind,
    required String mime,
    required String name,
    int? width,
    int? height,
    String? avgColor,
    int? durationSeconds,
    ChatAttachmentThumbRef? thumb,
  }) async {
    sealCount++;
    final id = 'fake-attachment-$sealCount';
    final ciphertext = _xor(plaintext);
    final ref = ChatAttachmentRef(
      id: id,
      kind: kind,
      mime: mime,
      name: name,
      size: plaintext.length,
      key: 'fake-key-$id',
      iv: 'fake-iv-$id',
      sha256: 'fake-sha-$id',
      width: width,
      height: height,
      avgColor: avgColor,
      durationSeconds: durationSeconds,
      thumb: thumb,
    );
    final localPath = 'fake:///$id';
    localFiles[localPath] = ciphertext;
    return SealedAttachmentResult(
      ref: ref,
      ciphertext: ciphertext,
      localPath: localPath,
    );
  }

  @override
  Future<void> upload({
    required String otherPartyId,
    required ChatAttachmentRef ref,
    required Uint8List ciphertext,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploadCount++;
    for (final (sent, total) in progressToReport) {
      onProgress?.call(sent, total);
    }
    if (throwOnUpload != null) {
      final error = throwOnUpload!;
      throwOnUpload = null;
      throw error;
    }
    uploaded[ref.id] = ciphertext;
  }

  @override
  Future<Uint8List?> readSealedBytes(String localPath) async =>
      localFiles[localPath];

  @override
  Future<void> deleteSealedBytes(String localPath) async =>
      localFiles.remove(localPath);
}

/// A [ChatKeyVault] backed by a plain map, so key-lifecycle tests do not need a
/// platform channel.
class InMemoryChatKeyVault implements ChatKeyVault {
  final Map<String, String> entries = {};

  @override
  Future<String?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String value) async => entries[key] = value;

  @override
  Future<void> delete(String key) async => entries.remove(key);

  @override
  Future<void> deletePrefixed(String prefix) async =>
      entries.removeWhere((key, _) => key.startsWith(prefix));
}

/// Stands in for `api/chat/keys`.
///
/// Holds one directory of published keys shaped exactly like the real
/// per-device table — userId -> deviceId -> publicKeyJwk — so two
/// [ChatKeyStore]s sharing an instance behave like two devices talking to the
/// same server, and so does a *third* store sharing it under the same userId,
/// which is what makes two devices of one account visible to each other.
class FakeChatKeyApi implements ChatKeyApi {
  /// Who this store's owner is, as the real `GET keys/me` would report.
  final String userId;

  /// The shared "server". Pass the same map to two instances to have them
  /// see each other's publishes, whether those publishes are under the same
  /// userId (two devices of one account) or different ones (two accounts).
  final Map<String, Map<String, String>> published;

  /// Every publish in call order, as (deviceId, publicKeyJwk) — so a test can
  /// assert a specific device's key was replaced rather than merely that
  /// *something* was written.
  final List<({String deviceId, String publicKeyJwk})> publishes = [];

  int fetchMeCalls = 0;
  int fetchPeerCalls = 0;

  FakeChatKeyApi({
    required this.userId,
    Map<String, Map<String, String>>? published,
  }) : published = published ?? {};

  @override
  Future<ChatKeyResponse> fetchMe() async {
    fetchMeCalls++;
    return _responseFor(userId);
  }

  @override
  Future<String> publish(String publicKeyJwk, {required String deviceId}) async {
    publishes.add((deviceId: deviceId, publicKeyJwk: publicKeyJwk));
    final devices = published.putIfAbsent(userId, () => {});
    // Removed then re-inserted so it lands at the end — a plain overwrite
    // would leave it wherever it was first inserted, and "the last entry is
    // the most-recently-seen device" (what `_responseFor` reports as
    // `publicKeyJwk`, mirroring the real repository's `LastSeenAt` ordering)
    // depends on that.
    devices.remove(deviceId);
    devices[deviceId] = publicKeyJwk;
    return userId;
  }

  @override
  Future<ChatKeyResponse?> fetchPeer(String otherPartyId) async {
    fetchPeerCalls++;
    final devices = published[otherPartyId];
    if (devices == null || devices.isEmpty) return null;
    return _responseFor(otherPartyId);
  }

  ChatKeyResponse _responseFor(String user) {
    final devices = published[user] ?? const {};
    return ChatKeyResponse(
      userId: user,
      publicKeyJwk: devices.isEmpty ? null : devices.values.last,
      devices: [
        for (final entry in devices.entries)
          ChatKeyDevice(deviceId: entry.key, publicKeyJwk: entry.value),
      ],
    );
  }
}

/// Stands in for [VoiceRecorder] — records nothing real, so composer tests
/// never touch a microphone or a platform channel.
class FakeVoiceRecorder implements VoiceRecorder {
  /// When false, [start] reports permission denied, like a real device whose
  /// user refused the mic prompt.
  bool permissionGranted = true;

  /// Fed to the [VoiceRecording] a subsequent [stop] returns.
  int nextDurationSeconds = 3;

  bool _recording = false;
  int stopCalls = 0;
  int cancelCalls = 0;

  @override
  bool get isRecording => _recording;

  @override
  int get elapsedSeconds => _recording ? nextDurationSeconds : 0;

  @override
  Future<bool> start() async {
    if (!permissionGranted) return false;
    _recording = true;
    return true;
  }

  @override
  Future<VoiceRecording?> stop() async {
    stopCalls++;
    if (!_recording) return null;
    _recording = false;
    if (nextDurationSeconds < 1) return null;
    return VoiceRecording(
      path: 'fake:///voice-note.m4a',
      durationSeconds: nextDurationSeconds,
    );
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    _recording = false;
  }

  @override
  Future<void> dispose() async {}
}

/// A [AttachmentStore] backed by an in-memory map instead of real files —
/// the seam that lets a test drive `ChatAttachmentProvider.fetch` straight
/// to `AttachmentPhase.stored` with real bytes and zero network, by having
/// `read` hit "already stored on this device" on the very first call. See
/// docs/chat-attachments.md §17.
class FakeAttachmentStore implements AttachmentStore {
  final Map<String, Uint8List> _bytes;

  FakeAttachmentStore(Map<String, Uint8List> bytes)
    : _bytes = Map.of(bytes);

  @override
  Future<Uint8List?> read(String id) async => _bytes[id];

  @override
  Future<void> write({
    required String id,
    required String messageId,
    required String threadId,
    required MediaType kind,
    required Uint8List bytes,
  }) async {
    _bytes[id] = bytes;
  }

  @override
  Future<List<StoredAttachmentInfo>> listForThread(String threadId) async =>
      const [];

  @override
  Future<List<StoredAttachmentInfo>> listAll() async => const [];

  @override
  Future<void> remove(String id) async {
    _bytes.remove(id);
  }

  @override
  Future<void> clearAll() async {
    _bytes.clear();
  }
}

/// Stands in for one `HubConnection` under `SignalRHubChatClient`: a test can
/// say "SignalR reconnected" or "SignalR gave up" in one line, and hold or
/// fail a hub call.
///
/// Below [FakeChatSignalRClient], which replaces the whole transport: this
/// one keeps the real transport and replaces only the socket, for tests of
/// what the transport itself does on a connect — which groups it joins, and
/// when it says so.
class FakeHubConnection implements HubConnection {
  FakeHubConnection(this._server, {this.startError});

  final FakeHubServer _server;
  final Object? startError;

  /// Every hub call, in order, with its arguments: `JoinTrainerGroup`,
  /// `JoinConversations([client-1, client-2])`.
  final invoked = <String>[];
  bool stopped = false;

  final _closed = <ClosedCallback>[];
  final _reconnecting = <ReconnectingCallback>[];
  final _reconnected = <ReconnectedCallback>[];

  @override
  Future<void> start() async {
    if (startError != null) throw startError!;
  }

  @override
  Future<void> stop() async {
    stopped = true;
    for (final callback in _closed) {
      callback();
    }
  }

  @override
  Future<Object?> invoke(String methodName, {List<Object?>? args}) async {
    // The real connection refuses to send while it reconnects.
    if (_reconnectingNow) {
      throw Exception('Cannot send while the connection is reconnecting');
    }
    invoked.add(
      args == null || args.isEmpty ? methodName : '$methodName(${args.join(', ')})',
    );
    await _server.hold[methodName]?.future;
    final failures = _server.failNext[methodName] ?? 0;
    if (failures > 0) {
      _server.failNext[methodName] = failures - 1;
      throw Exception('$methodName failed on the server');
    }
    return switch (methodName) {
      // A refusal is an answer, not a failure: the ids with no Active
      // relationship, in lower case, the way the server writes a GUID.
      'JoinConversations' => [
        for (final id in args!.first! as List)
          if (_server.refuse.contains('$id'.toLowerCase()))
            '$id'.toLowerCase(),
      ],
      // The stored message, as the hub acks it.
      'SendMessageV2' => {
        'id': args![2],
        'body': args[1],
        'iv': args[3],
        'encryptionVersion': args[4],
        'sentAt': DateTime.now().toUtc().toIso8601String(),
        'senderId': FakeChatSignalRClient.trainerId,
        'trainerId': FakeChatSignalRClient.trainerId,
        'clientId': args[0],
      },
      _ => null,
    };
  }

  @override
  void on(String methodName, MethodInvocationFunc newMethod) {}

  @override
  void onclose(ClosedCallback callback) => _closed.add(callback);

  @override
  void onreconnecting(ReconnectingCallback callback) =>
      _reconnecting.add(callback);

  @override
  void onreconnected(ReconnectedCallback callback) =>
      _reconnected.add(callback);

  /// SignalR's own reconnect, which gives the connection a new id.
  void reconnect() {
    startReconnecting();
    finishReconnecting();
  }

  bool _reconnectingNow = false;

  /// The connection dropped and SignalR is trying again: a hub call throws
  /// until [finishReconnecting].
  void startReconnecting() {
    _reconnectingNow = true;
    for (final callback in _reconnecting) {
      callback();
    }
  }

  void finishReconnecting() {
    _reconnectingNow = false;
    for (final callback in _reconnected) {
      callback(connectionId: 'a-new-id');
    }
  }

  /// SignalR's automatic reconnect ran out of attempts and closed.
  void giveUp() {
    for (final callback in _closed) {
      callback(error: Exception('reconnect gave up'));
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Builds the [FakeHubConnection]s a `SignalRHubChatClient` asks for, and
/// fails or holds what a test tells it to.
class FakeHubServer {
  final hubs = <FakeHubConnection>[];

  /// Fails the next this many starts.
  int failNextStarts = 0;

  /// Fails the next this many calls of a hub method, on any connection: a
  /// passing failure, which the hub reports by throwing.
  final failNext = <String, int>{};

  /// Conversations `JoinConversations` refuses, in lower case: the pair has
  /// no Active relationship. Answered as data, not thrown.
  final refuse = <String>{};

  /// Holds every call of a hub method until its completer completes.
  final hold = <String, Completer<void>>{};

  HubConnection build(String url, AccessTokenFactory accessToken) {
    final fail = failNextStarts > 0;
    if (fail) failNextStarts--;
    final hub = FakeHubConnection(
      this,
      startError: fail ? Exception('no route') : null,
    );
    hubs.add(hub);
    return hub;
  }
}
