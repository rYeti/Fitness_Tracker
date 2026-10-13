import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart' as mk_video;

import 'package:ForgeForm/feature/chat/data/video_blob_url.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_picker.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';

/// Opens a picked video in a real player to find out how long it is and
/// whether this device can play it at all.
///
/// The server never opens a file, so this is the only place a video the
/// trainer's own browser cannot decode — HEVC in Chrome, the iPhone default —
/// is caught: if it will not play here it will not play for them either, and
/// "this browser can't play this file, export it as MP4" is a much better
/// thing to hear before a 40 MB upload than a grey box afterwards.
abstract class DemoVideoProbe {
  /// Null when the player could not open it, or said nothing in time.
  Future<DemoVideoInfo?> probe(PickedDemoVideo video);
}

class MediaKitDemoVideoProbe implements DemoVideoProbe {
  const MediaKitDemoVideoProbe({this.timeout = const Duration(seconds: 10)});

  final Duration timeout;

  @override
  Future<DemoVideoInfo?> probe(PickedDemoVideo video) async {
    String? blobUrl;
    mk.Player? player;
    try {
      final String source;
      if (kIsWeb) {
        blobUrl = createVideoBlobUrl(video.bytes!, video.mime);
        if (blobUrl == null) return null;
        source = blobUrl;
      } else {
        source = video.path!;
      }

      final opened = mk.Player();
      player = opened;
      // A controller is what makes the player decode video at all, and so
      // report a size; without one it can still say how long the file is.
      mk_video.VideoController(opened);
      await opened.open(mk.Media(source), play: false);

      final duration = await opened.stream.duration
          .firstWhere((d) => d > Duration.zero)
          .timeout(timeout);

      // Dimensions arrive after the duration, or never; wait briefly for them.
      int? width = opened.state.width;
      int? height = opened.state.height;
      if (width == null || height == null || width == 0 || height == 0) {
        try {
          width = await opened.stream.width
              .firstWhere((w) => w != null && w > 0)
              .timeout(const Duration(seconds: 2));
          height = opened.state.height;
        } on TimeoutException {
          width = null;
          height = null;
        }
      }
      return DemoVideoInfo(
        duration: duration,
        width: (width ?? 0) > 0 ? width : null,
        height: (height ?? 0) > 0 ? height : null,
      );
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    } finally {
      await player?.dispose();
      if (blobUrl != null) revokeVideoBlobUrl(blobUrl);
    }
  }
}
