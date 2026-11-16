import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/chat/data/chat_repository.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_provider.dart';
import 'package:ForgeForm/feature/chat/presentation/view/coach_chat_screen.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_composer.dart';

import 'fakes.dart';

const trainerId = FakeChatSignalRClient.trainerId;

void main() {
  late AppDatabase db;
  late FakeChatSignalRClient signalR;

  setUp(() {
    db = newTestDatabase();
    signalR = FakeChatSignalRClient();
  });

  tearDown(() async {
    await signalR.dispose();
    await db.close();
  });

  Future<ChatProvider> pump(
    WidgetTester tester, {
    FakeChatApi? api,
    String? coachId = trainerId,
    String? coachName = 'Dana Ruiz',
    FakeChatCrypto? crypto,
    Locale? locale,
    Size? sizeOverride,
  }) async {
    tester.view.physicalSize = sizeOverride ?? const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final chat = ChatProvider(
      repository: ChatRepository(
        db: db,
        api: api ?? FakeChatApi(),
        signalR: signalR,
        crypto: crypto ?? FakeChatCrypto(),
        attachmentSender: FakeChatAttachmentSender(),
      ),
    );
    final access = AccessProvider.withState(
      isTrainerClient: coachId != null,
      trainerId: coachId,
      trainerName: coachName,
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AccessProvider>.value(value: access),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const CoachChatScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return chat;
  }

  testWidgets('a trainee with no coach is told so, not shown a dead composer',
      (tester) async {
    await pump(tester, coachId: null, coachName: null);

    expect(find.text('No coach yet'), findsOneWidget);
    expect(find.byType(ChatComposer), findsNothing);
  });

  testWidgets('sending goes to the trainer\'s thread', (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), 'ready for thursday');
    // The trailing button swaps from a voice-note mic to send once the field
    // has text — enterText doesn't itself pump that rebuild through.
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(signalR.sent.single.otherPartyId, trainerId);
    // The wire carries ciphertext, not what was typed. Asserting the plaintext
    // here would be asserting the absence of encryption.
    expect(signalR.sent.single.body, FakeChatCrypto.sealed('ready for thursday'));
  });

}
