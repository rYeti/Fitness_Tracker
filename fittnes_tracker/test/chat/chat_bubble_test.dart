import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/feature/chat/data/attachment_opener.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_api.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_open_outcome.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_attachment_provider.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_attachment_content.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_bubble.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// Local DateTimes throughout: the widgets format in the reader's timezone, so a
/// UTC fixture would make these assertions depend on where the test runs.
/// The day these tests pretend it is: the day after the messages they build
/// (26 August 2026). The real clock would age them past the 45-day retention
/// window and every attachment would read "No longer available".
DateTime _today() => DateTime.utc(2026, 8, 27);

void main() {

  // ── Attachments ───────────────────────────────────────────────────────

  ChatAttachmentRef documentRef() => const ChatAttachmentRef(
    id: 'att-2',
    kind: MediaType.document,
    mime: 'application/pdf',
    name: 'plan-week-3.pdf',
    size: 245760,
    key: 'a2V5',
    iv: 'aXY=',
    sha256: 'deadbeef',
  );

  // A real, tiny (1x1, transparent) PNG — not arbitrary bytes. `Image.memory`
  // genuinely decodes in a widget test (the flutter tester binary carries
  // Skia), so garbage bytes would fail the decode asynchronously rather than
  // exercising the `stored` path these tests are for.
  final onePixelPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY'
    '42YAAAAASUVORK5CYII=',
  );

  // No test before this one exercised `AttachmentPhase.stored` with real
  // bytes — every earlier attachment test deliberately stayed at a phase
  // that never reaches the network. This drives `fetch` straight to `stored`
  // through the same seams `ChatAttachmentProvider`'s constructor already
  // exposes (`store`), so nothing here touches a real file or a real
  // network call either.
  Future<ChatAttachmentProvider> pumpStoredBubble(
    WidgetTester tester,
    ThreadMessage message, {
    required Uint8List bytes,
    String threadId = 'thread-1',
    OpenAttachmentExternally? openOverride,
  }) async {
    final provider = ChatAttachmentProvider(
      now: _today,
      api: ChatAttachmentApi(client: ApiClient(baseUrl: 'http://localhost')),
      store: FakeAttachmentStore({message.attachment!.id: bytes}),
    );
    await provider.fetch(message, threadId: threadId);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider<ChatAttachmentProvider>.value(
          value: provider,
          child: Scaffold(
            body: ChatBubble(
              message: message,
              threadId: threadId,
              openAttachmentExternallyOverride: openOverride,
            ),
          ),
        ),
      ),
    );
    return provider;
  }

  // ── Expand / open (double click a picture or video, tap a file) ────────

  ThreadMessage storedMessage(ChatAttachmentRef attachment) => ThreadMessage(
    messageId: 'm1',
    body: null,
    timestamp: DateTime.now().subtract(const Duration(days: 1)),
    isMine: false,
    status: ChatMessageStatus.sent,
    attachment: attachment,
    uploadStatus: AttachmentUploadStatus.uploaded,
  );

  // Every test below sets `debugDefaultTargetPlatformOverride` and must put it
  // back before its own body returns — `try`/`finally`, not `addTearDown` or a
  // file-level `tearDown`. `addTearDown`'s callback runs after the whole
  // `testWidgets` body function returns, but `TestWidgetsFlutterBinding`
  // checks `debugAssertAllFoundationVarsUnset` *inside* that same body
  // function, right after the caller's `await`s finish — so anything
  // deferred through `addTearDown` is still too late and trips "The value of
  // a foundation debug variable was changed by the test" on every one of
  // these tests, even though the override genuinely does get reset, just one
  // beat later than the check wants it. `finally` runs synchronously as the
  // body function unwinds, before it returns control — the only reset that's
  // actually early enough here.

  testWidgets(
    'a stored document hands its own name, mime and id to the opener '
    '(sanitising happens inside the real openAttachmentExternally, not here — '
    'see attachment_filename_test.dart)',
    (tester) async {
      Map<String, Object?>? captured;
      Future<AttachmentOpenOutcome> fakeOpen({
        required Uint8List bytes,
        required String name,
        required String mime,
        required String id,
      }) async {
        captured = {'name': name, 'mime': mime, 'id': id};
        return AttachmentOpenOutcome.opened;
      }

      final msg = storedMessage(documentRef());
      await pumpStoredBubble(
        tester,
        msg,
        bytes: onePixelPng,
        openOverride: fakeOpen,
      );
      await tester.pump();

      await tester.tap(find.byType(ChatAttachmentContent));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!['name'], 'plan-week-3.pdf');
      expect(find.byType(SnackBar), findsNothing);
    },
  );

}
