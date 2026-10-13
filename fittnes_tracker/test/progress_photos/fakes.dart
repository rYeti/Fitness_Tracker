import 'dart:async';
import 'dart:typed_data';

import 'package:ForgeForm/feature/progress_photos/data/progress_photo_repository.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';

/// One entry as the API writes it (`ProgressPhotoDto`).
Map<String, dynamic> photoJson(String id, String takenAt) => {
  'id': id,
  'takenAt': takenAt,
  'url': 'https://fake-r2.test/progress/u/$id?download',
  'thumbUrl': 'https://fake-r2.test/progress/u/${id}_t?download',
};

ProgressPhotoList photoList(
  List<Map<String, dynamic>> photos, {
  bool enabled = true,
}) => ProgressPhotoList.fromJson({
  'enabled': enabled,
  'maxImageBytes': 8 * 1024 * 1024,
  'photos': photos,
});

/// Stands in for the API and the bucket, so the upload's steps can be failed
/// and held without a network.
class FakeProgressPhotoRepository implements ProgressPhotoRepository {
  ProgressPhotoList stored;
  Object? listError;
  Object? addError;
  Object? deleteError;

  /// When set, `add` waits on it: an upload that is still on its way.
  Completer<void>? addGate;

  final List<String> addedIds = [];
  final List<String> deletedIds = [];
  int listCalls = 0;

  FakeProgressPhotoRepository([ProgressPhotoList? stored])
    : stored = stored ?? photoList([]);

  @override
  Future<ProgressPhotoList> list() async {
    listCalls++;
    if (listError != null) throw listError!;
    return stored;
  }

  @override
  Future<ProgressPhoto> add({
    required String id,
    required Uint8List image,
    required Uint8List thumbnail,
    required DateTime takenAt,
  }) async {
    addedIds.add(id);
    await addGate?.future;
    if (addError != null) throw addError!;
    // What the server holds once the create has landed.
    stored = photoList([
      photoJson(id, takenAt.toUtc().toIso8601String()),
      for (final p in stored.photos)
        photoJson(p.id, p.takenAt.toIso8601String()),
    ]);
    return stored.photos.first;
  }

  @override
  Future<void> delete(String id) async {
    deletedIds.add(id);
    if (deleteError != null) throw deleteError!;
    stored = photoList([
      for (final p in stored.photos)
        if (p.id != id) photoJson(p.id, p.takenAt.toIso8601String()),
    ]);
  }
}
