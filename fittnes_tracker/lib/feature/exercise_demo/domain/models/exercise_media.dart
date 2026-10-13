/// What the server will accept as a demo video, asked before the feature is
/// offered. Starts [disabled] and stays there until the server says otherwise:
/// failing closed hides the button rather than offering an upload that cannot
/// work (`docs/chat-attachments.md` §16).
class ExerciseMediaCapabilities {
  final bool enabled;
  final int maxBytes;
  final int maxDurationSeconds;
  final List<String> contentTypes;

  const ExerciseMediaCapabilities({
    required this.enabled,
    required this.maxBytes,
    required this.maxDurationSeconds,
    required this.contentTypes,
  });

  static const disabled = ExerciseMediaCapabilities(
    enabled: false,
    maxBytes: 40 * 1024 * 1024,
    maxDurationSeconds: 30,
    contentTypes: ['video/mp4', 'video/quicktime'],
  );

  factory ExerciseMediaCapabilities.fromJson(Map<String, dynamic> json) {
    return ExerciseMediaCapabilities(
      enabled: json['enabled'] as bool? ?? false,
      maxBytes: (json['maxBytes'] as num?)?.toInt() ?? disabled.maxBytes,
      maxDurationSeconds:
          (json['maxDurationSeconds'] as num?)?.toInt() ??
          disabled.maxDurationSeconds,
      contentTypes:
          (json['contentTypes'] as List?)?.cast<String>() ??
          disabled.contentTypes,
    );
  }
}

/// A trainer's demo video, as the trainer sees it.
class ExerciseMedia {
  final String id;

  /// What the video is filed under: a built-in exercise, or the trainer's own.
  final String exerciseId;
  final String contentType;
  final int byteLength;
  final int durationMs;
  final int width;
  final int height;
  final String? cues;
  final DateTime updatedAt;

  const ExerciseMedia({
    required this.id,
    required this.exerciseId,
    required this.contentType,
    required this.byteLength,
    required this.durationMs,
    required this.width,
    required this.height,
    this.cues,
    required this.updatedAt,
  });

  factory ExerciseMedia.fromJson(Map<String, dynamic> json) {
    return ExerciseMedia(
      id: json['id'] as String,
      exerciseId: json['exerciseId'] as String,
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

  ExerciseMedia withCues(String? cues) => ExerciseMedia(
    id: id,
    exerciseId: exerciseId,
    contentType: contentType,
    byteLength: byteLength,
    durationMs: durationMs,
    width: width,
    height: height,
    cues: cues,
    updatedAt: updatedAt,
  );
}

/// The answer to a mint: where to PUT, and the one content type to PUT with.
class ExerciseMediaMint {
  final Uri uploadUrl;
  final String contentType;

  const ExerciseMediaMint({required this.uploadUrl, required this.contentType});

  factory ExerciseMediaMint.fromJson(Map<String, dynamic> json) {
    return ExerciseMediaMint(
      uploadUrl: Uri.parse(json['uploadUrl'] as String),
      contentType: json['contentType'] as String? ?? 'video/mp4',
    );
  }
}

/// A short-lived address to play a video from.
class ExerciseMediaUrl {
  final Uri url;
  final DateTime expiresAt;

  const ExerciseMediaUrl({required this.url, required this.expiresAt});

  factory ExerciseMediaUrl.fromJson(Map<String, dynamic> json) {
    return ExerciseMediaUrl(
      url: Uri.parse(json['url'] as String),
      expiresAt:
          DateTime.tryParse(json['expiresAt'] as String? ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}
