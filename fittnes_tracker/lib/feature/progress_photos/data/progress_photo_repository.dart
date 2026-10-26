import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/network/api_error.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';

/// The trainee's progress photos over `api/ProgressPhoto`. Nothing is kept on
/// the device: this is not a synced table (docs/trainer-progress-photos.md).
class ProgressPhotoRepository {
  final ApiClient? _injected;
  final ChatAttachmentTransfer _transfer;

  ProgressPhotoRepository({ApiClient? client, ChatAttachmentTransfer? transfer})
    : _injected = client,
      // The same bare Dio the chat's uploads use, for the same reasons: the
      // presigned PUT must carry neither the API's bearer header nor its
      // 401-refresh interceptor, and it talks to the bucket, not the API.
      _transfer = transfer ?? ChatAttachmentTransfer();

  ApiClient get _client =>
      _injected ?? sl<ApiClient>(instanceName: backendApiClient);

  Future<ProgressPhotoList> list() async {
    final response = await _client.get('api/ProgressPhoto');
    return ProgressPhotoList.fromJson(response.data as Map<String, dynamic>);
  }

  /// Uploads a photo and records it: two presigned PUTs, then the create. Safe
  /// to call again with the same [id] after any failure — the PUTs overwrite,
  /// and once the id has its row the upload is skipped and the create answers
  /// with that row.
  /// Answers the row the create made (null if the answer can't be read), so the
  /// photo can be shown without a second read succeeding.
  Future<ProgressPhoto?> add({
    required String id,
    required Uint8List image,
    required Uint8List thumbnail,
    required DateTime takenAt,
  }) async {
    Map<String, dynamic>? minted;
    try {
      minted =
          (await _client.post(
                'api/ProgressPhoto/upload',
                data: {'photoId': id},
              )).data
              as Map<String, dynamic>;
    } on DioException catch (e) {
      // The create of an earlier attempt landed and only its answer was lost:
      // the server hands out no new upload URL for a recorded photo
      // (docs/security-upload-paths.md), and the create below answers with it.
      if (apiErrorCode(e) != 'photo_already_recorded') rethrow;
    }
    if (minted != null) {
      await _transfer.upload(Uri.parse(minted['uploadUrl'] as String), image);
      await _transfer.upload(
        Uri.parse(minted['thumbUploadUrl'] as String),
        thumbnail,
      );
    }
    final created = await _client.post(
      'api/ProgressPhoto',
      data: {'id': id, 'takenAt': takenAt.toUtc().toIso8601String()},
    );
    final body = created.data;
    return body is Map<String, dynamic>
        ? ProgressPhoto.tryFromJson(body)
        : null;
  }

  Future<void> delete(String id) async {
    await _client.delete('api/ProgressPhoto/$id');
  }
}
