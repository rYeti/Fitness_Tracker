import 'package:ForgeForm/core/avatars/avatar_provider.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

/// Camera on a phone; everywhere else (desktop, web) only the gallery.
bool get _cameraAvailable =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

enum _Choice { camera, gallery, remove }

/// The account screen's own avatar with the action that changes it, and a line
/// saying who sees it. The action is absent while the server can't store a
/// picture (or nobody has asked it yet). docs/profile-pictures.md.
class ProfilePictureEditor extends StatelessWidget {
  const ProfilePictureEditor({super.key, required this.name, this.pick});

  /// The user's full name, for the initials shown when there is no picture.
  final String name;

  /// For tests: stands in for the camera or gallery.
  final Future<Uint8List?> Function(ImageSource source)? pick;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final avatars = context.watch<AvatarProvider?>();
    final canEdit = avatars != null && avatars.enabled;

    return Column(
      children: [
        SizedBox(
          width: 104,
          height: 92,
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: ClientAvatar(
                  initials: ClientAvatar.initialsFor(name),
                  clientId: name,
                  self: true,
                  size: 80,
                ),
              ),
              if (avatars?.busy ?? false)
                Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox.square(
                    dimension: 80,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.black45,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          semanticsLabel: l10n.profilePictureSaving,
                        ),
                      ),
                    ),
                  ),
                ),
              if (canEdit)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IconButton.filled(
                    onPressed: avatars.busy ? null : () => _edit(context, avatars),
                    tooltip: l10n.profilePictureChange,
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    style: IconButton.styleFrom(
                      backgroundColor: ForgeColors.forgeOrangeFill,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  ),
                ),
            ],
          ),
        ),
        if (canEdit) ...[
          const SizedBox(height: 8),
          Text(
            l10n.profilePictureVisibility,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _edit(BuildContext context, AvatarProvider avatars) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showModalBottomSheet<_Choice>(
      context: context,
      builder:
          (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_cameraAvailable)
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: Text(l10n.progressPhotoTake),
                    onTap: () => Navigator.pop(sheet, _Choice.camera),
                  ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text(l10n.progressPhotoChoose),
                  onTap: () => Navigator.pop(sheet, _Choice.gallery),
                ),
                if (avatars.hasMine)
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: Text(l10n.profilePictureRemove),
                    onTap: () => Navigator.pop(sheet, _Choice.remove),
                  ),
              ],
            ),
          ),
    );
    if (choice == null || !context.mounted) return;

    if (choice == _Choice.remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder:
            (dialog) => AlertDialog(
              title: Text(l10n.profilePictureRemoveConfirm),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(
                    l10n.remove,
                    style: TextStyle(color: Theme.of(dialog).colorScheme.error),
                  ),
                ),
              ],
            ),
      );
      if (confirmed == true && !await avatars.removeMine()) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.profilePictureRemoveFailed)),
        );
      }
      return;
    }

    final source =
        choice == _Choice.camera ? ImageSource.camera : ImageSource.gallery;
    Uint8List? bytes;
    try {
      bytes = await (pick ?? _pickImage)(source);
    } catch (_) {
      // A refused camera or photo-library permission arrives as an exception.
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.progressPhotoPickFailed)),
      );
      return;
    }
    if (bytes == null) return;
    final message = switch (await avatars.setMine(bytes)) {
      AvatarChange.done => null,
      AvatarChange.tooLarge => l10n.progressPhotoTooLarge,
      AvatarChange.failed => l10n.profilePictureFailed,
    };
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  static Future<Uint8List?> _pickImage(ImageSource source) async =>
      (await ImagePicker().pickImage(source: source))?.readAsBytes();
}
