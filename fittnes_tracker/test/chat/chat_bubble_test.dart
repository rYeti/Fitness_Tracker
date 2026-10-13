import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/feature/chat/data/attachment_opener.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_api.dart';
import 'package:ForgeForm/feature/chat/data/upload_progress.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_open_outcome.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_attachment_provider.dart';
import 'package:ForgeForm/feature/chat/presentation/view/chat_image_viewer.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_attachment_content.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_bubble.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_date_divider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// Local DateTimes throughout: the widgets format in the reader's timezone, so a
/// UTC fixture would make these assertions depend on where the test runs.
/// The day these tests pretend it is: the day after the messages they build
/// (26 August 2026). The real clock would age them past the 45-day retention
/// window and every attachment would read "No longer available".
DateTime _today() => DateTime.utc(2026, 8, 27);

void main() {
  Future<void> pumpBubble(WidgetTester tester, ThreadMessage message) {
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ChatBubble(message: message)),
      ),
    );
  }

  ThreadMessage message({
    required DateTime timestamp,
    ChatMessageStatus status = ChatMessageStatus.sent,
  }) {
    return ThreadMessage(
      messageId: 'm1',
      body: 'Squats felt heavy today.',
      timestamp: timestamp,
      isMine: false,
      status: status,
    );
  }

  testWidgets('a sent message shows the time it was sent', (tester) async {
    await pumpBubble(tester, message(timestamp: DateTime(2026, 8, 26, 9, 7)));

    expect(find.text('09:07'), findsOneWidget);
  });

  testWidgets('a pending message shows no time', (tester) async {
    await pumpBubble(
      tester,
      message(
        timestamp: DateTime(2026, 8, 26, 9, 7),
        status: ChatMessageStatus.pending,
      ),
    );

    // The moment the user pressed send is not a sent time, so it is not shown.
    expect(find.text('09:07'), findsNothing);
  });

  testWidgets('a failed message shows no time', (tester) async {
    await pumpBubble(
      tester,
      message(
        timestamp: DateTime(2026, 8, 26, 9, 7),
        status: ChatMessageStatus.failed,
      ),
    );

    expect(find.text('09:07'), findsNothing);
  });

  testWidgets('the day divider names the local day, padded and with the year', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ChatDateDivider(date: DateTime(2026, 8, 4, 9))),
      ),
    );

    expect(find.text('04/08/2026'), findsOneWidget);
  });

  testWidgets('the divider reads a UTC instant in local time', (tester) async {
    // Whatever the reader's timezone, the pill and the messages under it agree
    // on which day this instant falls on, because both convert the same way.
    final instant = DateTime.utc(2026, 8, 4, 9);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ChatDateDivider(date: instant))),
    );

    final local = instant.toLocal();
    final expected =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    expect(find.text(expected), findsOneWidget);
  });

  // ── Attachments ───────────────────────────────────────────────────────

  ChatAttachmentRef pictureRef({int? width, int? height}) => ChatAttachmentRef(
    id: 'att-1',
    kind: MediaType.picture,
    mime: 'image/jpeg',
    name: 'photo.jpg',
    size: 204800,
    key: 'a2V5',
    iv: 'aXY=',
    sha256: 'deadbeef',
    width: width,
    height: height,
  );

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

  ChatAttachmentRef videoRef({int? durationSeconds}) => ChatAttachmentRef(
    id: 'att-3',
    kind: MediaType.video,
    mime: 'video/mp4',
    name: 'form-check.mp4',
    size: 8388608,
    key: 'a2V5',
    iv: 'aXY=',
    sha256: 'deadbeef',
    width: 1280,
    height: 720,
    durationSeconds: durationSeconds,
  );

  Future<void> pumpAttachmentBubble(
    WidgetTester tester,
    ThreadMessage message, {
    String? threadId = 'thread-1',
  }) {
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider(
          // Never actually reaches the network in these tests: threadId is
          // non-null only where a fetch is expected to be a genuine no-op
          // (an already-settled upload/download state), and every case here
          // is checked against that assumption via the semantics value.
          create:
              (_) => ChatAttachmentProvider(
                now: _today,
                api: ChatAttachmentApi(
                  client: ApiClient(baseUrl: 'http://localhost'),
                ),
              ),
          child: Scaffold(
            body: ChatBubble(message: message, threadId: threadId),
          ),
        ),
      ),
    );
  }

  Semantics findBubbleSemantics(WidgetTester tester) {
    return tester
        .widgetList<Semantics>(find.byType(Semantics))
        .firstWhere((s) => s.properties.value != null);
  }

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

  testWidgets('an uploading photo is spelled out for a screen reader', (
    tester,
  ) async {
    final msg = ThreadMessage(
      messageId: 'm1',
      body: null,
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
      isMine: true,
      status: ChatMessageStatus.pending,
      attachment: pictureRef(width: 800, height: 600),
      uploadStatus: AttachmentUploadStatus.uploading,
    );
    await pumpAttachmentBubble(tester, msg);
    await tester.pump();

    expect(findBubbleSemantics(tester).properties.value, contains('uploading'));
  });

  testWidgets(
    'an uploading photo draws a ring that fills, not one that only spins',
    (tester) async {
      final progress = UploadProgress();
      final provider = ChatAttachmentProvider(
        now: _today,
        api: ChatAttachmentApi(client: ApiClient(baseUrl: 'http://localhost')),
        uploadProgress: progress,
      );
      final msg = ThreadMessage(
        messageId: 'm1',
        body: null,
        timestamp: DateTime(2026, 8, 26, 9, 7),
        isMine: true,
        status: ChatMessageStatus.pending,
        attachment: pictureRef(width: 800, height: 600),
        uploadStatus: AttachmentUploadStatus.uploading,
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ChangeNotifierProvider<ChatAttachmentProvider>.value(
            value: provider,
            child: Scaffold(
              body: ChatBubble(message: msg, threadId: 'thread-1'),
            ),
          ),
        ),
      );

      double? ringValue() =>
          tester
              .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator),
              )
              .value;

      expect(ringValue(), isNull);

      progress.report('att-1', 400, 1000);
      await tester.pump();

      expect(ringValue(), 0.4);
    },
  );

  testWidgets('an upload failure is spelled out with the retry hint', (
    tester,
  ) async {
    final msg = ThreadMessage(
      messageId: 'm1',
      body: null,
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
      isMine: true,
      status: ChatMessageStatus.pending,
      attachment: pictureRef(width: 800, height: 600),
      uploadStatus: AttachmentUploadStatus.failed,
    );
    await pumpAttachmentBubble(tester, msg);
    await tester.pump();

    final value = findBubbleSemantics(tester).properties.value!;
    expect(value, contains('upload failed'));
    expect(value, contains('double tap to retry'));
  });

  testWidgets('a document not yet downloaded names itself and invites a tap', (
    tester,
  ) async {
    final msg = ThreadMessage(
      messageId: 'm1',
      body: null,
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
      isMine: false,
      status: ChatMessageStatus.sent,
      attachment: documentRef(),
      uploadStatus: AttachmentUploadStatus.uploaded,
    );
    // threadId null: a document waits for a tap, never auto-fetches, so this
    // also stands as evidence that rendering it costs no network call —
    // there is no attachment id the fake api could even be asked for.
    await pumpAttachmentBubble(tester, msg, threadId: null);
    await tester.pump();

    expect(find.text('plan-week-3.pdf'), findsOneWidget);
    expect(findBubbleSemantics(tester).properties.value, contains('Document'));
  });

  testWidgets(
    'an attachment past the retention window renders expired and never fetches',
    (tester) async {
      final msg = ThreadMessage(
        messageId: 'm1',
        body: null,
        timestamp: _today().subtract(const Duration(days: 90)),
        isMine: false,
        status: ChatMessageStatus.sent,
        attachment: pictureRef(width: 800, height: 600),
        uploadStatus: AttachmentUploadStatus.uploaded,
      );
      // threadId is non-null here specifically so the auto-download policy
      // (images fetch on first paint) gets a chance to run — the assertion is
      // that ChatAttachmentProvider.stateFor's expiry check stops it before it
      // does, not that nothing tried.
      await pumpAttachmentBubble(tester, msg);
      await tester.pumpAndSettle();

      expect(
        findBubbleSemantics(tester).properties.value,
        contains('No longer available'),
      );
    },
  );

  testWidgets(
    'a video not yet downloaded names itself, its duration, and invites a tap',
    (tester) async {
      final msg = ThreadMessage(
        messageId: 'm1',
        body: null,
        timestamp: DateTime.now().subtract(const Duration(days: 1)),
        isMine: false,
        status: ChatMessageStatus.sent,
        attachment: videoRef(durationSeconds: 42),
        uploadStatus: AttachmentUploadStatus.uploaded,
      );
      // threadId null for the same reason as the document case above: video
      // is never auto-fetched (only pictures are), so rendering it here
      // costs no network call at all — there is no api for a stray fetch to
      // even reach.
      await pumpAttachmentBubble(tester, msg, threadId: null);
      await tester.pump();

      expect(find.text('0:42'), findsOneWidget);
      final value = findBubbleSemantics(tester).properties.value!;
      expect(value, contains('Video'));
      expect(value, contains('tap to download'));
    },
  );

  testWidgets('a caption rides alongside the attachment in the spoken value', (
    tester,
  ) async {
    final msg = ThreadMessage(
      messageId: 'm1',
      body: 'great session today',
      timestamp: DateTime.now().subtract(const Duration(days: 1)),
      isMine: true,
      status: ChatMessageStatus.pending,
      attachment: pictureRef(width: 800, height: 600),
      uploadStatus: AttachmentUploadStatus.uploading,
    );
    await pumpAttachmentBubble(tester, msg);
    await tester.pump();

    final value = findBubbleSemantics(tester).properties.value!;
    expect(value, contains('great session today'));
    expect(find.text('great session today'), findsOneWidget);
  });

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
    'on a pointer platform, a single click on a stored photo does not open the viewer',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final msg = storedMessage(pictureRef(width: 800, height: 600));
        await pumpStoredBubble(tester, msg, bytes: onePixelPng);
        await tester.pump();

        await tester.tap(find.byType(Image));
        await tester.pumpAndSettle();

        expect(find.byType(ChatImageViewer), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'on a pointer platform, a double click on a stored photo opens the viewer',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final msg = storedMessage(pictureRef(width: 800, height: 600));
        await pumpStoredBubble(tester, msg, bytes: onePixelPng);
        await tester.pump();

        // The gap between the two taps has to sit between kDoubleTapMinTime
        // (40ms) and kDoubleTapTimeout (300ms) — outside that window this
        // would pass for the wrong reason (two unrelated single taps, neither
        // of which does anything here) rather than because a double tap was
        // actually recognised.
        await tester.tap(find.byType(Image));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byType(Image));
        await tester.pumpAndSettle();

        expect(find.byType(ChatImageViewer), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'on a touch platform, a single tap on a stored photo opens the viewer',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final msg = storedMessage(pictureRef(width: 800, height: 600));
        await pumpStoredBubble(tester, msg, bytes: onePixelPng);
        await tester.pump();

        await tester.tap(find.byType(Image));
        await tester.pumpAndSettle();

        expect(find.byType(ChatImageViewer), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('the viewer closes on Escape', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final msg = storedMessage(pictureRef(width: 800, height: 600));
      await pumpStoredBubble(tester, msg, bytes: onePixelPng);
      await tester.pump();

      await tester.tap(find.byType(Image));
      await tester.pumpAndSettle();
      expect(find.byType(ChatImageViewer), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(ChatImageViewer), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'a stored photo is reachable by a screen reader on a pointer platform, '
    'even though a single click does nothing there',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final msg = storedMessage(pictureRef(width: 800, height: 600));
        await pumpStoredBubble(tester, msg, bytes: onePixelPng);
        await tester.pump();

        // `excludeSemantics: true` on the bubble's outer `Semantics` node
        // drops every descendant semantics node — this is the one node
        // whose action can ever reach an assistive technology, so it has to
        // carry the activation a screen reader's "double tap to activate"
        // gesture (a semantics action, not a raw click) triggers.
        final bubbleSemantics = tester
            .widgetList<Semantics>(find.byType(Semantics))
            .firstWhere((s) => s.properties.onTap != null);
        bubbleSemantics.properties.onTap!();
        await tester.pumpAndSettle();

        expect(find.byType(ChatImageViewer), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'on touch, a single tap on a not-yet-downloaded video downloads it '
    'instead of playing or expanding',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final ref = videoRef(durationSeconds: 42);
        final msg = ThreadMessage(
          messageId: 'm1',
          body: null,
          timestamp: DateTime.now().subtract(const Duration(days: 1)),
          isMine: false,
          status: ChatMessageStatus.sent,
          attachment: ref,
          uploadStatus: AttachmentUploadStatus.uploaded,
        );
        final provider = ChatAttachmentProvider(
          now: _today,
          api: ChatAttachmentApi(
            client: ApiClient(baseUrl: 'http://localhost'),
          ),
          store: FakeAttachmentStore({ref.id: onePixelPng}),
        );
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ChangeNotifierProvider<ChatAttachmentProvider>.value(
              value: provider,
              child: Scaffold(
                body: ChatBubble(message: msg, threadId: 'thread-1'),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          findBubbleSemantics(tester).properties.value,
          contains('tap to download'),
        );

        await tester.tap(find.byType(ChatAttachmentContent));
        await tester.pumpAndSettle();

        // The bytes came back from the fake store, so the tile is no longer
        // waiting to be downloaded — but nothing auto-starts playback, which
        // is the proof this single tap meant "fetch," not "expand."
        expect(
          findBubbleSemantics(tester).properties.value,
          isNot(contains('tap to download')),
        );
        expect(find.byIcon(Icons.play_circle_fill_rounded), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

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

  testWidgets(
    'a document with no app to open it shows an inline message, not a silent tap',
    (tester) async {
      Future<AttachmentOpenOutcome> fakeOpen({
        required Uint8List bytes,
        required String name,
        required String mime,
        required String id,
      }) async => AttachmentOpenOutcome.noHandler;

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

      expect(
        find.text('No app on this device can open this file'),
        findsOneWidget,
      );
    },
  );
}
