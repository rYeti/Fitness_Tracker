import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/widgets/demo_video_player.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// "Watch demo · 18 s", where the trainee's trainer has attached one for the
/// exercise the server knows as [serverId]. Nothing at all where they have not:
/// no button, no placeholder, no hint that the feature exists.
///
/// [compact] is the icon and the one word "Demo", for a corner of a card with
/// no room to spare (the active workout's focused view, where an extra row
/// would push the reps field under the action panel). Its tooltip and
/// semantic label are still the full sentence.
class WatchDemoButton extends StatelessWidget {
  const WatchDemoButton({
    super.key,
    required this.serverId,
    required this.exerciseName,
    this.compact = false,
    this.foreground,
  });

  final String? serverId;
  final String exerciseName;
  final bool compact;

  /// For a button on a coloured surface, where the theme's colour would not
  /// read. Null uses the theme's.
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    // Nullable: a screen built without the provider (a test, an older shell)
    // simply has no button.
    final demos = context.watch<ClientDemoProvider?>();
    final media = demos?.mediaFor(serverId);
    if (media == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final fmt = DisplayFormat.of(context);
    final length = _seconds(fmt, media.durationMs);
    final label = l10n.demoWatchFor(exerciseName);
    void open() => showExerciseDemoSheet(
      context,
      media: media,
      exerciseName: exerciseName,
    );

    if (compact) {
      // Labelled, not the bare icon it was: nobody found that in a card's
      // corner (docs/exercise-demo-videos.md §13). One word, because the
      // centred exercise name gives up this width on both sides.
      return Tooltip(
        message: '$label · $length',
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: '$label, $length',
          excludeSemantics: true,
          child: SizedBox(
            height: 44,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: foreground,
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: open,
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
              label: Text(l10n.demoShort),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: '$label, $length',
      excludeSemantics: true,
      child: SizedBox(
        height: 44,
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: foreground),
          onPressed: open,
          icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
          label: Text(l10n.demoWatchWithLength(length)),
        ),
      ),
    );
  }
}

String _seconds(DisplayFormat fmt, int ms) =>
    '${fmt.decimal((ms / 1000).round(), digits: 0)} s';

/// Opens the demo: a bottom sheet on a phone, a dialog on a desktop. The
/// provider is carried across by hand, because a route is built under the
/// navigator, above the app's providers.
Future<void> showExerciseDemoSheet(
  BuildContext context, {
  required ClientExerciseMedia media,
  required String exerciseName,
  Widget Function(
    BuildContext context,
    String source,
    double aspectRatio,
    VoidCallback onFailed,
  )?
  playerBuilder,
}) {
  final demos = context.read<ClientDemoProvider>();

  Widget body(BuildContext _) =>
      ChangeNotifierProvider<ClientDemoProvider>.value(
        value: demos,
        child: ExerciseDemoSheet(
          media: media,
          exerciseName: exerciseName,
          playerBuilder: playerBuilder,
        ),
      );

  if (MediaQuery.of(context).size.width >= 1024) {
    return showDialog<void>(
      context: context,
      builder:
          (dialogContext) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: body(dialogContext),
            ),
          ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: body,
  );
}

enum _Phase { loading, ready, failed, gone }

/// One demo: the video, looping and muted, and the trainer's cues under it.
///
/// The video is played from a short-lived address asked for when the sheet
/// opens. If the player cannot open it, the address may simply have expired
/// (a sheet left open past its 15 minutes, a paused tab), so the first failure
/// asks for a fresh one and tries once more; only the second is shown.
class ExerciseDemoSheet extends StatefulWidget {
  const ExerciseDemoSheet({
    super.key,
    required this.media,
    required this.exerciseName,
    this.playerBuilder,
  });

  final ClientExerciseMedia media;
  final String exerciseName;
  final Widget Function(
    BuildContext context,
    String source,
    double aspectRatio,
    VoidCallback onFailed,
  )?
  playerBuilder;

  @override
  State<ExerciseDemoSheet> createState() => _ExerciseDemoSheetState();
}

class _ExerciseDemoSheetState extends State<ExerciseDemoSheet> {
  _Phase _phase = _Phase.loading;
  String? _source;
  bool _reminted = false;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// A video already on this device is played from there, offline too. Only
  /// the first try looks: a stored file the player cannot open is not tried
  /// again, the address is.
  Future<void> _load({bool useStored = true}) async {
    final demos = context.read<ClientDemoProvider>();
    setState(() => _phase = _Phase.loading);
    try {
      final stored =
          useStored ? await demos.cachedPath(widget.media.mediaId) : null;
      final source =
          stored ?? (await demos.urlFor(widget.media.mediaId)).url.toString();
      if (!mounted) return;
      setState(() {
        _source = source;
        _attempt++;
        _phase = _Phase.ready;
      });
    } on ExerciseDemoException catch (e) {
      if (!mounted) return;
      if (e.failure == DemoFailure.notFound) {
        // Replaced, removed, or the trainer is no longer theirs. Ask again for
        // the list, so the button that led here goes away.
        unawaited(demos.refresh(force: true));
        setState(() => _phase = _Phase.gone);
      } else {
        setState(() => _phase = _Phase.failed);
      }
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.failed);
    }
  }

  void _onPlayerFailed() {
    if (!mounted || _phase != _Phase.ready) return;
    if (!_reminted) {
      _reminted = true;
      _load(useStored: false);
    } else {
      setState(() => _phase = _Phase.failed);
    }
  }

  void _retry() {
    _reminted = false;
    _load(useStored: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final media = widget.media;
    final cues = media.cues;

    final Widget video = switch (_phase) {
      _Phase.ready => (widget.playerBuilder ?? _defaultPlayer)(
        context,
        _source!,
        media.aspectRatio,
        _onPlayerFailed,
      ),
      _Phase.loading => _Placeholder(
        aspectRatio: media.aspectRatio,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(height: 8),
            Text(l10n.demoLoadingVideo, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      _Phase.failed => _Placeholder(
        aspectRatio: media.aspectRatio,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.demoPlayError,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _retry, child: Text(l10n.retry)),
          ],
        ),
      ),
      _Phase.gone => _Placeholder(
        aspectRatio: media.aspectRatio,
        child: Text(
          l10n.demoGone,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.exerciseName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            video,
            if (cues != null && cues.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                l10n.demoFromCoach,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(cues, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }

  Widget _defaultPlayer(
    BuildContext context,
    String source,
    double aspectRatio,
    VoidCallback onFailed,
  ) => DemoVideoPlayer(
    // A fresh address is a fresh player: the old one holds the dead one.
    key: ValueKey(_attempt),
    source: source,
    aspectRatio: aspectRatio,
    onFailed: onFailed,
  );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.aspectRatio, required this.child});

  final double aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Center(
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    );
  }
}
