import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:signalr_hub/signalr_client.dart';

import 'package:ForgeForm/core/network/api_pinning.dart';
import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/token_refresh_service.dart';
import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/feature/chat/data/chat_api.dart';
import 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_message.dart';

/// [ChatSignalRClient] over the `signalr_hub` package.
///
/// The package choice is load-bearing and worth recording: the more popular
/// `signalr_netcore` imports `dart:io` unconditionally in its WebSocket
/// transport, so it cannot compile for web — and the Trainer Console is
/// delivered as a web app. `signalr_hub` conditional-imports its transport
/// (`dart.library.js_interop` vs `dart.library.io`), which is what makes one
/// codebase work in a browser and on a phone.
///
/// Everything below is protocol plumbing. The outbox, replay and dedup rules
/// live in ChatRepository — see chat-flutter-roadmap.md §3.
class SignalRHubChatClient implements ChatSignalRClient {
  final String baseUrl;

  /// Whether each connection joins the calling trainer's live-updates group
  /// (`JoinTrainerGroup`), so it hears `ClientDataChanged`. True only for the
  /// Trainer Console's socket: a trainer's own trainee-app connection must not
  /// receive every client's events just to ignore them.
  ///
  /// A group is joined per connection id, and every connect gets a new one —
  /// the first, SignalR's own automatic reconnect, and a fresh start after a
  /// close — so it is joined again after each, as the conversation groups
  /// are ([_conversations]). See `docs/sync-architecture.md`, part four.
  final bool joinTrainerGroup;

  final HubConnection Function(String url, AccessTokenFactory accessToken)
  _buildConnection;
  final Duration Function(int attempt) _restartDelay;
  final Future<String?> Function() _fetchHubTicket;

  /// Whether the handshake carries a hub ticket rather than the access token:
  /// true in a browser, the one place the package puts the token in a URL.
  final bool _useHubTicket;
  final Future<String?> Function() _readAccessToken;
  final Logger _logger = Logger();

  HubConnection? _connection;

  /// The in-flight [connect] call, so the fire-and-forget call sites and the
  /// first `joinGroup`/`send` converge on one handshake instead of racing it.
  /// Cleared on failure so a later attempt can start a fresh one.
  Future<void>? _connecting;

  /// The next fresh start, while the connection is down and nobody has asked
  /// for it yet — see [_scheduleRestart].
  Timer? _restartTimer;
  int _restartAttempt = 0;

  /// Set when a connection closes or a start fails, so the next start that
  /// succeeds is reported as a reconnect: whatever was sent meanwhile went to
  /// nobody, and whoever listens has to catch up.
  bool _lostConnection = false;

  /// Bumped by [disconnect], so a start still in flight when it was called
  /// knows it has been let go of.
  int _generation = 0;

  /// Set by [disconnect] and cleared by [connect]: a connection closed on
  /// purpose is not started again behind the caller's back.
  bool _stopped = false;

  /// The conversation groups this client wants to be in: every id asked for
  /// through [joinGroup], until [leaveGroup] or a refusal takes it out.
  /// Nothing else does — not a failed join, not the connection being down.
  ///
  /// ChatRepository joins a conversation once and counts on staying in it.
  /// A group belongs to a connection id, though, and a reconnect is a new id
  /// in no group at all, so these are joined again after every connect, with
  /// the trainer group. They used to be joined once, and after SignalR's own
  /// reconnect or a fresh start every client's messages went to an id that
  /// no longer existed: sends recovered, receives never did.
  ///
  /// It used to hold only what had been joined, too: an id went in once the
  /// connection was up and came out again if its join failed. A conversation
  /// opened while SignalR was reconnecting failed its join and was
  /// forgotten, and that client's messages stopped arriving, with nothing on
  /// screen to say so.
  final Set<String> _conversations = {};

  /// Which connect the joins in flight belong to. Moved on whenever the
  /// connection id they join for goes — a reconnect starting, a close, a
  /// disconnect — so a join answered or retried after that is recognised as
  /// being for an id that no longer exists.
  int _joinRound = 0;

  /// The connection this round's joins are made on. Null until they start
  /// — after the connection is up, its listeners have had their turn and
  /// the outbox has been replayed ([beforeRejoining]) — and again once its
  /// id has gone.
  HubConnection? _joinConnection;

  /// The conversations joined on this round's connection id, and those
  /// whose join is in flight.
  final Set<String> _joined = {};
  final Set<String> _joining = {};

  /// The trainer group's join on this round's connection id: done, or in
  /// flight.
  bool _trainerJoined = false;
  bool _trainerJoining = false;

  /// The next attempt at the joins that failed, and how many came before it.
  Timer? _joinRetry;
  int _joinAttempt = 0;

  /// Gathers the [joinGroup] calls made together — `watchConversations`
  /// makes one per conversation — into one `JoinConversations`.
  Timer? _joinBatch;

  /// Registered by [beforeRejoining].
  Future<void> Function()? _beforeRejoining;

  /// Set when a connection that came back after a drop starts its joins,
  /// and cleared by the first trainer-group join on it that fails, which is
  /// reported on [trainerGroupJoinFailed]. The attempts after that one are
  /// retries of the same join, and a join that succeeds is the last attempt.
  bool _joinFailureToSay = false;

  final _incoming = StreamController<ChatMessage>.broadcast();
  final _reconnected = StreamController<void>.broadcast();
  final _status = StreamController<ChatConnectionStatus>.broadcast();
  final _clientDataChanged =
      StreamController<Map<String, dynamic>>.broadcast();
  final _trainerGroupJoined = StreamController<void>.broadcast();
  final _trainerGroupJoinFailed = StreamController<void>.broadcast();
  final _conversationsJoined = StreamController<List<String>>.broadcast();

  SignalRHubChatClient({
    String? baseUrl,
    this.joinTrainerGroup = false,
    @visibleForTesting
    HubConnection Function(String url, AccessTokenFactory accessToken)?
    buildConnection,
    @visibleForTesting Duration Function(int attempt)? restartDelay,
    @visibleForTesting Future<String?> Function()? fetchHubTicket,
    @visibleForTesting Future<String?> Function()? readAccessToken,
    @visibleForTesting bool useHubTicket = kIsWeb,
  }) : _useHubTicket = useHubTicket,
       baseUrl = baseUrl ?? serverUrlDefault,
       _buildConnection = buildConnection ?? _buildHubConnection,
       _restartDelay = restartDelay ?? restartDelayFor,
       // Built on use: `ChatApi` resolves the registered `ApiClient`, which a
       // client constructed before sign-in (or in a test) has no business
       // needing yet.
       _fetchHubTicket = fetchHubTicket ?? (() => ChatApi().fetchHubTicket()),
       _readAccessToken = readAccessToken ?? _storedAccessToken;

  /// How long to wait before the [attempt]th fresh start (counted from 0)
  /// after the connection closed for good: 5 s, then doubling, capped at a
  /// minute. A group join that failed is tried again on the same backoff.
  ///
  /// It starts where SignalR's own automatic reconnect leaves off — that one
  /// tries at 0, 2, 10 and 30 s and then closes — and the cap keeps a console
  /// left open through a long outage at one handshake a minute.
  static Duration restartDelayFor(int attempt) =>
      Duration(seconds: math.min(60, 5 * (1 << math.min(attempt, 4))));

  static HubConnection _buildHubConnection(
    String url,
    AccessTokenFactory accessToken,
  ) => HubConnectionBuilder()
      .withUrl(
        url,
        options: HttpConnectionOptions(
          accessTokenFactory: accessToken,
          // Pinned like every other API connection on a phone; null (the
          // package's own) everywhere else. See
          // docs/device-encryption-and-pinning.md §2.
          webSocketChannelFactory: apiWebSocketFactory(Uri.parse(url)),
        ),
      )
      .withAutomaticReconnect()
      .build();

  /// What the handshake authenticates with: in a browser, a fresh hub ticket.
  ///
  /// `Program.cs` lifts the JWT off `?access_token=` for `/hubs/chat` because a
  /// browser WebSocket handshake cannot carry an Authorization header, and a
  /// URL ends up in Cloud Run's request log. The access token there was an
  /// hour of the whole API for anyone who could read the log; a ticket is a
  /// minute of opening this one hub (FF-SEC-010). The package calls this
  /// factory per connection *and* per reconnect (twice each: the negotiate
  /// and the socket), so every handshake gets its own ticket.
  ///
  /// Off the web the package sends the token as an `Authorization` header
  /// (`web_socket_transport.dart` in `signalr_hub`), which no log keeps, so a
  /// phone sends its access token there as before and spends no request on a
  /// ticket.
  ///
  /// The ticket is asked for through the app's `ApiClient`, so an expired
  /// access token is refreshed first and a dead session is refused locally,
  /// like any request. An API older than the endpoint answers 404, and then
  /// the access token is sent as before; any other failure throws, and the
  /// connect fails and backs off as a refused handshake does. See
  /// `docs/chat-key-continuity.md` §8.
  /// The stored token, once a renewal in flight has landed: a restored
  /// session renews behind the first frame (docs/startup-performance.md), and
  /// the token stored until then has expired, so the negotiate would 401 and
  /// the connection would wait out a backoff.
  static Future<String?> _storedAccessToken() async {
    await TokenRefreshService.instance.settled;
    return SecureTokenStorage.getToken();
  }

  Future<String> _accessToken() async {
    if (_useHubTicket) {
      final ticket = await _fetchHubTicket();
      if (ticket != null) return ticket;
    }
    return await _readAccessToken() ?? '';
  }

  /// Opens the connection, or joins the one already being opened.
  ///
  /// Callers may fire this and forget it — both surfaces do, so the console can
  /// paint its roster while the socket comes up. That is only safe because every
  /// method that needs the connection awaits [_ready] first, so "connect hasn't
  /// finished yet" is a wait rather than a failure.
  ///
  /// A call made while a fresh start is waiting out its backoff starts it now:
  /// someone needs the connection, and the wait was only there so a server
  /// that is down isn't asked every second.
  @override
  Future<void> connect() {
    _stopped = false;
    if (_connection != null) return Future<void>.value();
    _restartTimer?.cancel();
    _restartTimer = null;
    // The cached future is the `whenComplete` chain, not `_openConnection()`'s
    // own: clearing the field from inside that method's `finally` would run
    // before `??=` had stored it if it ever threw ahead of its first await,
    // leaving a permanently-failed future cached in its place.
    return _connecting ??= _openConnection().whenComplete(
      () => _connecting = null,
    );
  }

  Future<void> _openConnection() async {
    final generation = _generation;
    final connection = _buildConnection(
      '${baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'}hubs/chat',
      _accessToken,
    );

    connection.on('ReceiveMessage', _onReceiveMessage);
    connection.on('ClientDataChanged', _onClientDataChanged);

    connection.onreconnecting(({Object? error}) {
      if (!identical(_connection, connection)) return;
      // The connection id goes now, and every group with it.
      _stopJoins();
      _emitStatus(ChatConnectionStatus.reconnecting);
    });

    // SignalR's own reconnect: the same object, but a new connection id, and
    // so none of the groups the old one was in.
    connection.onreconnected(({String? connectionId}) {
      if (!identical(_connection, connection)) return;
      _up(connection, cameBack: true);
    });

    connection.onclose(({Object? error}) => _onClosed(connection));

    try {
      // Assigned only once the handshake has actually succeeded. Setting it
      // first left a failed start() behind a non-null field that connect()'s
      // own guard then refused to rebuild, so one bad token or CORS response
      // killed chat for the lifetime of the widget with nothing on screen to
      // say why.
      // Inside withApiHttp so the negotiate request and the fallback
      // transports, which signalr_hub makes its own HTTP clients for, are
      // pinned too.
      await withApiHttp(Uri.parse(baseUrl), connection.start);
    } catch (_) {
      if (generation == _generation) {
        _lostConnection = true;
        _emitStatus(ChatConnectionStatus.disconnected);
        _scheduleRestart();
      }
      rethrow;
    }

    // Let go of by disconnect() while it was starting.
    if (generation != _generation) {
      unawaited(connection.stop());
      return;
    }
    _connection = connection;
    _restartAttempt = 0;
    final cameBack = _lostConnection;
    _lostConnection = false;
    _up(connection, cameBack: cameBack);
  }

  /// The connection is up — the first time, after SignalR's own reconnect,
  /// or on a fresh start after a close — and says so at once.
  ///
  /// Chat on it waits for nothing else: [connect] resolves, and every call
  /// waiting in [_ready] goes ahead, as soon as the handshake is done. The
  /// groups this connection should be in are joined after that, and nobody
  /// who only wants to send a message waits on them. Whoever needs a group
  /// joined before it acts listens for that instead: the console reads again
  /// on [trainerGroupJoined], not on the status.
  ///
  /// It used to join first, so every chat call inherited a round trip and
  /// the server's licence query before it could start.
  void _up(HubConnection connection, {required bool cameBack}) {
    _emitStatus(ChatConnectionStatus.connected);
    // Emitted after the status so a listener that reacts to both sees a
    // live connection first.
    if (cameBack && !_reconnected.isClosed) _reconnected.add(null);

    _stopJoins();
    unawaited(_startJoins(connection, _joinRound, cameBack: cameBack));
  }

  /// Starts this round's joins once everything that should reach the server
  /// ahead of them has been sent.
  ///
  /// ASP.NET Core SignalR runs one hub call per connection at a time, in the
  /// order they arrive, so "chat waits for no join" held on this side only.
  /// The joins were sent the moment the connection was up, and a message
  /// sent after them queued behind a `JoinClientGroup` per conversation and
  /// the trainer group's licence check. Now the joins wait for two things:
  ///
  /// - a turn of the event loop, so every call that was waiting for the
  ///   connection ([_ready]) and every listener of the status and of
  ///   [onReconnected] has sent what it had to;
  /// - after a reconnect, the outbox replay ([beforeRejoining]), which reads
  ///   the outbox before it sends — on a phone from a background isolate,
  ///   in a browser through a worker — and so would still be behind a turn.
  Future<void> _startJoins(
    HubConnection connection,
    int round, {
    required bool cameBack,
  }) async {
    await Future<void>.delayed(Duration.zero);
    final replay = _beforeRejoining;
    if (cameBack && replay != null) {
      try {
        await replay();
      } catch (e, stackTrace) {
        _logger.w('The outbox replay failed', error: e, stackTrace: stackTrace);
      }
    }
    if (round != _joinRound) return;
    _joinConnection = connection;
    _joinFailureToSay = cameBack;
    _joinWanted();
  }

  /// Joins whatever this client wants to be in and this round's connection
  /// id is not in yet, nor joining: every wanted conversation in one
  /// `JoinConversations`, then the trainer group.
  ///
  /// Chat comes first, and the order they are sent is the order the server
  /// runs them in. One call for every conversation rather than one each:
  /// the server resolves them in one query, and a send behind them waits
  /// for two calls, not one per client on the roster.
  void _joinWanted() {
    _joinBatch?.cancel();
    _joinBatch = null;
    final connection = _joinConnection;
    if (connection == null) return;
    final round = _joinRound;

    final conversations = _conversations.difference(_joined).difference(
      _joining,
    );
    if (conversations.isNotEmpty) {
      _joining.addAll(conversations);
      unawaited(_joinConversations(connection, round, conversations));
    }
    if (joinTrainerGroup && !_trainerJoined && !_trainerJoining) {
      _trainerJoining = true;
      unawaited(_joinTrainerGroup(connection, round));
    }
  }

  /// `JoinConversations` answers with the ids it refused — no Active
  /// relationship — and joins the rest. A refusal is an answer: the id is
  /// no longer wanted, and is never asked about again. A throw is a passing
  /// failure, and the whole batch is tried again.
  ///
  /// The per-conversation join this replaced could not tell the two apart.
  /// A relationship ended while the console was open was retried every
  /// minute for as long as the console stayed open.
  Future<void> _joinConversations(
    HubConnection connection,
    int round,
    Set<String> ids,
  ) async {
    final Object? answer;
    try {
      answer = await connection.invoke(
        'JoinConversations',
        args: [ids.toList()],
      );
    } catch (e, stackTrace) {
      if (round != _joinRound) return;
      _joining.removeAll(ids);
      _logger.w(
        'JoinConversations failed; it is tried again unless the connection '
        'has gone',
        error: e,
        stackTrace: stackTrace,
      );
      _retryJoins();
      return;
    }
    if (round != _joinRound) return;
    _joining.removeAll(ids);
    final refused = {
      for (final id in answer is List ? answer : const <Object?>[])
        '$id'.toLowerCase(),
    };
    final joined = <String>[];
    for (final id in ids) {
      if (refused.contains(id.toLowerCase())) {
        _conversations.remove(id);
        _logger.w(
          'The server refused to join the conversation with $id; it is not '
          'asked again',
        );
      } else if (_conversations.contains(id)) {
        _joined.add(id);
        joined.add(id);
      }
    }
    // Said once the join has answered, so a read made on it can miss
    // nothing: a message sent before the join is in that read, and one sent
    // after it arrives live (docs/sync-architecture.md §50).
    if (joined.isNotEmpty && !_conversationsJoined.isClosed) {
      _conversationsJoined.add(joined);
    }
  }

  /// The server's `JoinTrainerGroup` throws when it could not add the
  /// connection, and returns normally when it did — or when the caller holds
  /// no licence, in which case there is nothing to add. So a throw means try
  /// again, and a return means done. Without the retry, one transient
  /// failure left the console out of its group until the socket happened to
  /// reconnect: no live updates, with chat working and nothing to say so.
  ///
  /// Every join that succeeds is reported ([trainerGroupJoined]), and on a
  /// connection that came back, so is the first attempt if it fails
  /// ([trainerGroupJoinFailed]).
  Future<void> _joinTrainerGroup(HubConnection connection, int round) async {
    try {
      await connection.invoke('JoinTrainerGroup');
    } catch (e, stackTrace) {
      if (round != _joinRound) return;
      _trainerJoining = false;
      _logger.w(
        'JoinTrainerGroup failed; it is tried again unless the connection '
        'has gone',
        error: e,
        stackTrace: stackTrace,
      );
      if (_joinFailureToSay) {
        _joinFailureToSay = false;
        if (!_trainerGroupJoinFailed.isClosed) {
          _trainerGroupJoinFailed.add(null);
        }
      }
      _retryJoins();
      return;
    }
    if (round != _joinRound) return;
    _trainerJoining = false;
    _trainerJoined = true;
    if (!_trainerGroupJoined.isClosed) _trainerGroupJoined.add(null);
  }

  /// Tries the joins that failed again after a backoff, until each has
  /// succeeded or the connection id it was for has gone: a new connect
  /// starts its own round, and ends this one ([_stopJoins]).
  void _retryJoins() {
    if (_joinRetry != null) return;
    _joinRetry = Timer(_restartDelay(_joinAttempt++), () {
      _joinRetry = null;
      _joinWanted();
    });
  }

  /// Forgets the joins made for the connection id that just went: none in
  /// flight is taken as done, none is tried again, and every wanted group
  /// is joined afresh by the next connect.
  void _stopJoins() {
    _joinRound++;
    _joinConnection = null;
    _joined.clear();
    _joining.clear();
    _trainerJoined = false;
    _trainerJoining = false;
    _joinRetry?.cancel();
    _joinRetry = null;
    _joinAttempt = 0;
    _joinBatch?.cancel();
    _joinBatch = null;
  }

  /// SignalR's automatic reconnect gave up, or the connection closed under us.
  ///
  /// This used to leave the dead connection in [_connection], so [connect]
  /// returned early for the rest of the session and nothing — no chat send,
  /// no `ClientDataChanged` — reached this device again. A close asked for by
  /// [disconnect] has already let go of the connection, and is ignored here.
  void _onClosed(HubConnection connection) {
    if (!identical(_connection, connection)) return;
    _connection = null;
    _lostConnection = true;
    _stopJoins();
    _emitStatus(ChatConnectionStatus.disconnected);
    _scheduleRestart();
  }

  /// Starts afresh after [restartDelayFor], unless something asks sooner.
  void _scheduleRestart() {
    if (_stopped || _restartTimer != null || _status.isClosed) return;
    _restartTimer = Timer(_restartDelay(_restartAttempt++), () {
      _restartTimer = null;
      // A failure schedules the next attempt itself.
      unawaited(connect().catchError((Object _) {}));
    });
  }

  void _emitStatus(ChatConnectionStatus status) {
    if (!_status.isClosed) _status.add(status);
  }

  /// Closes the connection and stops any fresh start from being scheduled,
  /// until the next [connect].
  @override
  Future<void> disconnect() async {
    _stopped = true;
    _generation++;
    _restartTimer?.cancel();
    _restartTimer = null;
    _stopJoins();
    final connection = _connection;
    _connection = null;
    _connecting = null;
    if (connection == null) return;
    await connection.stop();
    _emitStatus(ChatConnectionStatus.disconnected);
  }

  /// Records that this client wants [otherPartyId]'s conversation group, and
  /// keeps it in it across reconnects ([_conversations]).
  ///
  /// Recorded at once, whatever the connection is doing. If its joins have
  /// started, this one goes out with any others asked for in the same turn;
  /// if not, the connect that is coming joins it with everything else, and
  /// one that isn't coming is asked for, as a send would.
  @override
  Future<void> joinGroup(String otherPartyId) async {
    if (!_conversations.add(otherPartyId)) return;
    if (_joinConnection != null) {
      _joinBatch ??= Timer(Duration.zero, _joinWanted);
    } else if (_connection == null) {
      unawaited(connect().catchError((Object _) {}));
    }
  }

  /// Stops wanting [otherPartyId]'s conversation group, and leaves it if
  /// this connection id is in it, or may be.
  @override
  Future<void> leaveGroup(String otherPartyId) async {
    _conversations.remove(otherPartyId);
    // Both removed: a join still in flight may land before the leave, and
    // one asked for again must be sent again, after it.
    final joined = _joined.remove(otherPartyId);
    final joining = _joining.remove(otherPartyId);
    final connection = _joinConnection;
    if (connection == null || !(joined || joining)) return;
    await connection.invoke('LeaveClientChat', args: [otherPartyId]);
  }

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
    // Positional order is the hub's, not this method's:
    // SendMessageV2(Guid clientId, string body, Guid messageId, string? iv,
    //               int encryptionVersion, IReadOnlyList<Guid>? attachmentIds).
    //
    // SignalR matches these by position and nothing checks the names, so a
    // reordering here is a runtime type error at best and a message stored with
    // its IV in the body at worst. Always SendMessageV2, never the original
    // 5-argument SendMessage — that method still exists only so an
    // already-shipped build with no knowledge of attachments keeps working;
    // this client always knows, so it always uses the current RPC.
    final ack = await (await _ready()).invoke(
      'SendMessageV2',
      args: [
        otherPartyId,
        body,
        messageId,
        iv,
        encryptionVersion,
        attachmentIds,
      ],
    );

    if (ack == null) {
      throw StateError('SendMessageV2 returned no acknowledgement.');
    }
    return ChatMessage.fromJson(_asJson(ack));
  }

  @override
  Stream<ChatMessage> get incomingMessages => _incoming.stream;

  @override
  Stream<void> get onReconnected => _reconnected.stream;

  @override
  Stream<List<String>> get conversationsJoined => _conversationsJoined.stream;

  @override
  Stream<ChatConnectionStatus> get connectionStatus => _status.stream;

  /// The hub's `ClientDataChanged` events, as sent: `{clientId, areas}`.
  ///
  /// Not chat, and so not on [ChatSignalRClient]. It rides this connection
  /// because the Trainer Console already holds it open for as long as the
  /// console is open, and a second socket for a few bytes an hour would double
  /// what the console keeps open against the API. Left as JSON: the console
  /// owns what the event means (`ClientDataChange`), and this layer only
  /// carries it. Only a connection made with [joinTrainerGroup] receives any.
  /// See `docs/sync-architecture.md`, part four.
  Stream<Map<String, dynamic>> get clientDataChanges =>
      _clientDataChanged.stream;

  /// Fires each time the trainer group is joined: on the first connect,
  /// after SignalR's own reconnect, after a fresh start, and when a join that
  /// failed succeeds on a retry.
  ///
  /// The console reads everything it shows again on this, and it is emitted
  /// only once the join has succeeded, so nothing can fall between the two:
  /// a change committed before the join is in that read, and one committed
  /// after it arrives as an event. Reading again on the status instead read
  /// while the connection might still be outside the group.
  ///
  /// The first connect's join included. It used to be left out, on the
  /// reasoning that it lands while the console makes its first reads anyway,
  /// but a change committed after a pane's first read and before the join
  /// reached neither (`docs/sync-architecture.md` §55).
  Stream<void> get trainerGroupJoined => _trainerGroupJoined.stream;

  /// Fires when the first attempt to join the trainer group on a connection
  /// that came back after a drop fails. Once per such connection: the
  /// attempts after it are retries of the same join.
  ///
  /// The console reads everything again on this too. It reads again when the
  /// join succeeds, but a join the server keeps refusing would otherwise
  /// leave it showing what it read before the drop for as long as that
  /// lasted, with nothing to catch it up but a change of focus.
  Stream<void> get trainerGroupJoinFailed => _trainerGroupJoinFailed.stream;

  void _onReceiveMessage(List<Object?>? arguments) {
    final payload = arguments?.isNotEmpty == true ? arguments!.first : null;
    if (payload == null) return;
    _incoming.add(ChatMessage.fromJson(_asJson(payload)));
  }

  void _onClientDataChanged(List<Object?>? arguments) {
    final payload = arguments?.isNotEmpty == true ? arguments!.first : null;
    if (payload is! Map) return;
    _clientDataChanged.add(_asJson(payload));
  }

  /// The JSON hub protocol hands back plain decoded JSON, which arrives as a
  /// `Map` of uncertain generic type depending on how it was decoded — copying
  /// it into a `Map<String, dynamic>` avoids a cast error at the call site.
  static Map<String, dynamic> _asJson(Object value) =>
      Map<String, dynamic>.from(value as Map);

  /// The connection, opening one or waiting for one already opening.
  ///
  /// Both call sites start the socket with `unawaited(connect())` so the rest of
  /// the screen can render, which used to mean the first tap on a conversation
  /// raced the handshake and threw. Awaiting it here turns that race into a short
  /// wait.
  ///
  /// It doubles as the reconnect path: a failed attempt leaves both fields null,
  /// so the retry action in the thread's error state opens a fresh socket rather
  /// than hitting the same dead object again. A connect that fails throws its own
  /// error, not a generic "call connect() first" that says nothing about why.
  Future<HubConnection> _ready() async {
    await connect();

    final connection = _connection;
    if (connection == null) {
      throw StateError('The chat connection is not available.');
    }
    return connection;
  }

  Future<void> dispose() async {
    await disconnect();
    await _incoming.close();
    await _reconnected.close();
    await _status.close();
    await _clientDataChanged.close();
    await _trainerGroupJoined.close();
    await _trainerGroupJoinFailed.close();
    await _conversationsJoined.close();
  }
}
