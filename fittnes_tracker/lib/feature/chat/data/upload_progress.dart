import 'package:flutter/foundation.dart';

/// How far each in-flight attachment upload has got, by attachment id.
///
/// Ephemeral and in memory only: the durable truth of an upload is the outbox's
/// `uploadStatus`, which survives an app kill. This only says "42%" while the
/// bytes are going up, and is gone the moment they have. `ChatRepository` owns
/// one and feeds it from the transfer's `onSendProgress`; the bubble reads it
/// through `ChatAttachmentProvider`.
class UploadProgress extends ChangeNotifier {
  /// Listeners hear of a change only when the fraction moves by at least this
  /// much. A 16 MB upload reports thousands of callbacks, and each notify
  /// rebuilds every bubble that listens.
  static const double _step = 0.02;

  final Map<String, double> _fractions = {};

  /// 0..1 for an upload in flight, or null when there is nothing to show — not
  /// started, finished, or a transport that never reported a total.
  double? of(String attachmentId) => _fractions[attachmentId];

  void report(String attachmentId, int sent, int total) {
    // Fetch reports a total of -1 when it does not know one; showing a fraction
    // of nothing would be a ring stuck at 0 that looks like a hang.
    if (total <= 0) return;
    final fraction = (sent / total).clamp(0.0, 1.0);
    final previous = _fractions[attachmentId];
    if (previous != null && fraction < 1 && fraction - previous < _step) return;
    _fractions[attachmentId] = fraction;
    notifyListeners();
  }

  void finish(String attachmentId) {
    if (_fractions.remove(attachmentId) != null) notifyListeners();
  }
}
