import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/core/widgets/unread_badge.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_api.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/client_data_change.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/check_ins_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/console_live_updates.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/check_ins_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_console_home.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../chat/fakes.dart';
import '../sync/fakes.dart';
import '../check_in/fakes.dart' show builtInQuestions;
import 'fakes.dart';
import 'licence_fakes.dart';

/// The check-in inbox, its count in the nav and on the Dashboard, and what the
/// console does when a client sends one.
void main() {
  group('the repository', () {
    test('lists answers waiting for the coach first, then by name', () async {
      final client = FakeApiClient()
        ..getResponses['api/TrainerConsole/check-ins'] = [
          for (final (id, name, status) in [
            ('1', 'Zed Quinn', 'reviewed'),
            ('2', 'Amy Park', 'due'),
            ('3', 'Moe Lund', 'submitted'),
            ('4', 'Ana Ruiz', 'submitted'),
            ('5', 'Bo Chen', 'notScheduled'),
            ('6', 'Cy Dunn', 'missed'),
          ])
            {'clientId': id, 'clientName': name, 'status': status},
        ];
      final repo = TrainerConsoleRepository(api: TrainerConsoleApi(client: client));

      final rows = await repo.getCheckInInbox();

      expect(rows.map((r) => r.clientName), [
        'Ana Ruiz',
        'Moe Lund',
        'Amy Park',
        'Zed Quinn',
        'Cy Dunn',
        'Bo Chen',
      ]);
    });

    test('a status this build has never heard of reads as nothing to act on', () {
      final row = CheckInInboxRow.fromJson({
        'clientId': '1',
        'clientName': 'A',
        'status': 'somethingNew',
      });

      expect(row.status, CheckInStatus.notScheduled);
    });
  });

  test('the server names the area checkIns, and an unknown one is dropped', () {
    final change = ClientDataChange.tryParse({
      'clientId': 'a',
      'areas': ['checkIns', 'somethingNew'],
    });

    expect(change!.areas, {ClientDataArea.checkIns});
  });

  group('the provider', () {
    test('counts the answers waiting and queues them in inbox order', () async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [
          fakeInboxRow('a', 'Ana'),
          fakeInboxRow('b', 'Bo', status: CheckInStatus.due),
          fakeInboxRow('c', 'Cy'),
        ];
      final inbox = CheckInsProvider(repository: repo);

      await inbox.load();

      expect(inbox.toReview, 2);
      expect(inbox.queue.map((r) => r.clientId), ['a', 'c']);
      inbox.dispose();
    });

    test('a failed refresh keeps the rows and says it is stale', () async {
      final repo = FakeTrainerConsoleRepository()..checkInInbox = [fakeInboxRow('a', 'Ana')];
      final inbox = CheckInsProvider(repository: repo);
      await inbox.load();
      repo.throwOnCheckInInbox = true;

      await inbox.load(keepShown: true);

      expect(inbox.rows, hasLength(1));
      expect(inbox.refreshFailed, isTrue);
      expect(inbox.error, isNull);
      inbox.dispose();
    });
  });

  group('the section', () {
    Future<List<CheckInInboxRow>?> pump(
      WidgetTester tester,
      FakeTrainerConsoleRepository repo, {
      Size size = const Size(420, 900),
      Locale locale = const Locale('en'),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final inbox = CheckInsProvider(repository: repo);
      addTearDown(inbox.dispose);
      await inbox.load();
      await tester.pumpWidget(
        ChangeNotifierProvider<CheckInsProvider>.value(
          value: inbox,
          child: MaterialApp(
            builder: withAccount,
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CheckInsScreen(onOpen: (row, waiting) => opened = (row, waiting)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return null;
    }

    testWidgets('lists every client with where their week stands', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [
          fakeInboxRow('a', 'Ana Ruiz'),
          fakeInboxRow('b', 'Bo Chen', status: CheckInStatus.due),
          fakeInboxRow('c', 'Cy Dunn', status: CheckInStatus.reviewed),
          fakeInboxRow('d', 'Di Park', status: CheckInStatus.notScheduled, day: null),
        ];
      await pump(tester, repo);

      expect(find.text('Ana Ruiz'), findsOneWidget);
      expect(find.text('To review'), findsOneWidget);
      expect(find.text('Due'), findsOneWidget);
      expect(find.text('Reviewed'), findsOneWidget);
      // No day set: nothing to badge, and the row says why.
      expect(find.text('No check-in day set'), findsOneWidget);
      expect(find.text('Sunday'), findsNWidgets(2));
    });

    testWidgets('opening an answer hands over the queue of those waiting', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [
          fakeInboxRow('a', 'Ana Ruiz'),
          fakeInboxRow('b', 'Bo Chen', status: CheckInStatus.due),
          fakeInboxRow('c', 'Cy Dunn'),
        ];
      await pump(tester, repo);

      await tester.tap(find.text('Cy Dunn'));

      expect(opened!.$1.clientId, 'c');
      expect(opened!.$2.map((r) => r.clientId), ['a', 'c']);
    });

    testWidgets('no clients is an empty state', (tester) async {
      await pump(tester, FakeTrainerConsoleRepository());

      expect(find.text('No clients yet'), findsOneWidget);
    });

    testWidgets('a failed first read is an error with a retry', (tester) async {
      final repo = FakeTrainerConsoleRepository()..throwOnCheckInInbox = true;
      await pump(tester, repo);

      expect(find.text('Could not load check-ins.'), findsOneWidget);
      repo
        ..throwOnCheckInInbox = false
        ..checkInInbox = [fakeInboxRow('a', 'Ana Ruiz')];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Ruiz'), findsOneWidget);
    });

    testWidgets('Questions opens the standard set, and a save sends the edited list', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [fakeInboxRow('a', 'Ana Ruiz')]
        ..standardQuestions = builtInQuestions;
      await pump(tester, repo, size: const Size(420, 1400));

      await tester.tap(find.text('Questions'));
      await tester.pumpAndSettle();
      expect(find.text('Check-in questions'), findsOneWidget);
      expect(find.text('How did you sleep this week?'), findsOneWidget);

      await tester.tap(find.byTooltip('Move question up').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repo.savedStandardQuestions.single.map((q) => q.builtIn), ['sleep', 'energy', 'note']);
      expect(find.text('Check-in questions'), findsNothing);
    });

    testWidgets('a failed read of the questions is an error with a retry', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [fakeInboxRow('a', 'Ana Ruiz')]
        ..throwOnStandardQuestions = true;
      await pump(tester, repo, size: const Size(420, 1400));

      await tester.tap(find.text('Questions'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load your check-in questions.'), findsOneWidget);

      repo
        ..throwOnStandardQuestions = false
        ..standardQuestions = builtInQuestions;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Add question'), findsOneWidget);
    });

    testWidgets('a failed save keeps the sheet and the edits, and says why', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [fakeInboxRow('a', 'Ana Ruiz')]
        ..standardQuestions = builtInQuestions
        ..checkInWriteFailure = Exception('offline');
      await pump(tester, repo, size: const Size(420, 1400));
      await tester.tap(find.text('Questions'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Could not save the questions. Try again.'), findsOneWidget);
      expect(find.text('Check-in questions'), findsOneWidget);
    });

    testWidgets('a long German name ellipsises and the row still fits at 360 dp', (tester) async {
      final repo = FakeTrainerConsoleRepository()
        ..checkInInbox = [fakeInboxRow('a', 'Maximiliane Alexandra von Hohenzollern-Sigmaringen')];
      await pump(tester, repo, size: const Size(360, 800), locale: const Locale('de'));

      expect(find.text('Zu prüfen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('in the console', () {
    Future<FakeTrainerConsoleRepository> pumpConsole(
      WidgetTester tester, {
      Size size = const Size(1400, 1200),
      List<CheckInInboxRow> inbox = const [],
      ConsoleLiveUpdates? live,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        kpis: const TrainerDashboardKpis(
          activeClientCount: 1,
          avgAdherencePercent: 80,
          sessionsThisWeek: 2,
          alertCount: 0,
        ),
      )..checkInInbox = inbox;
      final db = newTestDatabase();
      final signalR = FakeChatSignalRClient();
      addTearDown(() async {
        await signalR.dispose();
        await db.close();
      });
      await tester.pumpWidget(
        MaterialApp(
          builder: withAccount,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TrainerConsoleHome(
            repository: repo,
            liveUpdates: live,
            licenceProvider: TrainerLicenceProvider(
              repository: FakeTrainerLicenceRepository(current: licence()),
            ),
            chatRepository: ChatRepository(
              db: db,
              api: FakeChatApi(),
              signalR: signalR,
              crypto: FakeChatCrypto(),
              attachmentSender: FakeChatAttachmentSender(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('the inbox is read once when the console opens, whichever section is showing',
        (tester) async {
      final repo = await pumpConsole(tester);

      expect(repo.calls['checkInInbox'], 1);
    });

    testWidgets('the sidebar and the Dashboard both say how many are waiting', (tester) async {
      await pumpConsole(
        tester,
        inbox: [fakeInboxRow('a', 'Ana'), fakeInboxRow('b', 'Bo'), fakeInboxRow('c', 'Cy', status: CheckInStatus.due)],
      );

      expect(find.byType(UnreadBadge), findsOneWidget);
      expect(find.text('2'), findsWidgets);
      expect(find.text('2 to review'), findsOneWidget);
    });

    testWidgets('nothing waiting means no badge and no strip', (tester) async {
      await pumpConsole(tester, inbox: [fakeInboxRow('c', 'Cy', status: CheckInStatus.due)]);

      expect(find.byType(UnreadBadge), findsNothing);
      expect(find.textContaining('to review'), findsNothing);
    });

    testWidgets('the Dashboard strip opens the section, and a row opens the client',
        (tester) async {
      await pumpConsole(tester, inbox: [fakeInboxRow('a', 'Ana Ruiz')]);

      await tester.tap(find.text('1 to review'));
      await tester.pumpAndSettle();
      expect(find.text('This week, client by client'), findsOneWidget);

      await tester.tap(find.text('Ana Ruiz'));
      await tester.pumpAndSettle();
      expect(find.byType(ClientDetailScreen), findsOneWidget);
      expect(find.text('1 of 1'), findsOneWidget);
    });

    // A phone bar holds five, so Check-ins sits behind More (see shell_test);
    // More carries its count so a waiting review stays visible.
    testWidgets('on mobile it sits behind More, which carries the count', (tester) async {
      await pumpConsole(tester, size: const Size(420, 900), inbox: [fakeInboxRow('a', 'Ana')]);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byIcon(Icons.event_available_outlined), findsNothing);
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check-ins'));
      await tester.pumpAndSettle();
      expect(find.text('This week, client by client'), findsOneWidget);
    });

    testWidgets('a client sending one refreshes the count without a reload', (tester) async {
      final changes = StreamController<ClientDataChange>();
      addTearDown(changes.close);
      final live = ConsoleLiveUpdates(changes: changes.stream);
      addTearDown(live.dispose);
      final repo = await pumpConsole(tester, live: live);
      expect(find.byType(UnreadBadge), findsNothing);

      // What the server sends when a client's check-in commits.
      repo.checkInInbox = [fakeInboxRow('a', 'Ana')];
      changes.add(const ClientDataChange(clientId: 'a', areas: {ClientDataArea.checkIns}));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(find.byType(UnreadBadge), findsOneWidget);
      expect(repo.calls['checkInInbox'], 2);
    });
  });
}

(CheckInInboxRow, List<CheckInInboxRow>)? opened;
