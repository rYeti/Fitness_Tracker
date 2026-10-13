import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Words and tones for check-in states, in one place so the inbox and the
/// Client Detail card can't describe the same status two ways.
extension CheckInStatusLabels on CheckInStatus {
  String label(AppLocalizations l10n) => switch (this) {
    CheckInStatus.notScheduled => l10n.checkInStatusNotScheduled,
    CheckInStatus.upcoming => l10n.checkInStatusUpcoming,
    CheckInStatus.due => l10n.checkInStatusDue,
    CheckInStatus.missed => l10n.checkInStatusMissed,
    CheckInStatus.submitted => l10n.checkInStatusSubmitted,
    CheckInStatus.reviewed => l10n.checkInStatusReviewed,
  };

  /// "To review" needs the coach, so it is the loud one; a late client is a
  /// warning; a missed week is the only bad news.
  StatusTone get tone => switch (this) {
    CheckInStatus.reviewed => StatusTone.ok,
    CheckInStatus.submitted || CheckInStatus.due => StatusTone.warn,
    CheckInStatus.missed => StatusTone.bad,
    CheckInStatus.notScheduled || CheckInStatus.upcoming => StatusTone.ok,
  };

  /// A status with nothing to act on or worry about is left unbadged.
  bool get isQuiet =>
      this == CheckInStatus.notScheduled || this == CheckInStatus.upcoming;
}

extension CheckInMacroLabels on CheckInMacro {
  String label(AppLocalizations l10n) => switch (this) {
    CheckInMacro.protein => l10n.checkInMacroProtein,
    CheckInMacro.carbs => l10n.checkInMacroCarbs,
    CheckInMacro.fat => l10n.checkInMacroFat,
  };
}

/// A [StatusBadge] for [status], or nothing for a quiet one.
class CheckInStatusBadge extends StatelessWidget {
  final CheckInStatus status;
  final bool compact;

  const CheckInStatusBadge({super.key, required this.status, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (status.isQuiet) return const SizedBox.shrink();
    return StatusBadge(
      tone: status.tone,
      label: status.label(AppLocalizations.of(context)!),
      compact: compact,
    );
  }
}
