import 'package:flutter/material.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

/// "Set by your trainer", beside a goal the user's trainer chose — the one
/// line every trainee screen shows where a trainer's nutrition target stands
/// in for the user's own goal. An icon and words, never colour alone.
///
/// [dayKind] ("Training day" / "Rest day") follows it when the trainer set
/// separate rest-day targets, so the user can see why today's number differs
/// from yesterday's. See docs/trainer-nutrition-targets.md.
class TrainerTargetsNote extends StatelessWidget {
  final String? dayKind;

  const TrainerTargetsNote({super.key, this.dayKind});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final text =
        dayKind == null
            ? l10n.setByYourTrainer
            : '${l10n.setByYourTrainer} · $dayKind';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.sports_outlined, size: 16, color: style?.color),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}
