import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/progress_photos/data/progress_photo_repository.dart';

/// Answers the upload mint with [mintStatus] (and `{error: mintError}`), and the
/// create with the row.
class _Client extends ApiClient {
  _Client({required this.mintStatus, this.mintError})
    : super(baseUrl: 'http://localhost');

  final int mintStatus;
  final String? mintError;
  final List<String> posts = [];

  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    posts.add(path);
    final options = RequestOptions(path: path);
    if (path == 'api/ProgressPhoto/upload') {
      final response = Response(
        requestOptions: options,
        statusCode: mintStatus,
        data:
            mintStatus == 200
                ? {
                  'uploadUrl': 'https://bucket.test/full',
                  'thumbUploadUrl': 'https://bucket.test/thumb',
                }
                : {'error': mintError},
      );
      if (mintStatus >= 400) {
        throw DioException(
          requestOptions: options,
          response: response,
          type: DioExceptionType.badResponse,
        );
      }
      return response;
    }
    return Response(
      requestOptions: options,
      statusCode: 200,
      data: {
        'id': 'p1',
        'takenAt': '2026-10-20T08:00:00Z',
        'url': 'https://bucket.test/full?get',
        'thumbUrl': 'https://bucket.test/thumb?get',
      },
    );
  }
}

class _Transfer extends ChatAttachmentTransfer {
  final List<Uri> puts = [];

  @override
  Future<void> upload(
    Uri url,
    Uint8List ciphertext, {
    void Function(int sent, int total)? onProgress,
  }) async => puts.add(url);
}

void main() {
  Future<void> add(ProgressPhotoRepository repo) => repo.add(
    id: 'p1',
    image: Uint8List(4),
    thumbnail: Uint8List(2),
    takenAt: DateTime.utc(2026, 10, 20, 8),
  );

  test('uploads both objects, then records the photo', () async {
    final client = _Client(mintStatus: 200);
    final transfer = _Transfer();

    await add(ProgressPhotoRepository(client: client, transfer: transfer));

    expect(transfer.puts, hasLength(2));
    expect(client.posts, ['api/ProgressPhoto/upload', 'api/ProgressPhoto']);
  });

  test('a photo already recorded skips the upload and asks the create, which '
      'answers with its row', () async {
    // A retry after a create whose answer was lost: the server gives a
    // recorded photo no new upload URL (docs/security-upload-paths.md).
    final client = _Client(
      mintStatus: 409,
      mintError: 'photo_already_recorded',
    );
    final transfer = _Transfer();

    await add(ProgressPhotoRepository(client: client, transfer: transfer));

    expect(transfer.puts, isEmpty);
    expect(client.posts, ['api/ProgressPhoto/upload', 'api/ProgressPhoto']);
  });

  test('any other refusal of the mint is still a failure', () async {
    final client = _Client(mintStatus: 409, mintError: 'photo_id_in_use');
    final transfer = _Transfer();

    await expectLater(
      add(ProgressPhotoRepository(client: client, transfer: transfer)),
      throwsA(isA<DioException>()),
    );
    expect(client.posts, ['api/ProgressPhoto/upload']);
    expect(transfer.puts, isEmpty);
  });
}
