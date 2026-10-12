import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/providers/progress_photo_provider.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/widgets/progress_photo_viewer.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

/// The trainee's progress photos, newest first. Reached from the weight screen.
///
/// Free for everyone, and online only: the list is read from the API every time
/// the screen opens and nothing is kept on the device, so a photo survives a
/// reinstall, a second device and the web. `docs/trainer-progress-photos.md`.
class ProgressPhotosScreen extends StatelessWidget {
  /// [provider] is the seam for a test; the app builds its own.
  const ProgressPhotosScreen({super.key, this.provider});

  final ProgressPhotoProvider? provider;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => (provider ?? ProgressPhotoProvider())..load(),
      child: const _Screen(),
    );
  }
}

/// Camera on a phone; everywhere else (desktop, web) only the gallery.
bool get _cameraAvailable =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// The tile grid: two across at 360 dp, three at 390, more as the pane widens.
const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 160,
  mainAxisSpacing: 8,
  crossAxisSpacing: 8,
);

class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<ProgressPhotoProvider>();
    final canAdd = !provider.isLoading && !provider.hasError && provider.enabled;

    return Scaffold(
      appBar: ForgeAppBar(title: l10n.progressPhotos),
      body: ContentPane(child: _body(context, provider, l10n)),
      floatingActionButton:
          canAdd
              ? FloatingActionButton(
                tooltip: l10n.addProgressPhoto,
                onPressed: () => _add(context, provider),
                child: const Icon(Icons.add_a_photo_outlined),
              )
              : null,
    );
  }

  Widget _body(
    BuildContext context,
    ProgressPhotoProvider provider,
    AppLocalizations l10n,
  ) {
    // The four states, in the order they can occur. The error comes before
    // the empty check: a failed read must not say "no photos yet".
    if (provider.isLoading) {
      return _GridSkeleton(label: l10n.consoleLoading);
    }
    if (provider.hasError) {
      return ErrorStateView(
        message: l10n.couldNotLoadBody,
        onRetry: provider.load,
      );
    }
    if (provider.photos.isEmpty && provider.pending.isEmpty) {
      return EmptyStateView(
        icon: Icons.photo_camera_outlined,
        title: l10n.progressPhotosEmptyTitle,
        message:
            provider.enabled
                ? l10n.progressPhotosEmptyBody
                : l10n.progressPhotosUnavailableBody,
        action:
            provider.enabled
                ? FilledButton.icon(
                  onPressed: () => _add(context, provider),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(l10n.addProgressPhoto),
                )
                : null,
      );
    }

    final pending = provider.pending;
    final photos = provider.photos;
    return GridView.builder(
      // Room for the FAB under the last row.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      gridDelegate: _gridDelegate,
      itemCount: pending.length + photos.length,
      itemBuilder: (context, i) {
        if (i < pending.length) {
          return _PendingTile(photo: pending[i], provider: provider);
        }
        final index = i - pending.length;
        return ProgressPhotoThumbnail(
          photo: photos[index],
          onTap:
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder:
                      (_) => ProgressPhotoViewer(
                        photos: photos,
                        initialIndex: index,
                        onDelete: provider.delete,
                      ),
                ),
              ),
        );
      },
    );
  }

  static Future<void> _add(
    BuildContext context,
    ProgressPhotoProvider provider,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final source = await _chooseSource(context);
    if (source == null) return;

    Uint8List bytes;
    try {
      final file = await ImagePicker().pickImage(source: source);
      if (file == null) return;
      bytes = await file.readAsBytes();
    } catch (_) {
      // A refused camera or photo-library permission arrives as an exception.
      messenger.showSnackBar(SnackBar(content: Text(l10n.progressPhotoPickFailed)));
      return;
    }
    if (await provider.add(bytes) == PhotoAddResult.tooLarge) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.progressPhotoTooLarge)));
    }
  }

  static Future<ImageSource?> _chooseSource(BuildContext context) async {
    if (!_cameraAvailable) return ImageSource.gallery;
    final l10n = AppLocalizations.of(context)!;
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder:
          (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text(l10n.progressPhotoTake),
                  onTap: () => Navigator.pop(sheet, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(l10n.progressPhotoChoose),
                  onTap: () => Navigator.pop(sheet, ImageSource.gallery),
                ),
              ],
            ),
          ),
    );
  }
}

/// A photo still on its way: a spinner over the picked image, or, when the
/// upload failed, the words and the two things that can be done about it.
class _PendingTile extends StatelessWidget {
  final PendingPhoto photo;
  final ProgressPhotoProvider provider;

  const _PendingTile({required this.photo, required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label =
        photo.failed ? l10n.progressPhotoUploadFailed : l10n.progressPhotoUploading;
    return Semantics(
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              photo.prepared.thumbnail,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black26),
            ),
            ColoredBox(color: Colors.black.withValues(alpha: 0.6)),
            if (!photo.failed)
              const Center(child: CircularProgressIndicator(color: Colors.white))
            else
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      l10n.progressPhotoUploadFailed,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                        tooltip: l10n.retry,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () => provider.retryUpload(photo),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                        tooltip: l10n.remove,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () => provider.discard(photo),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Grey tiles in the grid's own shape, while the first read is out.
class _GridSkeleton extends StatelessWidget {
  final String label;

  const _GridSkeleton({required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: _gridDelegate,
        itemCount: 9,
        itemBuilder:
            (_, __) => DecoratedBox(
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
      ),
    );
  }
}
