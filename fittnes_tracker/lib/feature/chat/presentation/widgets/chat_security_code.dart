import 'package:flutter/material.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/feature/chat/domain/chat_key_continuity.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Shown in a thread whose partner's keys changed: the next send waits until
/// the user accepts. See docs/chat-key-continuity.md.
///
/// Toned like `RefreshFailedNotice` (StatusBadge's warn wash, the icon in the
/// tone, the words in `onSurface`) and worded to be calm: almost every change
/// is a reinstall or a new browser, and a notice that reads like an alarm
/// teaches people to tap through it. Both actions are always visible, so the
/// cheap path (Accept) is one tap and the careful one (Compare) is one more.
class ChatKeyChangeNotice extends StatelessWidget {
  final ChatProvider chat;
  final String otherPartyId;
  final String otherPartyName;

  const ChatKeyChangeNotice({
    super.key,
    required this.chat,
    required this.otherPartyId,
    required this.otherPartyName,
  });

  @override
  Widget build(BuildContext context) {
    if (!chat.keyChangedFor(otherPartyId)) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final onSurface = theme.colorScheme.onSurface;
    final message = l10n.chatKeyChanged(otherPartyName);
    final held = l10n.chatKeyChangedHeld;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: StatusBadge.tintOf(StatusTone.warn, brightness),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.lock_reset_rounded,
                      size: 16,
                      color: StatusBadge.foregroundOf(StatusTone.warn, brightness),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label: '$message $held',
                    excludeSemantics: true,
                    child: Text(
                      '$message $held',
                      style: TextStyle(
                        fontFamily: 'Exo 2',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => showChatSecurityCode(
                    context,
                    chat: chat,
                    otherPartyId: otherPartyId,
                    otherPartyName: otherPartyName,
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: onSurface,
                  ),
                  child: Text(l10n.chatKeyCompare),
                ),
                TextButton(
                  onPressed: () => chat.acceptKeyChange(otherPartyId),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: onSurface,
                  ),
                  child: Text(l10n.chatKeyAccept),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The thread menu's way to the security code: an icon button for a header.
class ChatSecurityCodeButton extends StatelessWidget {
  final ChatProvider chat;
  final String otherPartyId;
  final String otherPartyName;
  final Color? color;

  const ChatSecurityCodeButton({
    super.key,
    required this.chat,
    required this.otherPartyId,
    required this.otherPartyName,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: AppLocalizations.of(context)!.chatSecurityCode,
      onPressed: () => showChatSecurityCode(
        context,
        chat: chat,
        otherPartyId: otherPartyId,
        otherPartyName: otherPartyName,
      ),
      icon: const Icon(Icons.verified_user_outlined),
      color: color,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    );
  }
}

/// Opens the security code for the conversation with [otherPartyId].
Future<void> showChatSecurityCode(
  BuildContext context, {
  required ChatProvider chat,
  required String otherPartyId,
  required String otherPartyName,
}) => showDialog<void>(
  context: context,
  builder: (_) => ChatSecurityCodeDialog(
    chat: chat,
    otherPartyId: otherPartyId,
    otherPartyName: otherPartyName,
  ),
);

/// Both people's keys as one 60-digit code, the same on both phones, to be
/// compared out of band. With a changed key it also offers the accept.
class ChatSecurityCodeDialog extends StatefulWidget {
  final ChatProvider chat;
  final String otherPartyId;
  final String otherPartyName;

  const ChatSecurityCodeDialog({
    super.key,
    required this.chat,
    required this.otherPartyId,
    required this.otherPartyName,
  });

  @override
  State<ChatSecurityCodeDialog> createState() => _ChatSecurityCodeDialogState();
}

class _ChatSecurityCodeDialogState extends State<ChatSecurityCodeDialog> {
  late final Future<String?> _code = widget.chat.securityCode(
    widget.otherPartyId,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final changed = widget.chat.keyChangedFor(widget.otherPartyId);

    return AlertDialog(
      title: Text(l10n.chatSecurityCode),
      content: SizedBox(
        width: 360,
        child: FutureBuilder<String?>(
          future: _code,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return SizedBox(
                height: 120,
                child: LoadingSkeleton(
                  rows: 2,
                  rowHeight: 40,
                  semanticsLabel: l10n.chatSecurityCode,
                ),
              );
            }
            final code = snapshot.data;
            if (code == null) {
              return Text(
                l10n.chatSecurityCodeUnavailable,
                style: TextStyle(color: colors.onSurfaceVariant),
              );
            }
            final groups = ChatKeyFingerprint.groups(code);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: l10n.chatSecurityCodeDigits(groups.join(', ')),
                  excludeSemantics: true,
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      for (final group in groups)
                        Text(
                          group,
                          style: const TextStyle(
                            fontFamily: 'Montserrat',
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                            letterSpacing: 1,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.chatSecurityCodeBody(widget.otherPartyName),
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (changed)
          FilledButton(
            onPressed: () {
              widget.chat.acceptKeyChange(widget.otherPartyId);
              Navigator.of(context).pop();
            },
            style: FilledButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: ForgeColors.forgeOrangeFill,
              foregroundColor: Colors.white,
            ),
            child: Text(l10n.chatSecurityCodeAcceptNew),
          ),
      ],
    );
  }
}
