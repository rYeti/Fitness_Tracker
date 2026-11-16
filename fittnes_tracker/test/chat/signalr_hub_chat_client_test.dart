import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signalr_hub/signalr_client.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/feature/chat/data/chat_signalr_client.dart';
import 'package:ForgeForm/feature/chat/data/signalr_hub_chat_client.dart';
import 'package:ForgeForm/feature/chat/domain/chat_crypto.dart';

import 'fakes.dart';

/// The connection's own lifecycle: which groups it joins on every connect,
/// in what order, and after what; that chat never waits for them; that a
/// join that fails is tried again and one that is refused is not; and
/// starting afresh after SignalR's automatic reconnect gives up. See
/// `docs/sync-architecture.md`, part four.
///
/// Each test was run with the rule it pins taken out, and failed there.

/// Lets timers of zero delay and the microtasks after them run.
Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Encrypts after a moment rather than at once, as WebCrypto does, and as
/// anything does that reads the outbox from a background isolate: the
/// replay's send is then not ready within a turn of the event loop.
class _SlowCrypto extends FakeChatCrypto {
  @override
  Future<EncryptedBody> encrypt({
    required String otherPartyId,
    required String plaintext,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return super.encrypt(otherPartyId: otherPartyId, plaintext: plaintext);
  }
}

void main() {
  late FakeHubServer server;
  late List<ChatConnectionStatus> statuses;
  late int reconnects;
  late int joins;
  late int joinFailures;

  SignalRHubChatClient client({
    bool joinTrainerGroup = true,
    Duration Function(int attempt)? restartDelay,
  }) {
    final built = SignalRHubChatClient(
      baseUrl: 'https://api.test',
      joinTrainerGroup: joinTrainerGroup,
      buildConnection: server.build,
      restartDelay: restartDelay ?? (_) => Duration.zero,
    );
    built.connectionStatus.listen(statuses.add);
    built.onReconnected.listen((_) => reconnects++);
    built.trainerGroupJoined.listen((_) => joins++);
    built.trainerGroupJoinFailed.listen((_) => joinFailures++);
    addTearDown(built.dispose);
    return built;
  }

  setUp(() {
    server = FakeHubServer();
    statuses = [];
    reconnects = 0;
    joins = 0;
    joinFailures = 0;
  });

  group('the trainer group', () {
    test('is joined once the connection is up', () async {
      await client().connect();
      await _settle();

      expect(server.hubs.single.invoked, ['JoinTrainerGroup']);
      expect(statuses, [ChatConnectionStatus.connected]);
    });

    test('is joined again after SignalR reconnects', () async {
      await client().connect();
      await _settle();
      final hub = server.hubs.single;

      // A reconnect is a new connection id, which is in no group at all.
      hub.reconnect();
      await _settle();

      expect(hub.invoked, ['JoinTrainerGroup', 'JoinTrainerGroup']);
      expect(statuses.last, ChatConnectionStatus.connected);
      expect(reconnects, 1);
    });

    test('is joined on the fresh connection after a close', () async {
      await client().connect();
      await _settle();

      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs, hasLength(2));
      expect(server.hubs.last.invoked, ['JoinTrainerGroup']);
    });

    test('is never joined by a connection that is not the console\'s', () async {
      final trainee = client(joinTrainerGroup: false);
      await trainee.connect();
      await _settle();
      server.hubs.single.reconnect();
      await _settle();
      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs, hasLength(2));
      for (final hub in server.hubs) {
        expect(hub.invoked, isEmpty);
      }
    });

    test('is announced as joined on every connect, the first included', () async {
      await client().connect();
      await _settle();
      // A change committed after the console's first reads and before this
      // join sent its event to nobody here, so the console reads on it too.
      expect(joins, 1, reason: 'the first connect');

      server.hubs.single.reconnect();
      await _settle();
      expect(joins, 2, reason: 'SignalR\'s own reconnect');

      server.hubs.single.giveUp();
      await _settle();
      expect(joins, 3, reason: 'a fresh start after a close');
      expect(joinFailures, 0);
    });

    test('is announced as joined only once the join has succeeded', () async {
      await client().connect();
      await _settle();
      final join = Completer<void>();
      server.hold['JoinTrainerGroup'] = join;

      server.hubs.single.reconnect();
      await _settle();
      // Anyone reading again because of this must read with the events
      // already flowing, so nobody hears of it while the join is in flight.
      expect(joins, 1);

      join.complete();
      await _settle();
      expect(joins, 2);
    });

    test('whose first join fails after a reconnect says so once, then '
        'announces the join', () async {
      await client().connect();
      await _settle();
      server.failNext['JoinTrainerGroup'] = 3;

      server.hubs.single.reconnect();
      await _settle();

      expect(server.hubs.single.invoked, List.filled(5, 'JoinTrainerGroup'));
      expect(joinFailures, 1, reason: 'the first attempt, not its retries');
      expect(joins, 2);
    });

    test('whose first join fails on the first connect does not say so', () async {
      server.failNext['JoinTrainerGroup'] = 1;
      await client().connect();
      await _settle();

      // The console is making its first reads; the join reads again once it
      // succeeds.
      expect(joinFailures, 0);
      expect(joins, 1);
    });
  });

  group('chat', () {
    test('does not wait for the trainer group to be joined', () async {
      final join = Completer<void>();
      server.hold['JoinTrainerGroup'] = join;
      final chat = client();

      var connected = false;
      unawaited(chat.connect().then((_) => connected = true));
      await _settle();

      expect(server.hubs.single.invoked, ['JoinTrainerGroup']);
      expect(connected, isTrue, reason: 'connect() waits only for the handshake');
      expect(statuses, [ChatConnectionStatus.connected]);

      join.complete();
    });

    test('says it is back after a reconnect without waiting for the join', () async {
      await client().connect();
      await _settle();
      server.hold['JoinTrainerGroup'] = Completer<void>();

      server.hubs.single.reconnect();
      await _settle();

      expect(statuses.last, ChatConnectionStatus.connected);
      expect(reconnects, 1, reason: 'the outbox replays at once');
    });
  });

  group('the joins', () {
    // The server runs one hub call per connection at a time, in the order
    // they arrive: whatever is sent first is answered first.
    test('go out after a send that was waiting for the connection', () async {
      final chat = client();
      await chat.joinGroup('client-1');

      final sending = chat.send(
        otherPartyId: 'client-1',
        messageId: 'message-1',
        body: 'enc:see you at six',
        iv: 'iv-0',
        encryptionVersion: 1,
      );
      await sending;
      await _settle();

      expect(server.hubs.single.invoked, [
        'SendMessageV2(client-1, enc:see you at six, message-1, iv-0, 1, null)',
        'JoinConversations([client-1])',
        'JoinTrainerGroup',
      ]);
    });

    test('go out after the outbox replay, with every conversation in one call '
        'and the trainer group last', () async {
      final db = newTestDatabase();
      addTearDown(db.close);
      final chat = client();
      final repository = ChatRepository(
        db: db,
        api: FakeChatApi(),
        signalR: chat,
        crypto: _SlowCrypto(),
        attachmentSender: FakeChatAttachmentSender(),
      );
      addTearDown(repository.dispose);
      await chat.connect();
      await repository.watchConversations(['client-1', 'client-2']);
      await _settle();

      // Written while the connection was down.
      await seedOutboxRow(
        db,
        messageId: 'message-1',
        otherPartyId: 'client-1',
        body: 'running late',
        createdAt: DateTime.utc(2026, 9, 26, 17),
      );
      final hub = server.hubs.single;
      hub.startReconnecting();
      hub.finishReconnecting();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(hub.invoked.skip(2), [
        startsWith('SendMessageV2(client-1, enc:'),
        'JoinConversations([client-1, client-2])',
        'JoinTrainerGroup',
      ]);
      final row = await db.chatoutboxDao.findMessage('message-1');
      expect(row?.chatMessageStatus, ChatMessageStatus.sent.index);
    });
  });

  group('a conversation group', () {
    test('is joined again after SignalR reconnects', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.joinGroup('client-1');
      await _settle();
      final hub = server.hubs.single;

      hub.reconnect();
      await _settle();

      // Without it the new connection id is in no chat group, and every
      // message the client sends from now on reaches nobody here.
      expect(hub.invoked, [
        'JoinConversations([client-1])',
        'JoinConversations([client-1])',
      ]);
    });

    test('is joined on the fresh connection after a close', () async {
      final chat = client();
      await chat.joinGroup('client-1');
      await chat.joinGroup('client-2');
      await _settle();

      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs, hasLength(2));
      expect(server.hubs.last.invoked, [
        'JoinConversations([client-1, client-2])',
        'JoinTrainerGroup',
      ]);
    });

    test('asked for while SignalR is reconnecting is joined when it is back', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.connect();
      await _settle();
      final hub = server.hubs.single;

      // The Messages screen loads mid-reconnect.
      hub.startReconnecting();
      await chat.joinGroup('client-1');
      await _settle();
      hub.finishReconnecting();
      await _settle();

      expect(hub.invoked, ['JoinConversations([client-1])']);
    });

    test('asked for before the connection is up is joined once it is', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.joinGroup('client-1');
      await _settle();

      expect(server.hubs.single.invoked, ['JoinConversations([client-1])']);
    });

    test('asked for one after another go out in one call', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.connect();
      await _settle();

      // What watchConversations does with the roster once the list loads.
      for (final id in ['client-1', 'client-2', 'client-3']) {
        await chat.joinGroup(id);
      }
      await _settle();

      expect(server.hubs.single.invoked, [
        'JoinConversations([client-1, client-2, client-3])',
      ]);
    });

    test('asked for twice at once, with a join that fails, stays joined', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.connect();
      await _settle();
      server.failNext['JoinConversations'] = 1;

      await Future.wait([chat.joinGroup('client-1'), chat.joinGroup('client-1')]);
      await _settle();
      server.hubs.single.reconnect();
      await _settle();

      expect(server.hubs.single.invoked, [
        'JoinConversations([client-1])',
        'JoinConversations([client-1])',
        'JoinConversations([client-1])',
      ], reason: 'failed, tried again, and joined again after the reconnect');
    });

    test('is reported joined, and the refused one is not, after every connect', () async {
      server.refuse.add('client-2');
      final chat = client(joinTrainerGroup: false);
      final reported = <List<String>>[];
      chat.conversationsJoined.listen(reported.add);
      await chat.joinGroup('client-1');
      await chat.joinGroup('client-2');
      await _settle();
      expect(reported, [['client-1']]);

      // A join that fails is reported when it succeeds, not before.
      server.failNext['JoinConversations'] = 1;
      server.hubs.single.reconnect();
      await _settle();

      expect(server.hubs.single.invoked, hasLength(3));
      expect(reported, [['client-1'], ['client-1']]);
    });

    test('is read again once it is joined again after a reconnect', () async {
      final db = newTestDatabase();
      addTearDown(db.close);
      final sentAt = DateTime.utc(2026, 9, 26, 17);
      final history = [
        messageJson(
          id: 'before',
          body: 'see you at six',
          senderId: 'client-1',
          clientId: 'client-1',
          sentAt: sentAt,
        ),
      ];
      final row = {
        'otherPartyId': 'client-1',
        'otherPartyName': 'Robert Meyer',
        'lastMessagePreview': null,
        'lastMessageAt': sentAt.toIso8601String(),
        'unreadCount': 0,
      };
      final api = FakeChatApi(
        history: {'client-1': history},
        conversations: [row],
      );
      final chat = client(joinTrainerGroup: false);
      final repository = ChatRepository(
        db: db,
        api: api,
        signalR: chat,
        crypto: FakeChatCrypto(),
        attachmentSender: FakeChatAttachmentSender(),
      );
      addTearDown(repository.dispose);
      final seen = <String>[];
      repository.allIncoming.listen((m) => seen.add(m.id));
      await repository.getConversations();
      await repository.watchConversations(['client-1']);
      await _settle();
      expect(seen, isEmpty, reason: 'nothing newer than the list');

      // Sent to the group while this connection was reconnecting, so to
      // nobody here.
      final hub = server.hubs.single;
      hub.startReconnecting();
      final during = messageJson(
        id: 'during',
        body: 'running late',
        senderId: 'client-1',
        clientId: 'client-1',
        sentAt: sentAt.add(const Duration(minutes: 5)),
      );
      history.add(during);
      row['lastMessageAt'] = during['sentAt'];
      final join = Completer<void>();
      server.hold['JoinConversations'] = join;
      hub.finishReconnecting();
      await _settle();
      expect(seen, isEmpty, reason: 'read after the join, not before');

      join.complete();
      await _settle();
      expect(seen, ['during']);
    });

    test('that was left is not joined again', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.joinGroup('client-1');
      await chat.joinGroup('client-2');
      await _settle();
      await chat.leaveGroup('client-2');

      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs.first.invoked, [
        'JoinConversations([client-1, client-2])',
        'LeaveClientChat(client-2)',
      ]);
      expect(server.hubs.last.invoked, ['JoinConversations([client-1])']);
    });

    test('the server refuses is dropped, and never asked about again', () async {
      server.refuse.add('client-1');
      final chat = client(joinTrainerGroup: false);
      await chat.joinGroup('CLIENT-1');
      await chat.joinGroup('client-2');
      await _settle();

      server.hubs.single.reconnect();
      await _settle();
      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs.first.invoked, [
        'JoinConversations([CLIENT-1, client-2])',
        'JoinConversations([client-2])',
      ]);
      expect(server.hubs.last.invoked, ['JoinConversations([client-2])']);
    });
  });

  group('a join that fails', () {
    test('is tried again until it succeeds, and then announced', () async {
      final asked = <int>[];
      server.failNext['JoinTrainerGroup'] = 3;
      final chat = client(
        restartDelay: (attempt) {
          asked.add(attempt);
          return Duration.zero;
        },
      );

      await chat.connect();
      await _settle();

      expect(server.hubs.single.invoked, List.filled(4, 'JoinTrainerGroup'));
      expect(asked, [0, 1, 2], reason: 'the fresh start\'s backoff');
      expect(joins, 1);
    });

    test('is tried again, the whole batch, for the conversations', () async {
      final chat = client(joinTrainerGroup: false);
      await chat.joinGroup('client-1');
      await chat.joinGroup('client-2');
      await _settle();
      server.failNext['JoinConversations'] = 1;

      server.hubs.single.reconnect();
      await _settle();

      expect(
        server.hubs.single.invoked,
        List.filled(3, 'JoinConversations([client-1, client-2])'),
      );
    });

    test('is not tried again once its connection has closed', () async {
      server.failNext['JoinTrainerGroup'] = 1;
      await client(
        restartDelay: (_) => const Duration(milliseconds: 20),
      ).connect();
      await _settle();
      expect(server.hubs.single.invoked, ['JoinTrainerGroup']);
      // The join has failed, and its retry is waiting.

      server.hubs.single.giveUp();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // The new connection makes its own join; the old one is not asked.
      expect(server.hubs, hasLength(2));
      expect(server.hubs.first.invoked, ['JoinTrainerGroup']);
      expect(server.hubs.last.invoked, ['JoinTrainerGroup']);
    });

    test('is not tried again after a disconnect', () async {
      server.failNext['JoinTrainerGroup'] = 1;
      final chat = client(
        restartDelay: (_) => const Duration(milliseconds: 20),
      );
      await chat.connect();
      await _settle();

      await chat.disconnect();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(server.hubs.single.invoked, ['JoinTrainerGroup']);
    });
  });

  group('after automatic reconnect gives up', () {
    test('a fresh connection is started, and counts as a reconnect', () async {
      await client().connect();

      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs, hasLength(2), reason: 'a fresh start after the close');
      expect(statuses, [
        ChatConnectionStatus.connected,
        ChatConnectionStatus.disconnected,
        ChatConnectionStatus.connected,
      ]);
      // Chat replays its outbox on this; the console reads again once the
      // trainer group is joined.
      expect(reconnects, 1);
    });

    test('a failing fresh start backs off and tries again', () async {
      final asked = <int>[];
      final chat = client(
        restartDelay: (attempt) {
          asked.add(attempt);
          return Duration.zero;
        },
      );
      await chat.connect();

      server.failNextStarts = 3;
      server.hubs.single.giveUp();
      await _settle();

      expect(server.hubs, hasLength(5), reason: 'three failures, then up');
      expect(asked, [0, 1, 2, 3]);
      expect(statuses.last, ChatConnectionStatus.connected);
      expect(reconnects, 1);

      // Up again, so the next outage starts the backoff from the beginning.
      server.hubs.last.giveUp();
      await _settle();
      expect(asked, [0, 1, 2, 3, 0]);
    });

    test('the backoff starts at five seconds and is capped at a minute', () {
      expect(
        [for (var i = 0; i < 7; i++) SignalRHubChatClient.restartDelayFor(i)],
        const [
          Duration(seconds: 5),
          Duration(seconds: 10),
          Duration(seconds: 20),
          Duration(seconds: 40),
          Duration(seconds: 60),
          Duration(seconds: 60),
          Duration(seconds: 60),
        ],
      );
    });

    test('dispose stops the retries', () async {
      final chat = SignalRHubChatClient(
        baseUrl: 'https://api.test',
        joinTrainerGroup: true,
        buildConnection: server.build,
        restartDelay: (_) => const Duration(milliseconds: 20),
      );
      await chat.connect();

      server.hubs.single.giveUp();
      await chat.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(server.hubs, hasLength(1));
    });

    test('a disconnect is not undone behind the caller\'s back', () async {
      final chat = client(
        restartDelay: (_) => const Duration(milliseconds: 20),
      );
      await chat.connect();

      await chat.disconnect();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(server.hubs, hasLength(1));
      expect(server.hubs.single.stopped, isTrue);
    });
  });

  // FF-SEC-010: the socket's URL is a log line, so it carries a one-minute
  // hub ticket rather than the access token. See
  // docs/chat-key-continuity.md §8.
  group('the token in the hub URL', () {
    late List<AccessTokenFactory> factories;
    late int ticketsAsked;

    SignalRHubChatClient ticketClient(
      Future<String?> Function() fetch, {
      bool web = true,
    }) {
      factories = [];
      ticketsAsked = 0;
      final built = SignalRHubChatClient(
        baseUrl: 'https://api.test',
        buildConnection: (url, accessToken) {
          factories.add(accessToken);
          return server.build(url, accessToken);
        },
        restartDelay: (_) => Duration.zero,
        fetchHubTicket: () {
          ticketsAsked++;
          return fetch();
        },
        readAccessToken: () async => 'access-token',
        useHubTicket: web,
      );
      addTearDown(built.dispose);
      return built;
    }

    test('is a fresh ticket for every connect and never the access token',
        () async {
      var n = 0;
      final chat = ticketClient(() async => 'ticket-${++n}');
      await chat.connect();
      // The package asks the factory at the handshake and at each of its
      // own reconnects.
      expect(await factories.single(), 'ticket-1');
      expect(await factories.single(), 'ticket-2');

      // A fresh start after SignalR gave up builds a new connection, which
      // asks again.
      server.hubs.single.giveUp();
      await _settle();
      expect(factories, hasLength(2));
      final third = await factories.last();

      expect(third, 'ticket-3');
      expect(ticketsAsked, 3);
      expect([third], isNot(contains('access-token')));
    });

    test('falls back to the access token when the API has no tickets (404)',
        () async {
      final chat = ticketClient(() async => null);
      await chat.connect();

      expect(await factories.single(), 'access-token');
      expect(ticketsAsked, 1);
    });

    test('off the web the header carries the access token, with no ticket',
        () async {
      final chat = ticketClient(() async => 'ticket', web: false);
      await chat.connect();

      expect(await factories.single(), 'access-token');
      expect(ticketsAsked, 0);
    });

    test('any other ticket failure fails the handshake, not falls back',
        () async {
      final chat = ticketClient(() async => throw Exception('503'));
      await chat.connect();

      await expectLater(factories.single(), throwsException);
    });
  });
}
