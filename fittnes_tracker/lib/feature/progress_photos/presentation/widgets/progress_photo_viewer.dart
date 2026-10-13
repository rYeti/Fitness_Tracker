import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// A photo, full screen: swipe or use the arrows to move between photos, pinch
/// to zoom. [onDelete] is the trainee's alone: the Trainer Console passes
/// none, and so shows no delete action.
class ProgressPhotoViewer extends StatefulWidget {
  final List<ProgressPhoto> photos;
  final int initialIndex;

  /// Deletes a photo and says whether the server confirmed it.
  final Future<bool> Function(ProgressPhoto photo)? onDelete;

  const ProgressPhotoViewer({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.onDelete,
  });

  @override
  State<ProgressPhotoViewer> createState() => _ProgressPhotoViewerState();
}

class _ProgressPhotoViewerState extends State<ProgressPhotoViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late final List<ProgressPhoto> _photos = [...widget.photos];
  late int _index = widget.initialIndex;
  bool _deleting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int to) => _controller.animateToPage(
    to,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
  );

  Future<void> _confirmDelete() async {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final photo = _photos[_index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            title: Text(
              l10n.deleteProgressPhoto,
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: colors.onSurface,
              ),
            ),
            content: Text(
              '${DisplayFormat.of(ctx).longDate(photo.takenAt.toLocal())}\n'
              '${l10n.deleteProgressPhotoConfirm}',
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 14,
                color: colors.onSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant,
                  minimumSize: const Size(44, 44),
                ),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(
                  foregroundColor: ForgeColors.statusBadFor(
                    Theme.of(ctx).brightness,
                  ),
                  minimumSize: const Size(44, 44),
                ),
                child: Text(l10n.delete),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    final deleted = await widget.onDelete!(photo);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (!deleted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.progressPhotoDeleteFailed)));
      return;
    }
    if (_photos.length == 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _photos.removeAt(_index);
      if (_index >= _photos.length) _index = _photos.length - 1;
    });
    _controller.jumpToPage(_index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final photo = _photos[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: ForgeAppBar(
        title: DisplayFormat.of(context).longDate(photo.takenAt.toLocal()),
        actions: [
          if (widget.onDelete != null)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.white),
              tooltip: l10n.deleteProgressPhoto,
              onPressed: _deleting ? null : _confirmDelete,
            ),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder:
                (context, i) => InteractiveViewer(
                  child: Center(
                    child: Image.network(
                      _photos[i].url.toString(),
                      fit: BoxFit.contain,
                      semanticLabel: l10n.progressPhotoSemantics(
                        DisplayFormat.of(
                          context,
                        ).longDate(_photos[i].takenAt.toLocal()),
                      ),
                      loadingBuilder:
                          (context, child, progress) =>
                              progress == null
                                  ? child
                                  : const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                      errorBuilder:
                          (context, _, __) => _LoadFailed(
                            message: l10n.progressPhotoLoadFailed,
                          ),
                    ),
                  ),
                ),
          ),
          if (_photos.length > 1) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: _Arrow(
                icon: Icons.chevron_left,
                tooltip: l10n.progressPhotoPrevious,
                onPressed: _index > 0 ? () => _go(_index - 1) : null,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: _Arrow(
                icon: Icons.chevron_right,
                tooltip: l10n.progressPhotoNext,
                onPressed:
                    _index < _photos.length - 1 ? () => _go(_index + 1) : null,
              ),
            ),
          ],
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                // On a scrim: the photo under it can be any colour, light ones included.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Text(
                      l10n.progressPhotoPosition(_index + 1, _photos.length),
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _Arrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 32),
      tooltip: tooltip,
      onPressed: onPressed,
      color: Colors.white,
      disabledColor: Colors.white24,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: Colors.black38,
      ),
    );
  }
}

/// What a photo shows when its bytes can't be fetched or decoded: an expired
/// URL, a deleted object, an upload that was not an image.
class _LoadFailed extends StatelessWidget {
  final String message;
  final bool compact;

  const _LoadFailed({required this.message, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined, color: Colors.white70),
          if (!compact) ...[
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 14,
                color: Colors.white70,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One photo's thumbnail, cropped to fill its box, with the date on a dark
/// scrim and the whole tile one button that opens [onTap]. Shared by the
/// trainee's grid and the console's strip.
class ProgressPhotoThumbnail extends StatelessWidget {
  final ProgressPhoto photo;
  final VoidCallback onTap;

  const ProgressPhotoThumbnail({
    super.key,
    required this.photo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final date = DisplayFormat.of(context).dayMonthYear(photo.takenAt.toLocal());
    return Semantics(
      button: true,
      label: l10n.progressPhotoSemantics(
        DisplayFormat.of(context).longDate(photo.takenAt.toLocal()),
      ),
      excludeSemantics: true,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  photo.thumbUrl.toString(),
                  fit: BoxFit.cover,
                  errorBuilder:
                      (context, _, __) =>
                          _LoadFailed(message: l10n.progressPhotoLoadFailed, compact: true),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    color: Colors.black.withValues(alpha: 0.6),
                    // 4, not 8: at 360 dp the console's tile is 93 px, and a German
                    // "12. Sept. 2026" is 79 px wide, which 8 px a side cut to
                    // "12. Sept. 202…" (found by the browser sweep).
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Text(
                      date,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
