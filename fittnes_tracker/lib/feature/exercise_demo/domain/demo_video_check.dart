import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

/// Why a demo video cannot be attached, or why an attempt failed.
///
/// A case, never a sentence: a provider has no locale, and a string made at
/// failure time is frozen in whatever language was active. The editor turns
/// it into words at build time (the same rule as `ConsoleError`).
enum DemoFailure {
  /// Not an MP4 or a MOV.
  unsupportedType,

  tooLarge,
  tooLong,

  /// The file is a video container but this device cannot play it: usually
  /// HEVC in a browser, which is the one case the server cannot check for us.
  unplayable,

  /// The upload did not finish, or could not be confirmed. Retryable.
  uploadFailed,

  /// A paid plan is required (the Free tier).
  paidPlanRequired,

  /// The plan has lapsed: read-only.
  licenceLapsed,

  /// The exercise is not one this trainer may attach a demo to.
  notFound,

  /// The server has no store configured.
  disabled,

  loadFailed,
  saveCuesFailed,
  removeFailed,
}

/// What a picked file is, before anything is sent anywhere.
class DemoVideoInfo {
  final Duration duration;

  /// Null when the player could not say. The server needs a size to keep the
  /// placeholder the right shape; the caller substitutes 16:9.
  final int? width;
  final int? height;

  const DemoVideoInfo({required this.duration, this.width, this.height});
}

/// A recorder stopped by the app's own 30 s camera cap overshoots it by a few
/// frames, and a trainer who stayed inside the limit must not be refused. The
/// server allows the same (`ExerciseMediaService.DurationLeewayMs`).
const durationLeewayMs = 500;

/// The MIME type to declare for a picked file: what the picker reported if it
/// is a `video/*` type, else what the extension says for the two containers a
/// demo may be, else empty. Never a guess of `video/mp4`: an `.mkv` or `.avi`
/// that a desktop player opens fine would then pass the check and reach a
/// trainee's phone labelled as something it cannot play. (Chat's
/// `videoMimeFor` does fall back to MP4, which is right there: its bytes are
/// ciphertext and nothing reads the label.)
String demoVideoMime(String fileName, {String? reportedMime}) {
  final reported = reportedMime?.trim().toLowerCase();
  if (reported != null && reported.startsWith('video/')) return reported;
  final dot = fileName.lastIndexOf('.');
  return switch (dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase()) {
    'mp4' || 'm4v' => 'video/mp4',
    'mov' => 'video/quicktime',
    _ => '',
  };
}

/// The first thing wrong with a file against [caps], or null if nothing is.
///
/// Checked here *and* by the server: the client check is what gives a specific
/// message before a 40 MB upload starts, and the server's is what holds when a
/// client is modified. Size and type are known before the player runs; the
/// duration comes from the probe, which is why [info] may be null.
DemoFailure? checkDemoVideo({
  required String mime,
  required int byteLength,
  required ExerciseMediaCapabilities caps,
  DemoVideoInfo? info,
}) {
  if (!caps.contentTypes.contains(mime)) return DemoFailure.unsupportedType;
  if (byteLength <= 0 || byteLength > caps.maxBytes) {
    return DemoFailure.tooLarge;
  }
  if (info != null &&
      info.duration.inMilliseconds >
          caps.maxDurationSeconds * 1000 + durationLeewayMs) {
    return DemoFailure.tooLong;
  }
  return null;
}
