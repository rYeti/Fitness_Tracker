import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_api.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_attachment_provider.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_attachment_content.dart';
import 'package:ForgeForm/feature/chat/presentation/widgets/chat_bubble.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// What a peer controls in a picture or video message, set to what a hostile
/// peer would choose. docs/security-chat-media-hygiene.md §3 and §4.

ChatAttachmentRef _ref(MediaType kind, {int? width, int? height}) =>
    ChatAttachmentRef(
      id: 'att-${kind.name}-$width-$height',
      kind: kind,
      mime: kind == MediaType.video ? 'video/mp4' : 'image/png',
      name: 'x',
      size: 1000,
      key: 'a2V5',
      iv: 'aXY=',
      sha256: 'deadbeef',
      width: width,
      height: height,
    );

ThreadMessage _message(ChatAttachmentRef ref) => ThreadMessage(
  messageId: 'm-${ref.id}',
  body: null,
  timestamp: DateTime.utc(2026, 8, 26),
  isMine: false,
  status: ChatMessageStatus.sent,
  attachment: ref,
  uploadStatus: AttachmentUploadStatus.uploaded,
);

/// A real greyscale PNG of [width] x [height]. With [pixels] false the IDAT is
/// a token few bytes: a header that claims the size and nothing behind it.
Uint8List _png(int width, int height, {bool pixels = true}) {
  final out = BytesBuilder();
  void chunk(String type, List<int> data) {
    final typed = [...type.codeUnits, ...data];
    out
      ..add(_u32(data.length))
      ..add(typed)
      ..add(_u32(_crc(typed)));
  }

  out.add([137, 80, 78, 71, 13, 10, 26, 10]);
  chunk('IHDR', [..._u32(width), ..._u32(height), 8, 0, 0, 0, 0]);
  final raw = pixels ? Uint8List((width + 1) * height) : Uint8List(width + 1);
  chunk('IDAT', ZLibCodec().encode(raw));
  chunk('IEND', []);
  return out.toBytes();
}

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];

int _crc(List<int> bytes) {
  var c = 0xffffffff;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
  }
  return c ^ 0xffffffff;
}

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  group('a picture too big to decode', () {
    Future<void> pumpStored(WidgetTester tester, Uint8List bytes) async {
      final ref = _ref(MediaType.picture, width: 800, height: 600);
      final message = _message(ref);
      final provider = ChatAttachmentProvider(
        now: () => DateTime.utc(2026, 8, 27),
        api: ChatAttachmentApi(client: ApiClient(baseUrl: 'http://localhost')),
        store: FakeAttachmentStore({ref.id: bytes}),
      );
      await provider.fetch(message, threadId: 't');
      await tester.pumpWidget(
        _app(
          ChangeNotifierProvider<ChatAttachmentProvider>.value(
            value: provider,
            child: ChatBubble(message: message, threadId: 't'),
          ),
        ),
      );
    }

    testWidgets('8000 x 8000 pixels is never handed to the decoder', (
      tester,
    ) async {
      await pumpStored(tester, _png(8000, 8000));

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });

    testWidgets('a 30000 x 30000 header with no pixels is refused too', (
      tester,
    ) async {
      await pumpStored(tester, _png(30000, 30000, pixels: false));

      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an ordinary picture still shows', (tester) async {
      await pumpStored(tester, _png(1600, 1200));

      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('a degenerate width or height from the manifest', () {
    for (final kind in [MediaType.picture, MediaType.video]) {
      for (final (w, h) in [(0, 1), (-5, 1), (1, 0), (1, 1000000)]) {
        testWidgets('${kind.name} at $w x $h lays out and scrolls', (
          tester,
        ) async {
          final ref = _ref(kind, width: w, height: h);
          await tester.pumpWidget(
            _app(
              ListView(
                children: [
                  ChatAttachmentContent(
                    message: _message(ref),
                    ref: ref,
                    phase: AttachmentPhase.notDownloaded,
                    bytes: null,
                    textColor: Colors.black,
                  ),
                  for (var i = 0; i < 30; i++) Text('after $i'),
                ],
              ),
            ),
          );

          expect(tester.takeException(), isNull);
          final tile = tester.getSize(find.byType(AspectRatio).first);
          expect(tile.height, lessThanOrEqualTo(tile.width * 5));
          expect(tile.height, greaterThan(0));

          await tester.dragUntilVisible(
            find.text('after 29'),
            find.byType(ListView),
            const Offset(0, -500),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('after 29'), findsOneWidget);
        });
      }
    }
  });
}
