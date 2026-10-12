import 'package:ForgeForm/feature/chat/domain/chat_timestamps.dart';
import 'package:flutter/foundation.dart';

/// One progress photo as the API lists it (`ProgressPhotoDto`): the id the
/// device minted, when it was taken, and short-lived download URLs for the
/// image and its thumbnail. The bytes are not kept on the device; the URLs are
/// minted again on every read, and are only good for a few minutes.
@immutable
class ProgressPhoto {
  final String id;

  /// An instant (UTC). Only the widget drawing it converts to local time
  /// (docs/chat-timestamps.md).
  final DateTime takenAt;
  final Uri url;
  final Uri thumbUrl;

  const ProgressPhoto({
    required this.id,
    required this.takenAt,
    required this.url,
    required this.thumbUrl,
  });

  /// Null when the entry can't be used: no readable date or URL. One malformed
  /// entry is dropped by [ProgressPhotoList.fromJson], not allowed to hide the
  /// rest of the list.
  static ProgressPhoto? tryFromJson(Map<String, dynamic> json) {
    final takenAt = ChatTimestamps.parseInstant(json['takenAt']);
    final url = Uri.tryParse(json['url'] as String? ?? '');
    final thumb = Uri.tryParse(json['thumbUrl'] as String? ?? '');
    final id = json['id'] as String?;
    if (takenAt == null || url == null || thumb == null || id == null) {
      return null;
    }
    return ProgressPhoto(id: id, takenAt: takenAt, url: url, thumbUrl: thumb);
  }
}

/// `GET api/ProgressPhoto` and `GET api/TrainerConsole/{clientId}/photos`
/// (`ProgressPhotosDto`).
@immutable
class ProgressPhotoList {
  /// False when this deployment has no object store: adding is not offered,
  /// and there is nothing to list.
  final bool enabled;

  /// The cap a photo is downscaled to fit, as the server reports it.
  final int maxImageBytes;

  /// Newest first.
  final List<ProgressPhoto> photos;

  const ProgressPhotoList({
    required this.enabled,
    required this.maxImageBytes,
    required this.photos,
  });

  factory ProgressPhotoList.fromJson(Map<String, dynamic> json) {
    final raw = (json['photos'] as List?) ?? const [];
    return ProgressPhotoList(
      enabled: json['enabled'] == true,
      maxImageBytes: (json['maxImageBytes'] as num?)?.toInt() ?? 0,
      photos: [
        for (final p in raw.cast<Map<String, dynamic>>())
          if (ProgressPhoto.tryFromJson(p) case final photo?) photo,
      ]..sort((a, b) => b.takenAt.compareTo(a.takenAt)),
    );
  }
}
