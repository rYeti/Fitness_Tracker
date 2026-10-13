import 'package:ForgeForm/core/database/tables/sync_tables.dart' show newSyncId;
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/feature/chat/data/image_downscale.dart';
import 'package:ForgeForm/feature/progress_photos/data/progress_photo_repository.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/pane_reads.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A picked photo made ready to upload: the image and its thumbnail, both
/// JPEG. Null from a [PhotoPreparer] means the image can't be brought under the
/// server's cap.
typedef PreparedPhoto = ({Uint8List image, Uint8List thumbnail});
typedef PhotoPreparer =
    Future<PreparedPhoto?> Function(Uint8List original, int maxBytes);

/// How [ProgressPhotoProvider.add] ended. A failed upload is not an error to
/// raise: the photo stays on the grid as a tile that can be retried.
enum PhotoAddResult { added, failed, tooLarge }

/// A photo picked on this device that the server does not have yet. Its [id] is
/// minted before the first attempt and sent on every one, so a retry after a
/// lost answer finds the row it made instead of making a second.
class PendingPhoto {
  final String id;
  final PreparedPhoto prepared;
  final DateTime takenAt;
  bool failed = false;

  PendingPhoto(this.id, this.prepared, this.takenAt);
}

/// The trainee's progress photos: a list read from the API (never stored on
/// the device), and the uploads still on their way.
class ProgressPhotoProvider extends ChangeNotifier {
  ProgressPhotoProvider({
    ProgressPhotoRepository? repository,
    PhotoPreparer? prepare,
    DateTime Function()? now,
  }) : _repository = repository ?? ProgressPhotoRepository(),
       _prepare = prepare ?? prepareForUpload,
       _now = now ?? DateTime.now;

  final ProgressPhotoRepository _repository;
  final PhotoPreparer _prepare;
  final DateTime Function() _now;
  final _reads = PaneReads();

  ProgressPhotoList? _list;
  bool _loadFailed = false;
  final List<PendingPhoto> _pending = [];
  bool _disposed = false;

  bool get isLoading => _reads.isLoading;

  /// Checked before "empty": a failed read must not say "no photos yet".
  bool get hasError => _loadFailed && _list == null;

  /// Whether the last background refresh failed and what is shown is older.
  bool get refreshFailed => _reads.refreshFailed;

  /// False when the server has no object store: adding is not offered.
  bool get enabled => _list?.enabled ?? false;

  List<ProgressPhoto> get photos => _list?.photos ?? const [];

  /// Uploads in flight or failed, newest first.
  List<PendingPhoto> get pending => List.unmodifiable(_pending.reversed);

  Future<void> load({bool keepShown = false}) async {
    final read = _reads.start(keepShown: keepShown);
    if (read.isLoad) {
      _loadFailed = false;
      _notify();
    }
    try {
      final list = await _repository.list();
      if (!read.settle()) return;
      _list = list;
      _loadFailed = false;
    } catch (e) {
      AppLogger.i('Could not load progress photos: $e');
      if (!read.settle(failed: true)) return;
      if (read.isLoad) {
        _list = null;
        _loadFailed = true;
      }
    }
    _notify();
  }

  /// Prepares a picked photo and uploads it. Completes when the upload has
  /// settled either way.
  Future<PhotoAddResult> add(Uint8List original) async {
    final prepared = await _prepare(original, _list?.maxImageBytes ?? 0);
    if (prepared == null) return PhotoAddResult.tooLarge;
    final photo = PendingPhoto(newSyncId(), prepared, _now().toUtc());
    _pending.add(photo);
    _notify();
    return _upload(photo);
  }

  /// Sends a failed upload again under the same id.
  Future<PhotoAddResult> retryUpload(PendingPhoto photo) {
    photo.failed = false;
    _notify();
    return _upload(photo);
  }

  /// Drops a failed upload. Anything it already put in the bucket stays until
  /// the account is deleted (docs/trainer-progress-photos.md).
  void discard(PendingPhoto photo) {
    _pending.remove(photo);
    _notify();
  }

  Future<PhotoAddResult> _upload(PendingPhoto photo) async {
    final ProgressPhoto? created;
    try {
      created = await _repository.add(
        id: photo.id,
        image: photo.prepared.image,
        thumbnail: photo.prepared.thumbnail,
        takenAt: photo.takenAt,
      );
    } catch (e) {
      AppLogger.i('Progress photo upload failed: $e');
      photo.failed = true;
      _notify();
      return PhotoAddResult.failed;
    }
    // The create's own answer goes on the grid first: the read below can fail,
    // and a photo that landed must not vanish with its tile.
    final list = _list;
    if (created != null && list != null) {
      _list = ProgressPhotoList(
        enabled: list.enabled,
        maxImageBytes: list.maxImageBytes,
        photos: [
          created,
          for (final p in list.photos)
            if (p.id != created.id) p,
        ]..sort((a, b) => b.takenAt.compareTo(a.takenAt)),
      );
    }
    // Read before dropping the tile, so the photo never leaves the grid for a moment.
    await load(keepShown: true);
    _pending.remove(photo);
    _notify();
    return PhotoAddResult.added;
  }

  /// Deletes a photo. False when the server did not confirm, and nothing changed.
  Future<bool> delete(ProgressPhoto photo) async {
    try {
      await _repository.delete(photo.id);
    } on DioException catch (e) {
      // Already gone: an earlier delete whose answer was lost.
      if (e.response?.statusCode != 404) return _deleteFailed(e);
    } catch (e) {
      return _deleteFailed(e);
    }
    final list = _list;
    if (list != null) {
      _list = ProgressPhotoList(
        enabled: list.enabled,
        maxImageBytes: list.maxImageBytes,
        photos: [
          for (final p in list.photos)
            if (p.id != photo.id) p,
        ],
      );
    }
    _notify();
    return true;
  }

  bool _deleteFailed(Object e) {
    AppLogger.i('Could not delete progress photo: $e');
    return false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The image at [ImageDownscale.targetWidth] and a thumbnail made from it, or
/// null if the image can't be made to fit [maxBytes].
Future<PreparedPhoto?> prepareForUpload(Uint8List original, int maxBytes) async {
  final image = await ImageDownscale.forChat(
    original,
    maxPlaintextBytes: maxBytes,
  );
  if (image == null) return null;
  final thumb = await ImageDownscale.forChat(
    image.bytes,
    maxPlaintextBytes: maxBytes,
    width: ImageDownscale.thumbnailWidth,
  );
  if (thumb == null) return null;
  return (image: image.bytes, thumbnail: thumb.bytes);
}
