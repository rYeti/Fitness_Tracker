import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/widgets/demo_video_player.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/licence_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// What the trainer's plan lets them do with a demo video.
///
/// Worked out from the plan the console already holds, to decide what to
/// *offer*. The server decides what is *allowed* and says no on its own, so a
/// stale or missing plan here can only cost a refused request, never a video
/// someone should not have been able to attach.
enum DemoPlan {
  /// Paid and current, or not known yet.
  canEdit,

  /// The Free plan: demo videos come with the paid tiers.
  locked,

  /// A paid plan that has lapsed: what is there stays and is watchable, and
  /// nothing can be changed.
  readOnly,
}

DemoPlan demoPlanOf(TrainerLicence? licence) {
  if (licence == null) return DemoPlan.canEdit;
  if (licence.tier == LicenceTier.free) return DemoPlan.locked;
  return licence.grantsPro ? DemoPlan.canEdit : DemoPlan.readOnly;
}

/// The button on an exercise in the Workout Builder that opens the editor.
///
/// Hidden until the trainer's videos have loaded and the server has said the
/// feature is on: a button that can only fail is worse than none.
class ExerciseDemoButton extends StatelessWidget {
  const ExerciseDemoButton({
    super.key,
    required this.mediaExerciseId,
    required this.exerciseName,
  });

  /// What the demo is filed under — not necessarily the exercise's own id.
  final String mediaExerciseId;
  final String exerciseName;

  @override
  Widget build(BuildContext context) {
    // Nullable: a screen built without the provider (a test, or a console
    // without the feature) simply has no button.
    final demo = context.watch<ExerciseDemoProvider?>();
    if (demo == null) return const SizedBox.shrink();
    if (!demo.isLoaded) {
      // Never loaded and the read failed: say so, with a way to try again,
      // rather than leave the trainer without the feature and without a hint.
      if (!demo.loadFailed || demo.isLoading) return const SizedBox.shrink();
      final l10n = AppLocalizations.of(context)!;
      return IconButton(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        tooltip: '${l10n.demoErrorLoad} ${l10n.retry}',
        icon: const Icon(Icons.refresh_rounded, size: 20),
        onPressed: demo.load,
      );
    }
    if (!demo.capabilities.enabled) return const SizedBox.shrink();
    final plan = demoPlanOf(context.watch<TrainerLicenceProvider?>()?.licence);
    final has = demo.mediaFor(mediaExerciseId) != null;
    final l10n = AppLocalizations.of(context)!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent =
        dark ? ForgeColors.forgeOrange : ForgeColors.forgeOrangeOnLight;

    final label =
        has || plan == DemoPlan.locked ? l10n.demoVideoView : l10n.demoVideoAdd;
    final semantics =
        plan == DemoPlan.locked && !has
            ? l10n.demoVideoLockedFor(exerciseName)
            : has
            ? l10n.demoVideoViewFor(exerciseName)
            : l10n.demoVideoAddFor(exerciseName);

    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: SizedBox(
        height: 44,
        child: OutlinedButton.icon(
          onPressed:
              () => showExerciseDemoEditor(
                context,
                exerciseId: mediaExerciseId,
                exerciseName: exerciseName,
              ),
          icon: Icon(
            plan == DemoPlan.locked && !has
                ? Icons.lock_outline_rounded
                : has
                ? Icons.videocam_rounded
                : Icons.videocam_outlined,
            size: 18,
            color: has ? accent : null,
          ),
          label: Text(label),
        ),
      ),
    );
  }
}

/// Opens the demo editor: a bottom sheet on a phone, a dialog on a desktop.
///
/// The providers are carried across by hand because a route is built under
/// the navigator, which sits above the console's providers.
Future<void> showExerciseDemoEditor(
  BuildContext context, {
  required String exerciseId,
  required String exerciseName,
  Widget Function(BuildContext context, String source)? previewBuilder,
}) {
  final demo = context.read<ExerciseDemoProvider>();
  final licence = context.read<TrainerLicenceProvider?>();

  Widget body(BuildContext _) => MultiProvider(
    providers: [
      ChangeNotifierProvider<ExerciseDemoProvider>.value(value: demo),
      if (licence != null)
        ChangeNotifierProvider<TrainerLicenceProvider>.value(value: licence),
    ],
    child: ExerciseDemoEditor(
      exerciseId: exerciseId,
      exerciseName: exerciseName,
      previewBuilder: previewBuilder,
    ),
  );

  final wide = MediaQuery.of(context).size.width >= 1024;
  if (wide) {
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

class ExerciseDemoEditor extends StatefulWidget {
  const ExerciseDemoEditor({
    super.key,
    required this.exerciseId,
    required this.exerciseName,
    this.previewBuilder,
  });

  final String exerciseId;
  final String exerciseName;

  /// How the stored video is played. A seam: the real player needs the native
  /// media library, which a widget test does not have.
  final Widget Function(BuildContext context, String source)? previewBuilder;

  @override
  State<ExerciseDemoEditor> createState() => _ExerciseDemoEditorState();
}

class _ExerciseDemoEditorState extends State<ExerciseDemoEditor> {
  final _cues = TextEditingController();
  final _cuesFocus = FocusNode();
  late final ExerciseDemoProvider _demo;

  /// The media id the cues field and the preview were last brought in step
  /// with. `_unsynced` before the first build.
  static const _unsynced = Object();
  Object? _syncedFor = _unsynced;
  String? _previewUrl;
  bool _previewFailed = false;
  DemoFailure? _problem;

  @override
  void initState() {
    super.initState();
    _demo = context.read<ExerciseDemoProvider>();
    _cuesFocus.addListener(() {
      if (!_cuesFocus.hasFocus) unawaited(_saveCues());
    });
    if (!_demo.isLoaded) unawaited(_demo.load());

    // Filled now rather than on the first frame, so the field never opens
    // empty and then fills in.
    final media = _demo.mediaFor(widget.exerciseId);
    _syncedFor = media?.id;
    if (media != null) {
      _cues.text = media.cues ?? '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadPreview(media.id));
      });
    }
  }

  @override
  void dispose() {
    // The sheet can be dismissed with the field still focused; the provider
    // outlives this widget, so what was typed is not lost with it.
    final media = _demo.mediaFor(widget.exerciseId);
    if (media != null && _cues.text.trim() != (media.cues ?? '')) {
      unawaited(_demo.setCues(widget.exerciseId, _cues.text));
    }
    _cues.dispose();
    _cuesFocus.dispose();
    super.dispose();
  }

  Future<void> _saveCues() async {
    final failure = await _demo.setCues(widget.exerciseId, _cues.text);
    if (mounted) setState(() => _problem = failure);
  }

  /// Keeps the cues field and the preview in step with the video held now: a
  /// replacement is a different video, with its own address. Done after the
  /// frame, not during it — setting a controller's text while a build is
  /// running notifies the field that is being built.
  void _syncTo(ExerciseMedia? media) {
    final id = media?.id;
    if (_syncedFor == id) return;
    _syncedFor = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _syncedFor != id) return;
      setState(() {
        _previewUrl = null;
        _previewFailed = false;
      });
      if (media == null) return;
      _cues.text = media.cues ?? '';
      unawaited(_loadPreview(media.id));
    });
  }

  Future<void> _loadPreview(String mediaId) async {
    try {
      final url = await _demo.previewUrl(widget.exerciseId);
      if (!mounted || _syncedFor != mediaId) return;
      setState(() => _previewUrl = url.url.toString());
    } catch (_) {
      if (!mounted || _syncedFor != mediaId) return;
      setState(() => _previewFailed = true);
    }
  }

  Future<void> _remove() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.demoVideoRemoveTitle),
            content: Text(l10n.demoVideoRemoveBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.remove),
              ),
            ],
          ),
    );
    if (confirmed != true) return;
    final failure = await _demo.remove(widget.exerciseId);
    if (mounted) setState(() => _problem = failure);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final demo = context.watch<ExerciseDemoProvider>();
    final plan = demoPlanOf(context.watch<TrainerLicenceProvider?>()?.licence);
    final media = demo.mediaFor(widget.exerciseId);
    final upload = demo.uploadFor(widget.exerciseId);
    _syncTo(media);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 8,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.demoVideoTitle,
                      style: TextStyle(
                        fontFamily: 'Montserrat',
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: l10n.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Text(
              widget.exerciseName,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.demoVideoSubtitle,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 13,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (media == null && plan == DemoPlan.locked)
              _LockedCard(onSeePlans: _openPlans)
            else if (!demo.isLoaded)
              _LoadState(demo: demo)
            else if (!demo.capabilities.enabled)
              _Notice(text: l10n.demoErrorDisabled)
            else
              ..._content(context, demo, plan, media, upload),
            if (_problem != null) ...[
              const SizedBox(height: 12),
              _Notice(
                text: _failureText(context, _problem!, demo, upload),
                isError: true,
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openPlans() {
    final licence = context.read<TrainerLicenceProvider?>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LicenceScreen(provider: licence)),
    );
  }

  List<Widget> _content(
    BuildContext context,
    ExerciseDemoProvider demo,
    DemoPlan plan,
    ExerciseMedia? media,
    DemoUploadState upload,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final fmt = DisplayFormat.of(context);
    final canEdit = plan == DemoPlan.canEdit;
    final caps = demo.capabilities;

    if (upload.isBusy) {
      return [
        _UploadProgress(
          demo: demo,
          exerciseId: widget.exerciseId,
          upload: upload,
        ),
      ];
    }

    final widgets = <Widget>[];

    if (upload.phase == DemoUploadPhase.failed) {
      widgets
        ..add(
          _Notice(
            text: _failureText(context, upload.failure!, demo, upload),
            isError: true,
          ),
        )
        ..add(const SizedBox(height: 12))
        ..add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (upload.failure == DemoFailure.uploadFailed &&
                  upload.picked != null)
                SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: () => unawaited(demo.retry(widget.exerciseId)),
                    child: Text(l10n.retry),
                  ),
                ),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  onPressed: () {
                    demo.dismissFailure(widget.exerciseId);
                    unawaited(demo.choose(widget.exerciseId));
                  },
                  child: Text(l10n.demoVideoChoose),
                ),
              ),
            ],
          ),
        )
        ..add(const SizedBox(height: 16));
    }

    if (media == null) {
      widgets
        ..add(_EmptyState(l10n: l10n, colors: colors))
        ..add(const SizedBox(height: 16))
        ..add(
          _ChooseButtons(
            demo: demo,
            exerciseId: widget.exerciseId,
            enabled: canEdit,
          ),
        );
    } else {
      final aspect =
          media.width > 0 && media.height > 0
              ? media.width / media.height
              : 16 / 9;
      widgets
        ..add(_preview(context, aspect))
        ..add(const SizedBox(height: 8))
        ..add(
          Text(
            _infoLine([
              _seconds(fmt, media.durationMs),
              _megabytes(fmt, media.byteLength),
            ]),
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: colors.onSurfaceVariant,
            ),
          ),
        )
        ..add(const SizedBox(height: 16))
        ..add(
          TextFormField(
            controller: _cues,
            focusNode: _cuesFocus,
            enabled: canEdit,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.newline,
            decoration: InputDecoration(
              labelText: l10n.demoVideoCuesLabel,
              hintText: l10n.demoVideoCuesHint,
              isDense: true,
            ),
            style: const TextStyle(fontFamily: 'Exo 2', fontSize: 13),
          ),
        )
        ..add(const SizedBox(height: 12))
        ..add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ChooseButtons(
                demo: demo,
                exerciseId: widget.exerciseId,
                enabled: canEdit,
                replace: true,
              ),
              SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: canEdit ? _remove : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(l10n.remove),
                ),
              ),
            ],
          ),
        );
    }

    if (plan == DemoPlan.readOnly) {
      widgets
        ..add(const SizedBox(height: 12))
        ..add(_Notice(text: l10n.demoVideoLapsedNote));
    } else if (canEdit) {
      widgets
        ..add(const SizedBox(height: 12))
        ..add(
          Text(
            l10n.demoVideoLimits(
              fmt.decimal(caps.maxDurationSeconds, digits: 0),
              _megabytes(fmt, caps.maxBytes),
            ),
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: colors.onSurfaceVariant,
            ),
          ),
        );
    }
    return widgets;
  }

  Widget _preview(BuildContext context, double aspect) {
    final l10n = AppLocalizations.of(context)!;
    final url = _previewUrl;
    if (_previewFailed) {
      return AspectRatio(
        aspectRatio: aspect,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.demoErrorPreview),
              TextButton(
                onPressed: () {
                  setState(() => _previewFailed = false);
                  final id = _syncedFor;
                  if (id is String) unawaited(_loadPreview(id));
                },
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
      );
    }
    if (url == null) {
      return AspectRatio(
        aspectRatio: aspect,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final builder = widget.previewBuilder;
    return builder != null
        ? builder(context, url)
        : DemoVideoPlayer(
          key: ValueKey(url),
          source: url,
          aspectRatio: aspect,
          onFailed: () {
            if (mounted) setState(() => _previewFailed = true);
          },
        );
  }

  String _failureText(
    BuildContext context,
    DemoFailure failure,
    ExerciseDemoProvider demo,
    DemoUploadState upload,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final fmt = DisplayFormat.of(context);
    final caps = demo.capabilities;
    return switch (failure) {
      DemoFailure.unsupportedType => l10n.demoErrorUnsupported,
      DemoFailure.tooLarge => l10n.demoErrorTooLarge(
        _megabytes(fmt, upload.picked?.length ?? 0),
        _megabytes(fmt, caps.maxBytes),
      ),
      DemoFailure.tooLong => l10n.demoErrorTooLong(
        fmt.decimal(upload.info?.duration.inSeconds ?? 0, digits: 0),
        fmt.decimal(caps.maxDurationSeconds, digits: 0),
      ),
      DemoFailure.unplayable => l10n.demoErrorUnplayable,
      DemoFailure.uploadFailed => l10n.demoErrorUpload,
      DemoFailure.paidPlanRequired => l10n.demoErrorPaidPlan,
      DemoFailure.licenceLapsed => l10n.errorLicenceLapsedWrite,
      DemoFailure.notFound => l10n.demoErrorNotFound,
      DemoFailure.disabled => l10n.demoErrorDisabled,
      DemoFailure.loadFailed => l10n.demoErrorLoad,
      DemoFailure.saveCuesFailed => l10n.demoErrorSaveCues,
      DemoFailure.removeFailed => l10n.demoErrorRemove,
    };
  }
}

/// "clip.mp4 · 12 s · 4,8 MB", leaving out what is not known.
String _infoLine(List<String> parts) =>
    parts.where((p) => p.isNotEmpty).join(' · ');

String _megabytes(DisplayFormat fmt, int bytes) =>
    '${fmt.decimal(bytes / (1024 * 1024), digits: 1)} MB';

String _seconds(DisplayFormat fmt, int ms) =>
    '${fmt.decimal((ms / 1000).round(), digits: 0)} s';

class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.onSeePlans});
  final VoidCallback onSeePlans;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.demoVideoLockedTitle,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.demoVideoLockedBody,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 13,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: onSeePlans,
              child: Text(l10n.demoVideoSeePlans),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.l10n, required this.colors});
  final AppLocalizations l10n;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.videocam_outlined, size: 40, color: colors.onSurfaceVariant),
        const SizedBox(height: 8),
        Text(
          l10n.demoVideoEmptyTitle,
          style: TextStyle(
            fontFamily: 'Exo 2',
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.demoVideoEmptyBody,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Exo 2',
            fontSize: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ChooseButtons extends StatelessWidget {
  const _ChooseButtons({
    required this.demo,
    required this.exerciseId,
    required this.enabled,
    this.replace = false,
  });

  final ExerciseDemoProvider demo;
  final String exerciseId;
  final bool enabled;
  final bool replace;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final choose = SizedBox(
      height: 44,
      child: FilledButton.icon(
        onPressed: enabled ? () => unawaited(demo.choose(exerciseId)) : null,
        icon: const Icon(Icons.video_library_outlined, size: 18),
        label: Text(replace ? l10n.demoVideoReplace : l10n.demoVideoChoose),
      ),
    );
    if (!demo.canRecord || replace) return choose;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        choose,
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            onPressed:
                enabled
                    ? () => unawaited(demo.choose(exerciseId, record: true))
                    : null,
            icon: const Icon(Icons.fiber_manual_record_outlined, size: 18),
            label: Text(l10n.demoVideoRecord),
          ),
        ),
      ],
    );
  }
}

class _UploadProgress extends StatelessWidget {
  const _UploadProgress({
    required this.demo,
    required this.exerciseId,
    required this.upload,
  });
  final ExerciseDemoProvider demo;
  final String exerciseId;
  final DemoUploadState upload;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final fmt = DisplayFormat.of(context);
    final picked = upload.picked;
    final progress = upload.progress;
    final percent =
        progress == null
            ? null
            : '${fmt.decimal((progress * 100).round(), digits: 0)}%';

    final label = switch (upload.phase) {
      DemoUploadPhase.checking => l10n.demoVideoChecking,
      DemoUploadPhase.confirming => l10n.demoVideoConfirming,
      _ => l10n.demoVideoUploading(percent ?? ''),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picked != null)
          Text(
            _infoLine([
              picked.name,
              if (upload.info != null)
                _seconds(fmt, upload.info!.duration.inMilliseconds),
              _megabytes(fmt, picked.length),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 12,
              color: colors.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          label: label,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 8,
              value:
                  upload.phase == DemoUploadPhase.uploading ? progress : null,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontFamily: 'Exo 2', fontSize: 13)),
        const SizedBox(height: 12),
        if (upload.phase == DemoUploadPhase.uploading)
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: 44,
              child: OutlinedButton(
                onPressed: () => demo.cancel(exerciseId),
                child: Text(l10n.cancel),
              ),
            ),
          ),
      ],
    );
  }
}

class _LoadState extends StatelessWidget {
  const _LoadState({required this.demo});
  final ExerciseDemoProvider demo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (demo.loadFailed && !demo.isLoading) {
      return Column(
        children: [
          _Notice(text: l10n.demoErrorLoad, isError: true),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => unawaited(demo.load()),
              child: Text(l10n.retry),
            ),
          ),
        ],
      );
    }
    return Semantics(
      label: l10n.demoVideoChecking,
      child: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.isError = false});
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
          size: 18,
          color: isError ? ForgeColors.statusBad : colors.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 13,
              color: isError ? ForgeColors.statusBad : colors.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
