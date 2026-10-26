import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';

const _mb = 1024 * 1024;

/// Streams [total] bytes of zeros in 1 MB chunks, lazily, and counts how many
/// it was asked for — what a hostile or overwritten object looks like to the
/// client, without the test holding 300 MB itself.
class _HugeAdapter implements HttpClientAdapter {
  final int total;
  final bool declareLength;
  int served = 0;

  _HugeAdapter(this.total, {this.declareLength = true});

  Stream<Uint8List> _body() async* {
    final chunk = Uint8List(_mb);
    while (served < total) {
      served += chunk.length;
      yield chunk;
    }
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody(
    _body(),
    200,
    headers: {
      if (declareLength) Headers.contentLengthHeader: ['$total'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  final url = Uri.parse('https://bucket.test/chat/a');

  test('a 300 MB object declared as such is refused before its body is read', () async {
    final adapter = _HugeAdapter(300 * _mb);
    final transfer = ChatAttachmentTransfer(
      dio: Dio()..httpClientAdapter = adapter,
    );

    await expectLater(
      transfer.download(url, maxBytes: 2 * _mb),
      throwsA(isA<DioException>()),
    );
    expect(adapter.served, lessThanOrEqualTo(3 * _mb));
  });

  test('a 300 MB object with no length is cut off at the bound', () async {
    final adapter = _HugeAdapter(300 * _mb, declareLength: false);
    final transfer = ChatAttachmentTransfer(
      dio: Dio()..httpClientAdapter = adapter,
    );

    await expectLater(
      transfer.download(url, maxBytes: 2 * _mb),
      throwsA(isA<DioException>()),
    );
    expect(adapter.served, lessThanOrEqualTo(4 * _mb));
  });

  test('an object within the bound downloads whole', () async {
    final transfer = ChatAttachmentTransfer(
      dio: Dio()..httpClientAdapter = _HugeAdapter(2 * _mb),
    );

    final bytes = await transfer.download(url, maxBytes: 2 * _mb);

    expect(bytes.length, 2 * _mb);
  });
}
