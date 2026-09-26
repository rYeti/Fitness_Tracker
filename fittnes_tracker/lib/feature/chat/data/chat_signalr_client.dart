import 'package:ForgeForm/feature/chat/domain/models/chat_message.dart';

/// Where the connection currently is, as far as the UI needs to care.
///
/// Lives with the transport rather than the provider because the transport is
/// what actually knows — the provider only mirrors it onto the screen.
enum ChatConnectionStatus { connected, reconnecting, disconnected }

/// Wire protocol only — no outbox/business logic here, that's
/// [ChatRepository]'s job (chat-flutter-roadmap.md §3/§4). Matches
/// `FitTracker.Api/Hubs/ChatHub.cs`'s chat RPCs + its group-broadcast
/// `ReceiveMessage` event.
///
/// Kept as an interface for two reasons. The obvious one: the SignalR package
/// is replaceable without touching anything else. The one that pays off daily:
/// the states this feature has to get right — a send that never resolves, an
/// ack lost after the server stored the message, a reconnect at an exact moment
/// — cannot be produced on demand against a real socket, but are one line each
/// against a fake implementing this.
abstract class ChatSignalRClient {
  /// Opens the hub connection with the JWT as `?access_token=` (WebSocket
  /// transport can't set headers — see CLAUDE.md's existing note on this).
  Future<void> connect();

  /// Closes the connection. Called when the last chat surface goes away, not on
  /// every thread switch — [leaveGroup] handles that.
  Future<void> disconnect();

  /// Asks to be in [otherPartyId]'s conversation group, from now until
  /// [leaveGroup].
  ///
  /// Recorded at once, whatever state the connection is in, and completes
  /// then: the transport joins it as soon as the connection is up, and again
  /// on every later connect, since a group belongs to a connection id. A
  /// join that fails for a passing reason is tried again; one the server
  /// refuses — no Active relationship — is dropped and not asked again.
  Future<void> joinGroup(String otherPartyId);

  Future<void> leaveGroup(String otherPartyId);

  /// Runs [work] each time the connection comes back after a drop, once it
  /// is up and before any group is joined on it again. The outbox replay
  /// goes here.
  ///
  /// ASP.NET Core SignalR runs one hub call per connection at a time, in the
  /// order they arrive, so a send made after the joins waits behind them.
  /// Messages the user wrote while the connection was down go out first.
  void beforeRejoining(Future<void> Function() work);

  /// Sends one message and awaits its ack (the persisted `ChatMessageDto`
  /// SendMessageAsync returns) or throws/times out on failure — the caller
  /// (repository) decides what "no ack" means, this layer just reports it.
  ///
  /// [body] is already ciphertext by the time it gets here, and [iv] and
  /// [encryptionVersion] are what make it readable again. This layer does not
  /// encrypt: it would need key material, and the whole point of keeping it thin
  /// is that it holds nothing but the connection.
  ///
  /// [otherPartyId] is the client's id when a trainer sends and the trainer's id
  /// when a client does; the hub resolves which side the caller is on.
  ///
  /// [attachmentIds] references attachments already uploaded via
  /// `ChatAttachmentApi.mintUpload` — null or empty for an ordinary text
  /// message. Always sent through the hub's `SendMessageV2` RPC, never the
  /// original 5-argument `SendMessage`: SignalR binds by position *and*
  /// arity, so a 6th argument on the original method would break every
  /// invocation rather than degrade for it. See docs/chat-attachments.md §A.4.
  Future<ChatMessage> send({
    required String otherPartyId,
    required String messageId,
    required String body,
    required String? iv,
    required int encryptionVersion,
    List<String>? attachmentIds,
  });

  /// Broadcast stream — every `ReceiveMessage` for a joined group, including
  /// the sender's own messages (see roadmap §4's dedup note: a sent message
  /// arrives here *in addition to* send()'s ack return value).
  Stream<ChatMessage> get incomingMessages;

  /// Fires when the underlying connection re-establishes after a drop.
  Stream<void> get onReconnected;

  /// The conversations whose group the connection has just joined, on the
  /// first join or again after a reconnect.
  ///
  /// A message sent to a group this connection was not yet in went to
  /// nobody here, and only a read can bring it: ChatRepository reads each
  /// of these conversations again.
  Stream<List<String>> get conversationsJoined;

  /// Connection state for the "reconnecting…" banner.
  Stream<ChatConnectionStatus> get connectionStatus;
}
