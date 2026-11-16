import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_console_home.dart';
import 'package:ForgeForm/core/widgets/unread_badge.dart';

import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';

import '../chat/fakes.dart';
import 'fakes.dart';
import 'licence_fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1200),
  FakeChatApi? chatApi,
  VoidCallback? onExitConsole,
  double statusBarHeight = 0,
  double bottomInset = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = FakeViewPadding(
    top: statusBarHeight,
    bottom: bottomInset,
  );
  addTearDown(tester.view.reset);

  // Chat is injected so the shell doesn't reach for the real SignalR socket or
  // the registered AppDatabase, neither of which exists under test.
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
        onExitConsole: onExitConsole,
        repository: repository,
        // The console owns a licence provider for its seat affordances;
        // injected here so the shell tests don't reach the network.
        licenceProvider: TrainerLicenceProvider(
          repository: FakeTrainerLicenceRepository(current: licence()),
        ),
        chatRepository: ChatRepository(
          db: db,
          api: chatApi ?? FakeChatApi(),
          signalR: signalR,
          crypto: FakeChatCrypto(),
          attachmentSender: FakeChatAttachmentSender(),
        ),
      ),
    ),
  );
}

void main() {

  testWidgets('the active client is shared across sections', (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [
          fakeRosterEntry(),
          fakeRosterEntry(id: 'c2', name: 'Ana Silva'),
        ],
        nutrition: fakeNutrition(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nutrition').first);
    await tester.pumpAndSettle();

    // Switch client from the Nutrition pane...
    await tester.tap(find.text('Robert Meyer').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Silva').last);
    await tester.pumpAndSettle();

    // ...and Session Review opens on the same client, not its own default.
    await tester.tap(find.text('Session Review').first);
    await tester.pumpAndSettle();

    expect(find.text('Ana Silva'), findsWidgets);
    expect(find.text('Robert Meyer'), findsNothing);
  });

  // ── Unread badge on the Messages tab ──────────────────────────────────────

  Map<String, dynamic> conversation(String id, String name, int unread) => {
        'otherPartyId': id,
        'otherPartyName': name,
        'lastMessagePreview': 'see you thursday',
        'lastMessageAt': DateTime.utc(2026, 8, 1, 9).toIso8601String(),
        'unreadCount': unread,
      };

  testWidgets('the sidebar badges Messages with the total unread count',
      (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      ),
      chatApi: FakeChatApi(conversations: [
        conversation('client-a', 'Robert Meyer', 2),
        conversation('client-b', 'Ana Duarte', 3),
        conversation('client-c', 'Tom Vasquez', 0),
      ]),
    );
    await tester.pumpAndSettle();

    // The total across conversations, not a per-row count and not a dot: the
    // trainer wants to know how much is waiting before deciding to open it.
    expect(find.widgetWithText(UnreadBadge, '5'), findsOneWidget);
  });
}
