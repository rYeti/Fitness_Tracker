import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ForgeForm/core/app_database.dart' show ChatMessageStatus;
import 'package:ForgeForm/feature/chat/data/chat_attachment_sender.dart';
import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/feature/chat/data/upload_progress.dart';
import 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_capabilities.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_message.dart';
import 'package:ForgeForm/feature/chat/domain/models/conversation_summary.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';

export 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart'
    show ChatConnectionStatus;

/// Per CLAUDE.md's shared-state rule: lives at the app-shell level alongside
/// ActiveClientProvider, not re-created per screen — switching the active
/// client re-derives [thread] without a full navigation reload (roadmap §5,
/// §7). Owns the conversation list plus the active thread (merged history +
/// unsent + live, per ChatRepository).
class ChatProvider extends ChangeNotifier {
  final ChatRepository _repository;

  /// Where each in-flight upload has got to. Handed to `ChatAttachmentProvider`
  /// so a bubble can show a ring that fills instead of one that only spins.
  UploadProgress get uploadProgress => _repository.uploadProgress;

  ChatProvider({required ChatRepository repository})
    : _repository = repository {
    _statusSubscription = _repository.connectionStatus.listen((status) {
      final reconnected =
          status == ChatConnectionStatus.connected &&
          _connectionStatus != ChatConnectionStatus.connected;
      _connectionStatus = status;
      notifyListeners();
      // A capability that was unavailable at launch can become available
      // later — the API redeployed with a blob store configured, or the first
      // request simply failed. Asking again on every reconnect is what makes
      // the fail-closed default self-healing rather than sticky until restart.
      if (reconnected) unawaited(refreshAttachmentCapabilities());
    });

    // Subscribed for the provider's whole life, not per thread: the point of it
    // is the conversation you do *not* have open.
    _inboxSubscription = _repository.allIncoming.listen(_applyToConversations);

    _keyChangeSubscription = _repository.keyChanges.listen(_markKeyChanged);
  }

  /// Peers whose keys changed and haven't been accepted, so a send to them
  /// waits (docs/chat-key-continuity.md).
  final Set<String> _keyChanged = {};
  StreamSubscription<String>? _keyChangeSubscription;

  /// Whether [otherPartyId]'s thread shows the key-change notice.
  bool keyChangedFor(String otherPartyId) =>
      _keyChanged.contains(otherPartyId);

  void _markKeyChanged(String otherPartyId) {
    if (_keyChanged.add(otherPartyId)) notifyListeners();
  }

  /// Accepts [otherPartyId]'s new keys and sends what was waiting.
  Future<void> acceptKeyChange(String otherPartyId) async {
    _keyChanged.remove(otherPartyId);
    notifyListeners();
    try {
      await _repository.acceptPeerKey(otherPartyId);
    } catch (_) {
      // Accepting is a write to this device's key vault. If it failed the
      // next send is held again and brings the notice back.
    }
  }

  /// The security code for [otherPartyId]'s conversation, or null.
  ///
  /// Working it out reads the partner's keys again, so a change found that
  /// way raises the notice here rather than at the next send.
  Future<String?> securityCode(String otherPartyId) async {
    final code = await _repository.securityCode(otherPartyId);
    if (await _repository.peerKeyChanged(otherPartyId)) {
      _markKeyChanged(otherPartyId);
    }
    return code;
  }

  List<ConversationSummary> _conversations = [];
  List<ThreadMessage> _thread = [];
  ChatConnectionStatus _connectionStatus = ChatConnectionStatus.disconnected;
  bool _isLoading = false;
  bool _isThreadLoading = false;
  String? _error;
  String? _threadError;

  /// A send that failed before it reached the network — distinct from
  /// [_threadError] because it must not blank out an otherwise-fine thread.
  String? _sendError;

  StreamSubscription<ThreadMessage>? _incomingSubscription;
  StreamSubscription<ChatConnectionStatus>? _statusSubscription;
  StreamSubscription<ChatMessage>? _inboxSubscription;

  List<ConversationSummary> get conversations => _conversations;
  List<ThreadMessage> get thread => _thread;
  ChatConnectionStatus get connectionStatus => _connectionStatus;
  bool get isLoading => _isLoading;
  bool get isThreadLoading => _isThreadLoading;
  String? get error => _error;
  String? get threadError => _threadError;
  String? get sendError => _sendError;
  String? get activeThreadId => _repository.activeThreadId;

  /// What the server will accept as an attachment.
  ///
  /// Starts [ChatAttachmentCapabilities.disabled] and stays there until the
  /// server says otherwise. That default is the whole point: the previous
  /// behaviour was to assume attachments worked, which meant an API with no
  /// blob store configured showed an attach button whose every use failed with
  /// "upload failed, double tap to retry" and a retry that could never succeed.
  /// See docs/chat-attachments.md.
  ChatAttachmentCapabilities get attachmentCapabilities =>
      _attachmentCapabilities;
  ChatAttachmentCapabilities _attachmentCapabilities =
      ChatAttachmentCapabilities.disabled;

  /// Unread across every conversation — what the console's Messages tab badges.
  ///
  /// Derived rather than stored: a second counter kept in step by hand would
  /// drift from the rows the moment one of the several paths that change them
  /// (a live message, opening a thread, a reload) forgot to update it.
  int get totalUnread =>
      _conversations.fold(0, (sum, c) => sum + c.unreadCount);

  /// Everything a chat surface has to do once, at the moment it comes up.
  ///
  /// One method rather than three `unawaited(...)` calls at each shell, because
  /// the three have an ordering constraint that is invisible when they are
  /// written out separately: [ChatRepository.resumeAttachmentUploads] finishes
  /// by attempting a send, and a send needs this device's key pair to already
  /// be published.
  ///
  /// [ChatRepository.resumeAttachmentUploads] belongs here at all because its
  /// own documentation says it is "called alongside `prepareKeys`" and it never
  /// was — its only caller was the `onReconnected` listener, which does not
  /// fire on an initial connect. An app killed mid-PUT therefore left a row at
  /// `uploading` that nothing resumed, rendering a spinner that
  /// `ChatBubble` deliberately makes untappable, until a SignalR drop happened
  /// to occur.
  ///
  /// Never throws. Each part reports its own failure the way it already did:
  /// an unpublished key surfaces as messages the other side cannot read and is
  /// retried on the next visit, capabilities fall back to disabled, and a
  /// resume that fails leaves the row exactly as it found it.
  Future<void> prepareSession() async {
    unawaited(refreshAttachmentCapabilities());
    try {
      await _repository.prepareKeys();
      await _repository.resumeAttachmentUploads();
    } catch (_) {
      // Deliberately swallowed — see above.
    }
  }

  /// Asks the server what it will accept as an attachment.
  ///
  /// Never throws — [ChatRepository.attachmentCapabilities] already collapses
  /// every failure to `disabled`, so there is no error state to render here and
  /// nothing for a caller to catch.
  Future<void> refreshAttachmentCapabilities() async {
    final next = await _repository.attachmentCapabilities();
    if (next.enabled == _attachmentCapabilities.enabled &&
        next.maxImageBytes == _attachmentCapabilities.maxImageBytes &&
        next.maxVideoBytes == _attachmentCapabilities.maxVideoBytes &&
        next.retentionDays == _attachmentCapabilities.retentionDays) {
      return;
    }
    _attachmentCapabilities = next;
    notifyListeners();
  }

  /// Loads the conversation list for the list pane.
  Future<void> loadConversations() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _conversations = await _repository.getConversations();
      // Joins every conversation's hub group. Without it this device only ever
      // hears about the thread it has open, so no message could ever raise an
      // unread badge — the badge is for the conversation you are not in.
      await _repository.watchConversations(
        _conversations.map((c) => c.clientId),
      );
    } catch (_) {
      // Deliberately not left as an empty list: "no conversations" and "the
      // request failed" look identical on screen, and only one of them has a
      // retry that helps.
      _error = 'Could not load your conversations.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Opens (or switches to) [otherPartyId]'s thread: joins its hub group, loads
  /// the merged history, and subscribes to live messages.
  Future<void> openThread(String otherPartyId) async {
    _isThreadLoading = true;
    _threadError = null;
    _sendError = null;
    _thread = [];
    notifyListeners();

    try {
      // Inside the try, not ahead of it. Joining the hub group is a network call
      // and fails like one — and when it threw from out here the exception
      // escaped past the `finally`, pinning _isThreadLoading true for the rest of
      // the screen's life. Both thread bodies check that flag first, so every
      // later message repainted the loading skeleton instead of itself: chat
      // looked merely slow rather than broken, with no error and no retry.
      await _repository.openThread(otherPartyId);

      await _incomingSubscription?.cancel();
      _incomingSubscription = _repository
          .incomingFor(otherPartyId)
          .listen(_upsert);

      final loaded = await _repository.loadThread(otherPartyId);
      // A message can land between subscribing and the history returning.
      // Assigning `loaded` straight over `_thread` would silently swallow it, so
      // anything already here that history didn't include is kept.
      final live = _thread.where(
        (m) => !loaded.any((l) => l.messageId == m.messageId),
      );
      _thread = [...loaded, ...live]
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _markConversationRead(otherPartyId);
      // Asked on opening, not only when a send is held, so the notice is up
      // before the user writes anything.
      if (await _repository.peerKeyChanged(otherPartyId)) {
        _keyChanged.add(otherPartyId);
      }
    } catch (_) {
      _threadError = 'Could not load this conversation.';
    } finally {
      _isThreadLoading = false;
      notifyListeners();
    }
  }

  Future<void> closeThread() async {
    await _incomingSubscription?.cancel();
    _incomingSubscription = null;
    await _repository.closeThread();
    _thread = [];
    _threadError = null;
    _sendError = null;
    notifyListeners();
  }

  /// Sends [body], showing the bubble straight away rather than waiting for the
  /// server — a slow network shouldn't look like a dead send button.
  ///
  /// [attachment] is already sealed by the composer (see
  /// [ChatAttachmentSender.seal]) by the time it reaches here. An attachment
  /// with no caption is still a valid send — only a caption-less,
  /// attachment-less body is ignored.
  Future<void> sendMessage(
    String otherPartyId,
    String body, {
    SealedAttachmentResult? attachment,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty && attachment == null) return;

    _sendError = null;

    try {
      // Two updates on purpose: the first the moment the message is queued, the
      // second when the wire call settles. Same id both times, so _upsert
      // replaces rather than appends.
      final sent = await _repository.sendMessage(
        otherPartyId: otherPartyId,
        body: trimmed,
        attachment: attachment,
        onQueued: _upsert,
      );
      _upsert(sent);
    } catch (_) {
      // A failed *send* is already handled inside the repository, which keeps the
      // outbox row pending and hands back a bubble either way. Reaching here
      // means something upstream of the network broke — the local outbox write
      // itself, most likely — so there is no bubble and nothing queued.
      //
      // Left unhandled, that was silence: the composer cleared, no message
      // appeared, and nothing anywhere said why. It is the single worst failure a
      // messaging app has, so it gets a visible, dismissible strip of its own.
      //
      // Deliberately *not* _threadError: that replaces the whole list with a
      // full-screen error, which would throw away a perfectly good thread over
      // one message that didn't make it.
      _sendError = 'Message not sent. Check your connection and try again.';
      notifyListeners();
    }
  }

  /// Dismisses the send-failure strip. Also cleared by the next successful send.
  void clearSendError() {
    if (_sendError == null) return;
    _sendError = null;
    notifyListeners();
  }

  /// Retries one message the replay loop gave up on. Same path as a first send,
  /// so there is only ever one implementation of "get this message out".
  Future<void> retryMessage(String messageId) async {
    final retried = await _repository.retryMessage(
      messageId,
      onQueued: _upsert,
    );
    if (retried != null) _upsert(retried);
  }

  /// Adds a message, or replaces the one already there with the same id.
  ///
  /// Replacement is what settles a pending bubble to sent when its ack finally
  /// arrives — the same message, a later state, not a second bubble.
  ///
  /// A new message the server has goes where its time puts it, which for a
  /// live one is the end. Not always for one read after a join: it was sent
  /// while this device was outside the group, and a live message sent after
  /// the join can have arrived first (docs/sync-architecture.md §50). One
  /// the server doesn't have yet goes at the end: its time is this device's
  /// clock, which needn't agree with the server's.
  void _upsert(ThreadMessage message) {
    final index = _thread.indexWhere((m) => m.messageId == message.messageId);
    if (index == -1) {
      var at = _thread.length;
      if (message.status == ChatMessageStatus.sent) {
        while (at > 0 &&
            _thread[at - 1].timestamp.isAfter(message.timestamp)) {
          at--;
        }
      }
      _thread = [..._thread]..insert(at, message);
    } else {
      final next = [..._thread];
      next[index] = message;
      _thread = next;
    }
    notifyListeners();
  }

  /// Folds a newly arrived message into the conversation list: preview,
  /// timestamp, unread count, and the ordering those imply.
  ///
  /// Updated in place rather than by refetching the list. A refetch is a network
  /// round trip per message and would still race the next one; every field the
  /// row shows is already on the message.
  void _applyToConversations(ChatMessage message) {
    // A message names both sides of its pair, and exactly one of them is the
    // other party from this device's point of view — whichever one it has a row
    // for. That is the same trick ThreadMessage uses to decide `isMine`, and for
    // the same reason: this client has never been told its own user id.
    final index = _conversations.indexWhere(
      (c) => c.clientId == message.clientId || c.clientId == message.trainerId,
    );
    if (index == -1) return;

    final current = _conversations[index];
    final mine = message.senderId != current.clientId;
    final isOpen = _repository.activeThreadId == current.clientId;

    // Reading a thread you are looking at has to reach the server too, or the
    // badge comes back the next time the list is loaded. Fire-and-forget for the
    // same reason as in loadThread: a missed read is a stale badge, not a reason
    // to fail anything.
    if (isOpen && !mine) {
      unawaited(_repository.markRead(current.clientId).catchError((_) {}));
    }

    final next = [..._conversations];
    final counted = current.copyWith(
      unreadCount:
          (mine || isOpen) ? current.unreadCount : current.unreadCount + 1,
    );
    // Only a message at least as new as the row's last one becomes its
    // preview. One read after a join was sent before it, and a live message
    // sent after the join can arrive first; it still counts as unread.
    final last = current.lastMessageAt;
    // The preview is set through withPreview rather than copyWith, because null
    // has to mean "this one, and it is unreadable" here — copyWith reads a null
    // as "leave it alone", which would leave the *previous* message's text on the
    // row under the new message's timestamp.
    next[index] = last != null && message.sentAt.isBefore(last)
        ? counted
        : counted
              .copyWith(lastMessageAt: message.sentAt)
              .withPreview(message.body);

    // Same ordering the server uses, so a live update and a reload agree.
    next.sort(
      (a, b) => (b.lastMessageAt ?? DateTime(0)).compareTo(
        a.lastMessageAt ?? DateTime(0),
      ),
    );
    _conversations = next;
    notifyListeners();
  }

  void _markConversationRead(String otherPartyId) {
    final index = _conversations.indexWhere((c) => c.clientId == otherPartyId);
    if (index == -1 || _conversations[index].unreadCount == 0) return;

    final next = [..._conversations];
    next[index] = next[index].copyWith(unreadCount: 0);
    _conversations = next;
  }

  @override
  void dispose() {
    _incomingSubscription?.cancel();
    _statusSubscription?.cancel();
    _inboxSubscription?.cancel();
    _keyChangeSubscription?.cancel();
    _repository.dispose();
    super.dispose();
  }
}
