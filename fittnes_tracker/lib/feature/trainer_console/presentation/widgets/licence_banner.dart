import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:flutter/material.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A one-line notice with an icon, a tone, and an action. Colour is paired with
/// an icon and explicit copy so it carries without being seen as colour.
class ConsoleBanner extends StatelessWidget {
  final IconData icon;
  /// The banner's status. Its wash and its foreground come from
  /// [StatusBadge.tintOf]/[StatusBadge.foregroundOf]: the raw tone as text on
  /// its own wash put the amber "Upgrade" at about 1.8:1.
  final StatusTone tone;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const ConsoleBanner({
    super.key,
    required this.icon,
    required this.tone,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.stackAction = false,
    this.onDismiss,
  });

  /// Puts the action on its own line under the message, for a banner that
  /// also shows on a 360 px phone with a long message: beside it, the message
  /// is squeezed to a word a line (docs/text-wrap-check.md).
  final bool stackAction;

  /// A close button inside the banner's top-right corner. Beside the banner it
  /// made the banner narrower than the cards under it (#255).
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final foreground = StatusBadge.foregroundOf(tone, brightness);
    return Semantics(
      container: true,
      label: message,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: StatusBadge.tintOf(tone, brightness),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: foreground.withValues(alpha: 0.4)),
        ),
        child: _layout(colors, foreground, AppLocalizations.of(context)!),
      ),
    );
  }

  Widget _layout(ColorScheme colors, Color foreground, AppLocalizations l10n) {
    final text = Row(
      children: [
        Icon(icon, size: 20, color: foreground),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 13,
              color: colors.onSurface,
            ),
          ),
        ),
        if (onDismiss != null)
          IconButton(
            tooltip: l10n.dismiss,
            onPressed: onDismiss,
            icon: Icon(Icons.close, size: 18, color: foreground),
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
          ),
      ],
    );
    if (actionLabel == null || onAction == null) return text;
    final action = TextButton(
      onPressed: onAction,
      style: TextButton.styleFrom(
        foregroundColor: foreground,
        minimumSize: const Size(44, 44),
      ),
      child: Text(actionLabel!),
    );
    if (stackAction) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          text,
          Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      );
    }
    return Row(
      children: [Expanded(child: text), const SizedBox(width: 8), action],
    );
  }
}

/// The banner a trainer's own licence state warrants, or null when the plan is
/// healthy and has room.
///
/// Ordered by severity: a lapsed licence matters more than a full one, because
/// a lapsed licence has also taken every client's Pro with it.
class LicenceBanner extends StatelessWidget {
  final TrainerLicence licence;
  final VoidCallback? onManage;

  const LicenceBanner({super.key, required this.licence, this.onManage});

  static bool isWarranted(TrainerLicence licence) =>
      licence.isReadOnly || licence.isInGrace || licence.isFull;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (licence.isReadOnly) {
      return ConsoleBanner(
        icon: Icons.lock_outline,
        tone: StatusTone.bad,
        message: l10n.licenceLapsedBanner,
        actionLabel: l10n.licenceRenew,
        onAction: onManage,
      );
    }

    if (licence.isInGrace) {
      return ConsoleBanner(
        icon: Icons.warning_amber_outlined,
        tone: StatusTone.warn,
        message: l10n.licenceGraceBanner(
          _formatDate(context, licence.graceEndsAt!),
        ),
        actionLabel: l10n.licenceFixPayment,
        onAction: onManage,
      );
    }

    if (licence.isOverLimit) {
      return ConsoleBanner(
        icon: Icons.people_outline,
        tone: StatusTone.bad,
        message: l10n.licenceOverLimitBanner(
          licence.seatsUsed,
          licence.seatLimit,
        ),
        actionLabel: l10n.licenceUpgrade,
        onAction: onManage,
      );
    }

    if (licence.isFull) {
      return ConsoleBanner(
        icon: Icons.people_outline,
        tone: StatusTone.warn,
        message: l10n.licenceFullBanner(
          licence.seatLimit,
          licence.tier.localizedLabel(l10n),
        ),
        actionLabel: l10n.licenceUpgrade,
        onAction: onManage,
      );
    }

    return const SizedBox.shrink();
  }
}

/// What a *trainee* is told when the Pro they get through their trainer is
/// about to stop. They didn't do anything wrong, so this warns ahead of time
/// and offers them a way to keep it rather than letting a feature silently lock.
class TraineeProLapsingBanner extends StatelessWidget {
  final DateTime endsAt;
  final VoidCallback? onSeePlans;

  const TraineeProLapsingBanner({
    super.key,
    required this.endsAt,
    this.onSeePlans,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ConsoleBanner(
      icon: Icons.info_outline,
      tone: StatusTone.warn,
      message: l10n.traineeProLapsingBanner(_formatDate(context, endsAt)),
      actionLabel: l10n.traineeKeepPro,
      onAction: onSeePlans,
    );
  }
}

/// Day + abbreviated month in the active locale — the previous month-first
/// format printed "Sep 3" and broke the contract for grace warnings.
String _formatDate(BuildContext context, DateTime date) {
  return DisplayFormat.of(context).dayMonth(date);
}
