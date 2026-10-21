import 'package:flutter/material.dart';

import 'package:ForgeForm/core/utils/plan_run_out.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// "Plan ends in 3 days" (amber) or "Plan ended" (red) for a client whose
/// trainer-laid Cycle is running out, and nothing otherwise. [endsOn] is the
/// day the plan's last session falls on; the rule is [planRunOut]'s.
class PlanRunOutBadge extends StatelessWidget {
  final DateTime? endsOn;
  /// The viewer's today; a test passes its own.
  final DateTime? now;

  const PlanRunOutBadge({super.key, required this.endsOn, this.now});

  /// The sentence for [state], for a badge or a banner.
  static String labelOf(AppLocalizations l10n, PlanRunOut state) => switch (state) {
    PlanEndsIn(:final days) => l10n.planEndsIn(days),
    PlanEnded() => l10n.planEnded,
  };

  static StatusTone toneOf(PlanRunOut state) => switch (state) {
    PlanEndsIn() => StatusTone.warn,
    PlanEnded() => StatusTone.bad,
  };

  @override
  Widget build(BuildContext context) {
    final state = planRunOut(endsOn, now ?? DateTime.now());
    if (state == null) return const SizedBox.shrink();
    return StatusBadge(
      tone: toneOf(state),
      label: labelOf(AppLocalizations.of(context)!, state),
    );
  }
}
