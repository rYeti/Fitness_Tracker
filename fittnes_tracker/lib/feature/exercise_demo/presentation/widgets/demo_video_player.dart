import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart' as mk_video;

import 'package:ForgeForm/l10n/app_localizations.dart';

/// A looping, muted-by-default player for a demo video at [url] (a presigned
/// address, or a path on a phone). Shared by the trainer's editor and the
/// client's sheet.
///
/// Muted because a demo plays in a gym or an office without anyone asking it
/// to speak; the speaker button turns sound on. It loops because a demo is two
/// or three reps and is meant to be watched more than once, and it seeks with
/// the platform's own controls.
///
/// With the system's reduced-motion setting on it opens paused on its first
/// frame instead of starting by itself.
class DemoVideoPlayer extends StatefulWidget {
  const DemoVideoPlayer({
    super.key,
    required this.source,
    this.aspectRatio = 16 / 9,
    this.onFailed,
  });

  /// What to open: a URL, or a file path.
  final String source;
  final double aspectRatio;

  /// Called once if the player could not open the source, so the caller can
  /// offer a retry rather than leave a black box.
  final VoidCallback? onFailed;

  @override
  State<DemoVideoPlayer> createState() => _DemoVideoPlayerState();
}

class _DemoVideoPlayerState extends State<DemoVideoPlayer> {
  mk.Player? _player;
  mk_video.VideoController? _controller;
  StreamSubscription<String>? _errors;
  bool _muted = true;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final autoplay = !MediaQuery.of(context).disableAnimations;
    unawaited(_open(autoplay));
  }

  Future<void> _open(bool autoplay) async {
    final player = mk.Player();
    final controller = mk_video.VideoController(player);
    _errors = player.stream.error.listen((_) => widget.onFailed?.call());
    setState(() {
      _player = player;
      _controller = controller;
    });
    await player.setPlaylistMode(mk.PlaylistMode.single);
    await player.setVolume(0);
    await player.open(mk.Media(widget.source), play: autoplay);
  }

  @override
  void dispose() {
    _errors?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggleMute() async {
    final player = _player;
    if (player == null) return;
    setState(() => _muted = !_muted);
    await player.setVolume(_muted ? 0 : 100);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = _controller;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (controller != null)
              mk_video.Video(
                controller: controller,
                controls: mk_video.AdaptiveVideoControls,
              ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                color: Colors.white,
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                tooltip: _muted ? l10n.demoVideoUnmute : l10n.demoVideoMute,
                icon: Icon(
                  _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  size: 20,
                ),
                onPressed: _toggleMute,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
