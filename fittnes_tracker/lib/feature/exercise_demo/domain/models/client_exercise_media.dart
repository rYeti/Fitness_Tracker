/// A video the trainee's own trainer attached, as `GET api/exercise-media/for-me`
/// answers it: filed under *the trainee's* exercise id (the server's id for the
/// exercise, which is what the device keeps as `ExerciseTable.serverId`), not
/// necessarily the one the trainer attached it to.
class ClientExerciseMedia {
  final String exerciseId;

  /// Immutable: a replacement is a new id, so anything keyed on it never goes stale.
  final String mediaId;
  final String contentType;
  final int byteLength;
  final int durationMs;
  final int width;
  final int height;
  final String? cues;
  final DateTime updatedAt;

  const ClientExerciseMedia({
    required this.exerciseId,
    required this.mediaId,
    required this.contentType,
    required this.byteLength,
    required this.durationMs,
    required this.width,
    required this.height,
    this.cues,
    required this.updatedAt,
  });

  factory ClientExerciseMedia.fromJson(Map<String, dynamic> json) {
    return ClientExerciseMedia(
      exerciseId: json['exerciseId'] as String,
      mediaId: json['mediaId'] as String,
      contentType: json['contentType'] as String? ?? 'video/mp4',
      byteLength: (json['byteLength'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      cues: json['cues'] as String?,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'mediaId': mediaId,
    'contentType': contentType,
    'byteLength': byteLength,
    'durationMs': durationMs,
    'width': width,
    'height': height,
    'cues': cues,
    'updatedAt': updatedAt.toIso8601String(),
  };

  Duration get duration => Duration(milliseconds: durationMs);

  /// Width over height, or 16:9 when the trainer's device did not report one.
  double get aspectRatio => (width > 0 && height > 0) ? width / height : 16 / 9;
}
