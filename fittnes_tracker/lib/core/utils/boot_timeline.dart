import 'package:flutter/foundation.dart';

/// One line per startup step, `[boot] 412ms session restored`, counted from
/// the first line of `main`. Release builds print too (`adb logcat | grep
/// boot`, or the browser console), and nothing leaves the device.
///
/// Each step is printed once per process, so a step that can recur (a pull,
/// a roster load) marks only the first, which is the one a start waits for.
/// docs/startup-performance.md.
class BootTimeline {
  BootTimeline._();

  static final Stopwatch _clock = Stopwatch()..start();
  static final Set<String> _seen = {};

  static void mark(String step) {
    if (!_seen.add(step)) return;
    debugPrint('[boot] ${_clock.elapsedMilliseconds}ms $step');
  }
}
