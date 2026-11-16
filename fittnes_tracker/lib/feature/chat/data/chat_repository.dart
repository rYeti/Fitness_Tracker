import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:uuid/uuid.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/feature/chat/data/chat_api.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_sender.dart';
import 'package:ForgeForm/feature/chat/data/upload_progress.dart';
import 'package:ForgeForm/feature/chat/data/chat_key_store.dart';
import 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart';
import 'package:ForgeForm/feature/chat/data/signalr_hub_chat_client.dart';
import 'package:ForgeForm/feature/chat/data/webcrypto_chat_crypto.dart';
import 'package:ForgeForm/feature/chat/domain/chat_body_codec.dart';
import 'package:ForgeForm/feature/chat/domain/chat_crypto.dart';
import 'package:ForgeForm/feature/chat/domain/chat_key_continuity.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_capabilities.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_message.dart';
import 'package:ForgeForm/feature/chat/domain/models/conversation_summary.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';

/// The glue layer — owns the outbox DAO and the SignalR client, mediates
/// between them. This is where the reconnect/replay logic lives (see
/// chat-flutter-roadmap.md §4 and its §4a walkthrough for the full
/// state-by-state reasoning behind each rule below).
///
/// Role-agnostic on purpose: it only ever deals in "the other party", so the
/// same instance serves the Trainer Console (other party = a client) and the
/// trainee app (other party = the trainer).
class ChatRepository {
  final AppDatabase _db;
  final ChatApi _api;
  final ChatSignalRClient _signalR;

  /// The encryption boundary. Every message crosses it exactly once in each
  /// direction, and both crossings happen in this class — see the four call
  /// crossings happen in this class — at [_attemptSend], [replayPending],
  /// [loadThread], [_handleIncoming] and [getConversations], and nowhere else.
  final ChatCrypto _crypto;

  /// This device's key pair. Owned here rather than by [_crypto] because
  /// registering it is a connection-time concern, and this is the class that
  /// already knows when a connection is being established.
  final ChatKeyStore _keys;

  /// Seals and uploads attachment bytes — a distinct boundary from [_crypto],
  /// which only ever handles the message envelope. See
  /// docs/chat-attachments.md §B.2 for why attachment sealing is a separate
  /// interface rather than two more methods on [ChatCrypto].
  final ChatAttachmentSender _attachmentSender;

  /// How far each in-flight attachment upload has got — see [UploadProgress].
  final UploadProgress uploadProgress = UploadProgress();

  /// How many reconnect-driven resends a message gets before it is marked
  /// `failed` and handed to the user to retry manually.
  final int maxReplayAttempts;

  static const _uuid = Uuid();

  /// The thread currently on screen. Replay targets this one, because it is the
  /// only thread whose outbox the user can actually see.
  String? _activeThreadId;

  /// Message ids this device already knows about — from history, from the
  /// outbox, and from acks. The filter that stops the sender seeing their own
  /// message twice; see [incomingFor].
  final Set<String> _knownIds = {};

  /// Every thread whose hub group this connection has joined — the open one plus
  /// all the conversations being watched for the inbox. Kept so a re-open or a
  /// second [watchConversations] doesn't re-join a group needlessly.
  ///
  /// Joined once here and never again, which is only true to the server
  /// because the transport keeps it true: a group belongs to a connection id,
  /// every reconnect is a new one, and `SignalRHubChatClient` joins each of
  /// these again after every connect. Before it did, a reconnect left this set
  /// claiming groups the new connection was not in, and incoming messages
  /// stopped for the rest of the session.
  final Set<String> _watchedThreads = {};

  /// Peers whose device list has already been re-fetched once after a
  /// decryption failure. See [_decrypt].
  final Set<String> _refetchedPeers = {};

  /// Peers for which this device has already re-run [ChatKeyStore.ensureRegistered]
  /// once after a decryption failure — the second recovery hypothesis
  /// [_decrypt] tries. See its own comment for why this exists alongside
  /// [_refetchedPeers] rather than instead of it.
  final Set<String> _refetchedOwnDevicesFor = {};

  /// Resend attempts per message id, for the bounded retry in [replayPending].
  ///
  /// In memory rather than a column: a counter that resets when the app restarts
  /// is the behaviour we want anyway — a fresh launch is a fresh chance, and it
  /// keeps the Drift schema unchanged.
  final Map<String, int> _replayAttempts = {};

  /// Serialises [_handleIncoming] so decryption cannot reorder a thread.
  Future<void> _incomingChain = Future<void>.value();

  /// Per conversation, keyed in lower case, the newest message this device
  /// holds by reading: the conversation list's last message, or the newest in
  /// a thread's history or a catch-up. A catch-up ([_catchUp]) delivers only
  /// what is newer.
  ///
  /// Not moved by a live message, nor by the ack of one this device sent. A
  /// message sent to the group while this connection was outside it is older
  /// than any that arrives after the join — the outbox replay goes out before
  /// the joins, so this device's own replayed messages are among those — and
  /// the first live one, which can reach the device before the join's own
  /// answer, would otherwise hide every message missed before it.
  final Map<String, DateTime> _heldUntil = {};

  /// Every message delivered by [_handleIncoming], live or by a catch-up, so
  /// a message both bring is delivered once.
  final Set<String> _delivered = {};

  /// Conversations whose catch-up read failed, read again after
  /// [_catchUpRetryDelay] until one succeeds or a new join of theirs reads
  /// them instead.
  final Set<String> _catchUpOwed = {};
  Timer? _catchUpRetry;
  int _catchUpAttempt = 0;
  final Duration Function(int attempt) _catchUpRetryDelay;
  bool _disposed = false;

  final _threadMessages = StreamController<ThreadMessage>.broadcast();
  final _keyChanges = StreamController<String>.broadcast();
  final _allIncoming = StreamController<ChatMessage>.broadcast();
  StreamSubscription<ChatMessage>? _incomingSubscription;
  StreamSubscription<void>? _reconnectedSubscription;
  StreamSubscription<List<String>>? _joinedSubscription;

  /// How many messages a catch-up reads first, and at most: the history
  /// endpoint's default page, and its cap.
  static const _catchUpPage = 50;
  static const _catchUpMost = 200;

  /// Builds a repository with the real crypto stack unless one is injected.
  ///
  /// A factory rather than default arguments because [crypto] and [keys] are not
  /// independent — the crypto derives its secrets from that key store, and two
  /// separately-defaulted instances would each generate their own identity, of
  /// which only one would ever be published.
  factory ChatRepository({
    required AppDatabase db,
    ChatApi? api,
    required ChatSignalRClient signalR,
    ChatCrypto? crypto,
    ChatKeyStore? keys,
    ChatAttachmentSender? attachmentSender,
    int maxReplayAttempts = 3,
    @visibleForTesting Duration Function(int attempt)? catchUpRetryDelay,
  }) {
    final keyStore = keys ?? ChatKeyStore();
    return ChatRepository._(
      db: db,
      api: api,
      signalR: signalR,
      keys: keyStore,
      crypto: crypto ?? WebCryptoChatCrypto(keys: keyStore),
      attachmentSender: attachmentSender ?? ChatAttachmentSender(),
      maxReplayAttempts: maxReplayAttempts,
      // The transport's own backoff: five seconds, doubling, capped at a
      // minute.
      catchUpRetryDelay:
          catchUpRetryDelay ?? SignalRHubChatClient.restartDelayFor,
    );
  }

  ChatRepository._({
    required AppDatabase db,
    ChatApi? api,
    required ChatSignalRClient signalR,
    required ChatCrypto crypto,
    required ChatKeyStore keys,
    required ChatAttachmentSender attachmentSender,
    required Duration Function(int attempt) catchUpRetryDelay,
    this.maxReplayAttempts = 3,
  }) : _db = db,
       _api = api ?? ChatApi(),
       _signalR = signalR,
       _crypto = crypto,
       _keys = keys,
       _attachmentSender = attachmentSender,
       _catchUpRetryDelay = catchUpRetryDelay {
    // Replay is driven by the reconnect, never a timer: a timer would either
    // fire uselessly while the connection is still down or sit idle after it
    // comes back.
    //
    // Every thread with a pending row, not just the one on screen. The outbox
    // is not scoped to the open conversation -- a trainer who messages several
    // clients queues rows across several threads, and replaying only
    // `_activeThreadId` left every other one stuck at `pending` forever: the
    // only other path back to `sendMessage`'s own network attempt is a second
    // reconnect that happens to land while that particular thread is open,
    // which for most threads never happens.
    //
    // Handed to the transport rather than run on `onReconnected`, so the
    // groups are joined again only once it has settled: the server runs one
    // hub call per connection at a time, and messages the user already wrote
    // go before the joins (docs/sync-architecture.md §50).
    _signalR.beforeRejoining(_replayAllPending);
    _reconnectedSubscription = _signalR.onReconnected.listen((_) {
      // Independent of message replay: an attachment stuck at `uploading`
      // (the app was killed mid-PUT) has nothing to do with the outbox's own
      // ack state, and resuming it doesn't depend on a connection at all —
      // it's bundled with the reconnect signal only because that's a
      // convenient, recurring moment to check, the same reasoning
      // `_replayAllPending` already uses.
      unawaited(resumeAttachmentUploads());
    });

    // Chained rather than fired off per event. [_handleIncoming] became async
    // when decryption moved into it, and an async listener processes overlapping
    // messages concurrently: the first message of a conversation has to derive a
    // shared key, the second finds it cached, and the second can finish first.
    // In a conversation the order is the meaning, so each message waits for the
    // one before it.
    _incomingSubscription = _signalR.incomingMessages.listen((message) {
      _incomingChain = _incomingChain.then((_) => _handleIncoming(message));
    });

    // Every join, the first included, is followed by a read: anything sent
    // to the group before this connection was in it went to nobody here, and
    // can only arrive by reading (docs/sync-architecture.md §50).
    _joinedSubscription = _signalR.conversationsJoined.listen((ids) {
      // A catch-up owed after a failed read is this one's now.
      _catchUpOwed.removeAll(ids);
      if (_catchUpOwed.isEmpty) {
        _catchUpRetry?.cancel();
        _catchUpRetry = null;
      }
      unawaited(_catchUp(ids.toSet()));
    });
  }

  /// Brings this device's chat key pair up, generating and publishing one on
  /// first run.
  ///
  /// Called alongside `connect()` rather than from the constructor: it makes a
  /// network round trip, and a constructor that quietly does that is a
  /// constructor nothing can build in a test.
  ///
  /// Must complete before the first send. Without a published key the other
  /// side cannot decrypt anything this device writes, and without knowing our
  /// own account id the key store cannot tell its identity key from the one
  /// belonging to whoever used this device last.
  Future<void> prepareKeys() => _keys.ensureRegistered();

  /// What the server will accept as an attachment, or
  /// [ChatAttachmentCapabilities.disabled] if it cannot be asked.
  ///
  /// Called alongside [prepareKeys] and again on reconnect, for the same reason
  /// [resumeAttachmentUploads] is: a capability that was unavailable at launch
  /// can become available later, and a client that only ever asked once would
  /// stay wrong until it was restarted.
  Future<ChatAttachmentCapabilities> attachmentCapabilities() =>
      _attachmentSender.capabilities();

  /// Re-uploads every attachment this device left at `uploading` — an app
  /// kill between the file landing on disk and the PUT finishing. Same
  /// object key as the original attempt (derived from the attachment id,
  /// which the outbox row already carries), so this is an idempotent
  /// overwrite, not a second upload the server has to reconcile.
  ///
  /// Called alongside [prepareKeys] (covers "app just launched, something
  /// was left mid-upload") and again on every reconnect (covers "the upload
  /// itself is what got interrupted"). Web has no local file to resume
  /// from — see docs/chat-attachments.md §B.4 — so a row stuck `uploading`
  /// there is marked `failed` instead, with nothing to retry from.
  Future<void> resumeAttachmentUploads() async {
    final stuck = await _db.chatoutboxDao.getUploadingMessages();
    for (final row in stuck) {
      final attachment = ChatAttachmentRef.tryFromJsonString(
        row.attachmentManifest,
      );
      final localPath = row.attachmentLocalPath;

      if (attachment == null || localPath == null) {
        await _db.chatoutboxDao.markUploadStatus(
          row.messageId,
          AttachmentUploadStatus.failed,
        );
        continue;
      }

      try {
        final bytes = await _attachmentSender.readSealedBytes(localPath);
        if (bytes == null) {
          await _db.chatoutboxDao.markUploadStatus(
            row.messageId,
            AttachmentUploadStatus.failed,
          );
          continue;
        }

        await _attachmentSender.upload(
          otherPartyId: row.otherPartyId,
          ref: attachment,
          ciphertext: bytes,
          onProgress:
              (sent, total) =>
                  uploadProgress.report(attachment.id, sent, total),
        );
        uploadProgress.finish(attachment.id);
        await _db.chatoutboxDao.markUploadStatus(
          row.messageId,
          AttachmentUploadStatus.uploaded,
        );

        // The upload succeeded but the wire send never got a chance to run
        // (that's exactly what "stuck at uploading" means) — pick up where
        // sendMessage would have continued.
        if (row.chatMessageStatus != ChatMessageStatus.sent.index) {
          unawaited(
            _attemptSend(
              messageId: row.messageId,
              otherPartyId: row.otherPartyId,
              body: row.body,
              createdAt: row.createdAt,
              attachment: attachment,
            ),
          );
        }
      } catch (_) {
        uploadProgress.finish(attachment.id);
        // Left at `uploading` rather than marked `failed`: the next
        // reconnect or launch tries again, same as a pending text message
        // being left for the next replay rather than guessed at.
      }
    }
  }

  String? get activeThreadId => _activeThreadId;

  Stream<ChatConnectionStatus> get connectionStatus =>
      _signalR.connectionStatus;

  // ── Key continuity ────────────────────────────────────────────────────────
  // docs/chat-key-continuity.md

  /// A peer, each time a send to them was held because their keys changed.
  /// The message stays pending in the outbox; [acceptPeerKey] sends it.
  Stream<String> get keyChanges => _keyChanges.stream;

  /// Whether [otherPartyId]'s keys changed since this account accepted them.
  /// False when it can't be told (no key yet, no network): the send itself
  /// checks again and holds if it must.
  Future<bool> peerKeyChanged(String otherPartyId) async {
    try {
      return await _crypto.peerKeyChanged(otherPartyId);
    } catch (_) {
      return false;
    }
  }

  /// Accepts [otherPartyId]'s new keys and sends what was held for them, in
  /// the order it was written.
  Future<void> acceptPeerKey(String otherPartyId) async {
    await _crypto.acceptPeerKey(otherPartyId);
    await replayPending(otherPartyId);
  }

  /// The security code for [otherPartyId]'s conversation, or null while it
  /// can't be worked out.
  Future<String?> securityCode(String otherPartyId) async {
    try {
      return await _crypto.securityCode(otherPartyId);
    } catch (_) {
      return null;
    }
  }

  // ── Thread lifecycle ──────────────────────────────────────────────────────

  /// Joins the hub groups for every conversation in [otherPartyIds] and stays in
  /// them, so a message arriving for a thread that is *not* on screen still
  /// reaches this device.
  ///
  /// This reverses an earlier decision. Membership used to follow the open
  /// thread — join on open, leave on switch — reasoning that messages for
  /// threads nobody is looking at would only have to be filtered out again. That
  /// is true of the *thread view*, and false of everything else: an unread badge
  /// is by definition about a conversation you do not have open, so scoping
  /// delivery to the open thread made a live inbox impossible rather than
  /// merely unnecessary. The filtering that argument wanted to avoid is four
  /// lines in [_handleIncoming].
  ///
  /// The transport records each one at once and joins it when it can, trying
  /// again after a passing failure (`ChatSignalRClient.joinGroup`), so a
  /// conversation asked for while the connection is down is still joined
  /// once it is up. A join that throws is dropped rather than propagated:
  /// the cost is a stale badge for one conversation until the next load, and
  /// failing the whole inbox over that would be a far worse trade.
  Future<void> watchConversations(Iterable<String> otherPartyIds) async {
    for (final id in otherPartyIds) {
      if (!_watchedThreads.add(id)) continue;
      try {
        await _signalR.joinGroup(id);
      } catch (_) {
        _watchedThreads.remove(id);
      }
    }
  }

  /// Marks [otherPartyId] as the thread on screen, joining its group if
  /// [watchConversations] has not already.
  ///
  /// No longer leaves the previous thread's group — see [watchConversations].
  /// The trainee app has exactly one thread and never calls
  /// [watchConversations], so this is still the only join it needs.
  Future<void> openThread(String otherPartyId) async {
    if (_activeThreadId == otherPartyId) return;

    // Dropped before the join, committed after it. Setting it up front recorded
    // the thread as open while the join was still in flight — and if the join
    // then threw, the guard above turned every retry into an immediate return,
    // so the user could tap "retry" forever against a group they were never in.
    _activeThreadId = null;
    _knownIds.clear();

    if (!_watchedThreads.contains(otherPartyId)) {
      await _signalR.joinGroup(otherPartyId);
      _watchedThreads.add(otherPartyId);
    }
    _activeThreadId = otherPartyId;
  }

  /// Closes the thread view. Group membership is deliberately kept: the
  /// conversation list still wants this thread's messages, for its preview and
  /// its unread count.
  Future<void> closeThread() async {
    if (_activeThreadId == null) return;

    _activeThreadId = null;
    _knownIds.clear();
  }

  /// History (REST) merged with anything still unsent locally, so a message the
  /// user just wrote stays on screen while it is in flight rather than
  /// disappearing until the ack lands.
  Future<List<ThreadMessage>> loadThread(String otherPartyId) async {
    final history = await _api.fetchHistory(otherPartyId);
    final unsent = await _db.chatoutboxDao.getUnsentMessages(otherPartyId);

    // Keyed by messageId, server rows inserted first, so an outbox row for a
    // message the server already has is dropped rather than shown a second time.
    //
    // That overlap is not an edge case — it is the outbox's whole reason to
    // exist. A send whose message was stored but whose ack was lost stays
    // `pending` locally *by design* (§2: guessing either way loses messages), so
    // it is in both lists at once. Concatenating them showed the user one message
    // twice, once sent and once as a failure they were invited to retry.
    final byId = <String, ThreadMessage>{};
    for (final json in history) {
      final stored = ChatMessage.fromJson(json);
      _hold(otherPartyId, stored.sentAt);
      final message = ThreadMessage.fromChatMessage(
        await _decrypt(stored, otherPartyId),
        otherPartyId: otherPartyId,
      );
      byId[message.messageId] = message;
    }
    for (final row in unsent) {
      byId.putIfAbsent(row.messageId, () => ThreadMessage.fromOutbox(row));
    }

    final messages =
        byId.values.toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    _knownIds
      ..clear()
      ..addAll(messages.map((m) => m.messageId));

    // Opening a thread is what "reading" means here. Fire-and-forget: failing to
    // record the read is a stale badge, not a reason to fail the whole screen.
    unawaited(_api.markRead(otherPartyId).catchError((_) {}));

    return messages;
  }

  // ── Sending ───────────────────────────────────────────────────────────────

  /// §4 "Sending a message": generate the id, write a pending outbox row, then
  /// try the wire. A failure leaves the row pending — it is **not** retried here.
  ///
  /// [onQueued] fires as soon as the message is durably in the outbox and before
  /// anything touches the network, so the UI can show the bubble immediately.
  /// Waiting for this method's Future instead would leave the composer looking
  /// broken for as long as the request takes — and on the connection this whole
  /// design exists for, that can be forever.
  ///
  /// [attachment] is already sealed (see [ChatAttachmentSender.seal]) by the
  /// time it reaches here — this method's job is recording it durably,
  /// uploading it, and only then attempting the wire send. That ordering, not
  /// the upload itself, is what makes a kill mid-upload recoverable: the row,
  /// the manifest, the key and the local path all survive because they were
  /// written before any network call. See docs/chat-attachments.md §B.4.
  Future<ThreadMessage> sendMessage({
    required String otherPartyId,
    required String body,
    SealedAttachmentResult? attachment,
    void Function(ThreadMessage queued)? onQueued,
  }) async {
    final messageId = _uuid.v4();
    final createdAt = DateTime.now().toUtc();
    final ref = attachment?.ref;

    await _db.chatoutboxDao.insertMessagePending(
      ChatOutBoxTableCompanion.insert(
        messageId: messageId,
        otherPartyId: otherPartyId,
        body: body,
        createdAt: createdAt,
        chatMessageStatus: Value(ChatMessageStatus.pending.index),
        attachmentManifest:
            ref == null ? const Value.absent() : Value(ref.toJsonString()),
        attachmentLocalPath:
            attachment?.localPath == null
                ? const Value.absent()
                : Value(attachment!.localPath!),
        uploadStatus: Value(
          ref == null
              ? AttachmentUploadStatus.none.index
              : AttachmentUploadStatus.uploading.index,
        ),
      ),
    );

    // Registered before the send so the group broadcast, which can beat the ack
    // back to us, is recognised as our own and dropped.
    _knownIds.add(messageId);

    onQueued?.call(
      ThreadMessage(
        messageId: messageId,
        body: body,
        timestamp: createdAt,
        isMine: true,
        status: ChatMessageStatus.pending,
        attachment: ref,
        uploadStatus:
            ref == null
                ? AttachmentUploadStatus.none
                : AttachmentUploadStatus.uploading,
      ),
    );

    if (attachment != null) {
      try {
        await _attachmentSender.upload(
          otherPartyId: otherPartyId,
          ref: attachment.ref,
          ciphertext: attachment.ciphertext,
          onProgress:
              (sent, total) =>
                  uploadProgress.report(attachment.ref.id, sent, total),
        );
        uploadProgress.finish(attachment.ref.id);
        await _db.chatoutboxDao.markUploadStatus(
          messageId,
          AttachmentUploadStatus.uploaded,
        );
      } catch (_) {
        uploadProgress.finish(attachment.ref.id);
        // The message stays `pending` — nothing was ever attempted on the
        // wire, because SendMessageV2's commit step needs the attachment to
        // already exist server-side. `resumeAttachmentUploads` and a manual
        // retry are the two ways this moves forward from here.
        await _db.chatoutboxDao.markUploadStatus(
          messageId,
          AttachmentUploadStatus.failed,
        );
        return ThreadMessage(
          messageId: messageId,
          body: body,
          timestamp: createdAt,
          isMine: true,
          status: ChatMessageStatus.pending,
          attachment: ref,
          uploadStatus: AttachmentUploadStatus.failed,
        );
      }
    }

    return _attemptSend(
      messageId: messageId,
      otherPartyId: otherPartyId,
      body: body,
      createdAt: createdAt,
      attachment: ref,
    );
  }

  /// Manual retry for a message the replay loop gave up on, or whose
  /// attachment failed to upload.
  ///
  /// Goes through the same [_attemptSend] as a first send, and deliberately
  /// keeps the original id — a retry with a fresh id would look like a brand new
  /// message to the server and could duplicate one it already stored.
  Future<ThreadMessage?> retryMessage(
    String messageId, {
    void Function(ThreadMessage queued)? onQueued,
  }) async {
    final row = await _db.chatoutboxDao.findMessage(messageId);
    if (row == null) return null;

    final attachment = ChatAttachmentRef.tryFromJsonString(
      row.attachmentManifest,
    );

    if (attachment != null &&
        row.uploadStatus != AttachmentUploadStatus.uploaded.index) {
      await _db.chatoutboxDao.markUploadStatus(
        messageId,
        AttachmentUploadStatus.uploading,
      );
      onQueued?.call(
        ThreadMessage(
          messageId: row.messageId,
          body: row.body,
          timestamp: row.createdAt,
          isMine: true,
          status: ChatMessageStatus.pending,
          attachment: attachment,
          uploadStatus: AttachmentUploadStatus.uploading,
        ),
      );

      final reuploaded = await _reuploadFromDisk(row, attachment);
      if (!reuploaded) {
        return ThreadMessage(
          messageId: row.messageId,
          body: row.body,
          timestamp: row.createdAt,
          isMine: true,
          status: ChatMessageStatus.pending,
          attachment: attachment,
          uploadStatus: AttachmentUploadStatus.failed,
        );
      }
    }

    await _db.chatoutboxDao.resetToPending(messageId);
    _replayAttempts.remove(messageId);
    _knownIds.add(messageId);

    onQueued?.call(
      ThreadMessage(
        messageId: row.messageId,
        body: row.body,
        timestamp: row.createdAt,
        isMine: true,
        status: ChatMessageStatus.pending,
        attachment: attachment,
        uploadStatus:
            attachment == null
                ? AttachmentUploadStatus.none
                : AttachmentUploadStatus.uploaded,
      ),
    );

    return _attemptSend(
      messageId: row.messageId,
      otherPartyId: row.otherPartyId,
      body: row.body,
      createdAt: row.createdAt,
      attachment: attachment,
    );
  }

  /// One attempt at the wire, with the outbox updated to match the outcome.
  ///
  /// Returns the resulting bubble either way: a send that failed is still a
  /// message the user wrote and must keep seeing.
  ///
  /// [attachment], when present, must already be uploaded — this method never
  /// uploads anything itself, only references an id the server can commit.
  Future<ThreadMessage> _attemptSend({
    required String messageId,
    required String otherPartyId,
    required String body,
    required DateTime createdAt,
    ChatAttachmentRef? attachment,
  }) async {
    try {
      final plaintext = ChatBodyCodec.encode(
        caption: body,
        attachments: attachment == null ? const [] : [attachment],
      );
      final sealed = await _crypto.encrypt(
        otherPartyId: otherPartyId,
        plaintext: plaintext,
      );

      final ack = await _signalR.send(
        otherPartyId: otherPartyId,
        messageId: messageId,
        body: sealed.ciphertext,
        iv: sealed.iv,
        encryptionVersion: sealed.version,
        attachmentIds: attachment == null ? null : [attachment.id],
      );
      await _db.chatoutboxDao.markMessagePendingAsSent(messageId);
      _replayAttempts.remove(messageId);
      // Remember it before the group broadcast echoes it back to us.
      _knownIds.add(ack.id);
      // Built from the plaintext still in hand, not from the ack. The ack is a
      // faithful copy of what the server stored, which means its body is the
      // ciphertext we just sent -- rendering it would put base64 in the bubble.
      // fromChatMessage decodes this same plaintext back into caption +
      // attachment, so the bubble it returns already carries both.
      return ThreadMessage.fromChatMessage(
        ack.decrypted(plaintext),
        otherPartyId: otherPartyId,
      );
    } catch (e) {
      // Held, not failed: the peer's keys changed and nothing goes to them
      // until the user accepts. The row stays pending like any unsent one.
      if (e is ChatKeyChangedException && !_keyChanges.isClosed) {
        _keyChanges.add(otherPartyId);
      }
      // No ack -- or no key to encrypt with, which lands here too. Either way
      // that is *all* we know: the server may have stored it and lost the
      // reply, or never received it, or never been asked. Guessing loses the
      // message, so the row stays pending and the next reconnect decides.
      _knownIds.add(messageId);
      return ThreadMessage(
        messageId: messageId,
        body: body,
        timestamp: createdAt,
        isMine: true,
        status: ChatMessageStatus.pending,
        attachment: attachment,
        uploadStatus:
            attachment == null
                ? AttachmentUploadStatus.none
                : AttachmentUploadStatus.uploaded,
      );
    }
  }

  /// Re-uploads [attachment] for [row] from its local temp file, for
  /// [retryMessage]'s explicit, user-initiated retry — a further failure
  /// here is reported immediately as `failed`, unlike
  /// [resumeAttachmentUploads]'s automatic pass, which leaves a row at
  /// `uploading` on failure so the next reconnect tries again silently. A
  /// retry the user tapped on deserves to say so rather than sit mute.
  Future<bool> _reuploadFromDisk(
    ChatOutBoxTableData row,
    ChatAttachmentRef attachment,
  ) async {
    final localPath = row.attachmentLocalPath;
    if (localPath == null) {
      await _db.chatoutboxDao.markUploadStatus(
        row.messageId,
        AttachmentUploadStatus.failed,
      );
      return false;
    }

    final bytes = await _attachmentSender.readSealedBytes(localPath);
    if (bytes == null) {
      await _db.chatoutboxDao.markUploadStatus(
        row.messageId,
        AttachmentUploadStatus.failed,
      );
      return false;
    }

    try {
      await _attachmentSender.upload(
        otherPartyId: row.otherPartyId,
        ref: attachment,
        ciphertext: bytes,
        onProgress:
            (sent, total) => uploadProgress.report(attachment.id, sent, total),
      );
      uploadProgress.finish(attachment.id);
      await _db.chatoutboxDao.markUploadStatus(
        row.messageId,
        AttachmentUploadStatus.uploaded,
      );
      return true;
    } catch (_) {
      uploadProgress.finish(attachment.id);
      await _db.chatoutboxDao.markUploadStatus(
        row.messageId,
        AttachmentUploadStatus.failed,
      );
      return false;
    }
  }

  // ── Replay ────────────────────────────────────────────────────────────────

  /// Every thread with a pending row, replayed one thread at a time.
  ///
  /// [replayPending] already serialises a single thread's own messages so
  /// their order survives; there is no equivalent constraint *between*
  /// threads, since each is a separate conversation. Sequential rather than
  /// concurrent anyway, so one thread's failure (which stops [replayPending]
  /// at the first error) can't be misread as reason to stop the others — each
  /// gets its own independent attempt.
  Future<void> _replayAllPending() async {
    final threads =
        await _db.chatoutboxDao.getOtherPartyIdsWithPendingMessages();
    for (final otherPartyId in threads) {
      await replayPending(otherPartyId);
    }
  }

  /// §4 "On reconnect": resend everything still pending for [otherPartyId], in
  /// the order it was typed.
  ///
  /// Sequential, awaiting each ack before starting the next. Firing them
  /// concurrently would be faster but SignalR only guarantees ordering *within*
  /// one invocation, so three parallel sends can be stored in any order — and in
  /// a conversation the order is the meaning.
  ///
  /// No re-upload here, and this is the whole payoff of sealing an attachment
  /// once (docs/chat-attachments.md §B.5): a replay re-encrypts the ~400-byte
  /// envelope under the peer's *current* key with a fresh IV (an IV must
  /// never be reused — the same reason every replay always re-encrypts, not
  /// just this one), but the attachment's own ciphertext, already sitting in
  /// R2 under a key independent of the conversation, is untouched.
  Future<void> replayPending(String otherPartyId) async {
    final pending = await _db.chatoutboxDao.getPendingMessages(otherPartyId);

    for (final row in pending) {
      final attachment = ChatAttachmentRef.tryFromJsonString(
        row.attachmentManifest,
      );

      // A message whose attachment hasn't finished uploading was never
      // attempted on the wire in the first place (see sendMessage) — nothing
      // to replay yet. resumeAttachmentUploads owns moving this forward, and
      // calls _attemptSend itself once the upload lands.
      if (attachment != null &&
          row.uploadStatus != AttachmentUploadStatus.uploaded.index) {
        continue;
      }

      try {
        // Encrypted again from the outbox plaintext rather than resending a
        // stored ciphertext, and that is not merely tolerable -- it is the
        // correct thing to do twice over. An IV must never be reused with the
        // same key, so a fresh envelope per attempt is what the algorithm asks
        // for; and if the peer reinstalled since the first attempt, this is what
        // encrypts to the key they actually hold now. The server dedupes on
        // messageId, so whichever attempt landed is the one kept.
        final plaintext = ChatBodyCodec.encode(
          caption: row.body,
          attachments: attachment == null ? const [] : [attachment],
        );
        final sealed = await _crypto.encrypt(
          otherPartyId: row.otherPartyId,
          plaintext: plaintext,
        );

        final ack = await _signalR.send(
          otherPartyId: row.otherPartyId,
          // Same id as the original attempt — this is what lets the server tell
          // a replay from a new message and store it exactly once.
          messageId: row.messageId,
          body: sealed.ciphertext,
          iv: sealed.iv,
          encryptionVersion: sealed.version,
          attachmentIds: attachment == null ? null : [attachment.id],
        );
        await _db.chatoutboxDao.markMessagePendingAsSent(row.messageId);
        _replayAttempts.remove(row.messageId);
        _knownIds.add(ack.id);
        // Emitted even though this id is already known: the thread is showing it
        // as pending, and this is the event that settles it to sent. Listeners
        // upsert by messageId rather than appending blindly.
        _threadMessages.add(
          ThreadMessage.fromChatMessage(
            ack.decrypted(plaintext),
            otherPartyId: otherPartyId,
          ),
        );
      } catch (e) {
        // A held send is not a failed one: it doesn't count toward
        // [maxReplayAttempts], or a key change would turn every held
        // message `failed` after three reconnects.
        if (e is ChatKeyChangedException) {
          if (!_keyChanges.isClosed) _keyChanges.add(otherPartyId);
          return;
        }
        final attempts = (_replayAttempts[row.messageId] ?? 0) + 1;
        _replayAttempts[row.messageId] = attempts;

        if (attempts >= maxReplayAttempts) {
          await _db.chatoutboxDao.markMessageFailed(row.messageId);
          _replayAttempts.remove(row.messageId);
        }

        // Stop at the first failure rather than skipping ahead: sending a later
        // message while an earlier one is still queued would reorder the thread.
        return;
      }
    }
  }

  // ── Receiving ─────────────────────────────────────────────────────────────

  /// Live messages for [otherPartyId], already deduped.
  ///
  /// §4's "own message arrives twice" subtlety: the hub broadcasts to the whole
  /// group including the sender, so a message you just sent comes back here as
  /// well as through send()'s return value. Filtering here rather than in a
  /// widget means every surface gets it right for free.
  Stream<ThreadMessage> incomingFor(String otherPartyId) {
    return _threadMessages.stream.where((_) => _activeThreadId == otherPartyId);
  }

  /// Every message that arrives, whichever thread it belongs to.
  ///
  /// Separate from [incomingFor] because the two have opposite requirements. The
  /// thread view wants exactly one thread's messages, deduped against what it is
  /// already showing. The conversation list wants *all* of them, deduped
  /// against nothing on screen — its job is precisely to tell you about the
  /// conversation you are not looking at. Each message comes once, whether it
  /// arrived live, by a catch-up read after a join, or by both.
  Stream<ChatMessage> get allIncoming => _allIncoming.stream;

  Future<void> _handleIncoming(ChatMessage message) async {
    // Once, whether it came live, by a catch-up read, or by both: the two
    // can overlap around a join, and each would otherwise count as unread.
    if (!_delivered.add(message.id)) return;

    // Which thread this belongs to is read before anything is awaited: the
    // active thread can change while a decryption is in flight, and a message
    // must not be appended to a conversation the user has since switched away
    // from.
    final thread = _activeThreadId;

    final plain = await _decrypt(message, _peerFor(message));
    if (_disposed) return;

    // Before the active-thread filter, and not deduped against the thread: the
    // inbox has to hear about a message whether or not its thread is open,
    // which is the whole reason this device now stays in every conversation's
    // group.
    _allIncoming.add(plain);

    if (thread == null) return;

    // The hub tags every message with both sides of the pair, so a message for
    // another thread is recognisable without asking the server.
    final belongsToThread =
        message.clientId == thread || message.senderId == thread;
    if (!belongsToThread) return;

    if (!_knownIds.add(message.id)) return;

    _threadMessages.add(
      ThreadMessage.fromChatMessage(plain, otherPartyId: thread),
    );
  }

  /// Whose key decrypts [message], from this device's point of view.
  ///
  /// Not the sender. A message this device sent comes back through the group
  /// broadcast too, and it was encrypted to the *other* party — deriving a
  /// secret against our own public key would produce a real key that decrypts
  /// nothing, and the conversation row would report our own message as
  /// unreadable.
  ///
  /// A message names both sides of its pair and this client has never been told
  /// which one it is (docs/chat-architecture.md §5), so the answer comes from
  /// the threads this device has joined: exactly one of the pair is a
  /// conversation it is watching, and that one is the peer.
  String? _peerFor(ChatMessage message) {
    for (final candidate in [message.clientId, message.trainerId]) {
      if (_watchedThreads.contains(candidate)) return candidate;
    }

    // The trainee app has one thread and never calls watchConversations, so the
    // open thread is the only membership it has.
    final thread = _activeThreadId;
    if (thread == message.clientId || thread == message.trainerId)
      return thread;

    return null;
  }

  // ── Catching up after a join ──────────────────────────────────────────────

  /// Reads what the conversations in [ids] were sent while this connection
  /// was outside their groups, and delivers it as though it had come live:
  /// to the open thread, and to the conversation list's last message and
  /// unread count, through [_handleIncoming].
  ///
  /// Run after every join the transport reports, the first included. A
  /// group reaches only the connections in it at the moment of the send, so
  /// a message sent during an outage — or between a thread's history load
  /// and its join, or between the conversation list's load and the joins it
  /// asks for — went to nobody on this device, and nothing would ever bring
  /// it but a read.
  ///
  /// It reads in two steps, because the API has no "messages since":
  ///
  /// 1. **The conversation list, once for them all.** Each row names its
  ///    conversation's last message, so one request says which of [ids]
  ///    have anything newer than this device holds ([_heldUntil]). After a
  ///    reconnect that is usually none of them, and a trainer with thirty
  ///    clients pays one request rather than thirty.
  /// 2. **The history of each that has.** The history endpoint answers only
  ///    "the latest N", up to 200, so it asks for the latest page, and when
  ///    none of that page is held, for as many as the endpoint gives: a gap
  ///    longer than 200 messages is read when the thread is next opened.
  ///    With nothing held, the latest page is all it reads.
  ///
  /// A read that fails is owed ([_oweCatchUp]) and tried again after a
  /// backoff, or by the next join of that conversation, whichever comes
  /// first.
  Future<void> _catchUp(Set<String> ids) async {
    if (ids.isEmpty) return;
    final Map<String, DateTime?> newest;
    try {
      newest = {
        for (final row in (await _api.fetchConversations()).map(
          ConversationSummary.fromJson,
        ))
          _key(row.clientId): row.lastMessageAt,
      };
    } catch (_) {
      _oweCatchUp(ids);
      return;
    }

    for (final id in ids) {
      if (_disposed) return;
      final last = newest[_key(id)];
      final held = _heldUntil[_key(id)];
      // Nothing there, nothing newer, or no longer a conversation at all.
      if (last == null || (held != null && !last.isAfter(held))) continue;
      try {
        await _readSince(id, held);
      } catch (_) {
        _oweCatchUp({id});
      }
    }
    if (_catchUpOwed.isEmpty) _catchUpAttempt = 0;
  }

  /// Reads [otherPartyId]'s messages after [held], or its latest page when
  /// [held] is null, and delivers those not already here.
  Future<void> _readSince(String otherPartyId, DateTime? held) async {
    var page = await _readLatest(otherPartyId, _catchUpPage);
    // The oldest message of a full page is newer than anything held: more
    // may have been missed than one page holds.
    if (held != null &&
        page.length >= _catchUpPage &&
        page.first.sentAt.isAfter(held)) {
      page = await _readLatest(otherPartyId, _catchUpMost);
    }
    if (_disposed || page.isEmpty) return;

    // What is held is asked again now rather than at the start: the list may
    // have loaded while this read was out, and what it shows already counts
    // everything up to its last message as read or unread.
    final since = _heldUntil[_key(otherPartyId)];
    for (final message in page) {
      if (since != null && !message.sentAt.isAfter(since)) continue;
      // Through the same chain as a live message, so the order holds and one
      // that arrived live meanwhile is delivered once.
      _incomingChain = _incomingChain.then((_) => _handleIncoming(message));
    }
    _hold(otherPartyId, page.last.sentAt);
  }

  Future<List<ChatMessage>> _readLatest(String otherPartyId, int range) async =>
      [
        for (final json in await _api.fetchHistory(otherPartyId, range: range))
          ChatMessage.fromJson(json),
      ];

  /// Reads [ids] again after a backoff, with whatever else is owed by then.
  void _oweCatchUp(Iterable<String> ids) {
    _catchUpOwed.addAll(ids);
    if (_disposed || _catchUpRetry != null) return;
    _catchUpRetry = Timer(_catchUpRetryDelay(_catchUpAttempt++), () {
      _catchUpRetry = null;
      final owed = {..._catchUpOwed};
      _catchUpOwed.clear();
      unawaited(_catchUp(owed));
    });
  }

  /// Records that the device holds [otherPartyId]'s messages up to [sentAt].
  void _hold(String otherPartyId, DateTime sentAt) {
    final key = _key(otherPartyId);
    final held = _heldUntil[key];
    if (held == null || sentAt.isAfter(held)) _heldUntil[key] = sentAt;
  }

  /// Ids are the server's GUIDs, which it writes in lower case; one written
  /// otherwise must still find its conversation.
  static String _key(String id) => id.toLowerCase();

  // ── Conversation list ─────────────────────────────────────────────────────

  /// The conversation list, with each row's preview already decrypted.
  ///
  /// Decrypted here rather than in `ConversationSummary.fromJson`, which is a
  /// synchronous factory and cannot await a key derivation. Doing it in this
  /// layer also means `ChatProvider` keeps working untouched: by the time a
  /// preview reaches it, from here or from a live message, it is plaintext.
  Future<List<ConversationSummary>> getConversations() async {
    final raw = await _api.fetchConversations();

    final summaries = <ConversationSummary>[];
    for (final json in raw) {
      final summary = ConversationSummary.fromJson(json);
      // What the list shows is held: a catch-up delivers only what is newer.
      final lastMessageAt = summary.lastMessageAt;
      if (lastMessageAt != null) _hold(summary.clientId, lastMessageAt);
      summaries.add(
        summary.withPreview(
          await _crypto.decrypt(
            otherPartyId: summary.clientId,
            ciphertext: summary.lastMessagePreview,
            iv: json['lastMessageIv'] as String?,
            version: json['lastMessageEncryptionVersion'] as int? ?? 0,
          ),
        ),
      );
    }
    return summaries;
  }

  Future<void> markRead(String otherPartyId) => _api.markRead(otherPartyId);

  // ── Encryption boundary ───────────────────────────────────────────────────

  /// One message, with its body replaced by the plaintext — or by null when
  /// this device cannot read it.
  ///
  /// A null body here is not a failure to handle; it is a message state the UI
  /// draws (see `ThreadMessage.isUndecryptable`). It happens whenever the key
  /// that could read this body no longer exists: the sender reinstalled, or
  /// this device did, and there is no backup of either private key by design.
  Future<ChatMessage> _decrypt(
    ChatMessage message,
    String? otherPartyId,
  ) async {
    // No peer means no key, which is the same outcome as a key that no longer
    // works: the message is real and this device cannot read it.
    if (otherPartyId == null) return message.decrypted(null);

    // Copied into a local before the closure below captures it, so the
    // non-null-ness is a property of the local rather than of a promotion the
    // closure has to preserve.
    final peer = otherPartyId;

    Future<String?> attempt() => _crypto.decrypt(
      otherPartyId: peer,
      ciphertext: message.body,
      iv: message.iv,
      version: message.encryptionVersion,
    );

    var plaintext = await attempt();

    // Two independent hypotheses for a decryption failure, each retried at
    // most once per peer per session, then a single re-attempt if either
    // fired.
    //
    // The first is the original recovery path, built for a peer who
    // reinstalled: they published a new device, this device is still holding
    // whatever it cached, and *every* message they send from now on fails
    // against it. [ChatCrypto.forget] refetches their current device list.
    //
    // The second exists because of what a second *device of this account's
    // own* can now do: a v2 message may be sent from any device this account
    // has, wrapped for every other one it knew about at send time — and this
    // device's own picture of "every device I own" (`ChatKeyStore`'s
    // `chat_own_keys` cache) only refreshes on `ensureRegistered`. A message
    // from a device that account added after this device's cache was last
    // filled fails to decrypt for a reason `forget` cannot fix, because
    // nothing about the *peer's* keys is wrong. Re-registering is what
    // refreshes that cache.
    //
    // Bounded per peer, not globally, to keep both hypotheses' bookkeeping
    // the same shape — the far more common cause of a failure is a message
    // genuinely encrypted to a key that no longer exists anywhere, and
    // retrying per message would turn scrolling through old history into a
    // network round trip per bubble.
    if (plaintext == null && message.body != null) {
      var retried = false;
      if (_refetchedPeers.add(peer)) {
        await _crypto.forget(peer);
        retried = true;
      }
      if (_refetchedOwnDevicesFor.add(peer)) {
        await _keys.ensureRegistered().catchError((Object _) {});
        retried = true;
      }
      if (retried) plaintext = await attempt();
    }

    return message.decrypted(plaintext);
  }

  Future<void> dispose() async {
    _disposed = true;
    _catchUpRetry?.cancel();
    _catchUpRetry = null;
    await _incomingSubscription?.cancel();
    await _reconnectedSubscription?.cancel();
    await _joinedSubscription?.cancel();
    await _threadMessages.close();
    await _keyChanges.close();
    await _allIncoming.close();
  }
}
