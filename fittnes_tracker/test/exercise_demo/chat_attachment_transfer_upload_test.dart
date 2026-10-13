import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';

/// Reads the whole request body, as a real adapter would, and keeps what it saw.
class _RecordingAdapter implements HttpClientAdapter {
  RequestOptions? options;
  final List<int> received = [];
  Completer<void>? stall;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    this.options = options;
    if (stall != null) {
      await Future.any([stall!.future, cancelFuture!]);
      throw DioException.requestCancelled(
        requestOptions: options,
        reason: 'cancelled',
      );
    }
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        received.addAll(chunk);
      }
    }
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _RecordingAdapter adapter;
  late ChatAttachmentTransfer transfer;

  setUp(() {
    adapter = _RecordingAdapter();
    transfer = ChatAttachmentTransfer(dio: Dio()..httpClientAdapter = adapter);
  });

  Stream<List<int>> chunks(List<List<int>> parts) => Stream.fromIterable(parts);

  test(
    'a demo upload sends exactly the content type its URL was signed for',
    () async {
      await transfer.uploadStream(
        Uri.parse('https://bucket.test/exercise-media/a/b'),
        chunks([
          [1, 2, 3],
          [4, 5],
        ]),
        length: 5,
        contentType: 'video/quicktime',
      );

      expect(adapter.options!.method, 'PUT');
      expect(adapter.options!.contentType, 'video/quicktime');
      expect(adapter.received, [1, 2, 3, 4, 5]);
    },
  );

  test(
    'the length is declared, because a stream has no length of its own',
    () async {
      await transfer.uploadStream(
        Uri.parse('https://bucket.test/x'),
        chunks([
          [1, 2, 3],
        ]),
        length: 3,
        contentType: 'video/mp4',
      );

      expect(adapter.options!.headers[Headers.contentLengthHeader], 3);
    },
  );

  test(
    'chat\'s own upload is unchanged: octet-stream, the whole ciphertext',
    () async {
      await transfer.upload(
        Uri.parse('https://bucket.test/chat/a'),
        Uint8List.fromList([9, 8, 7]),
      );

      expect(adapter.options!.contentType, 'application/octet-stream');
      expect(adapter.received, [9, 8, 7]);
      expect(adapter.options!.headers[Headers.contentLengthHeader], 3);
    },
  );

  test(
    'a cancelled upload stops and reports a cancellation, not a failure',
    () async {
      adapter.stall = Completer<void>();
      final token = CancelToken();

      final upload = transfer.uploadStream(
        Uri.parse('https://bucket.test/x'),
        chunks([
          [1],
        ]),
        length: 1,
        contentType: 'video/mp4',
        cancelToken: token,
      );
      token.cancel();

      await expectLater(
        upload,
        throwsA(
          isA<DioException>().having(
            (e) => CancelToken.isCancel(e),
            'isCancel',
            isTrue,
          ),
        ),
      );
    },
  );
}
