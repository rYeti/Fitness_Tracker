import 'package:flutter/material.dart';

import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// "Set by your trainer", beside a goal the user's trainer chose — the one
/// line every trainee screen shows where a trainer's nutrition target stands
/// in for the user's own goal. An icon and words, never colour alone.
///
/// [dayKind] ("Training day" / "Rest day") follows it when the set in force
/// has separate rest-day targets, so the user can see why today's number
/// differs from yesterday's. With [setByTrainer] false — the user's own
/// rest-day goals — the day's kind stands alone. See
/// docs/trainer-nutrition-targets.md and docs/own-nutrition-goals.md.
class TrainerTargetsNote extends StatelessWidget {
  final String? dayKind;
  final bool setByTrainer;

  const TrainerTargetsNote({super.key, this.dayKind, this.setByTrainer = true});

  /// The note for whatever [goals] holds the user to, or null when there is
  /// nothing to say: their own goals, the same on every day.
  static TrainerTargetsNote? forGoals(
    UserGoalsProvider goals,
    AppLocalizations l10n, {
    required bool trainingDay,
  }) {
    final dayKind = goals.inForce.hasRestDay
        ? (trainingDay ? l10n.trainingDay : l10n.restDay)
        : null;
    if (!goals.targetsSetByTrainer && dayKind == null) return null;
    return TrainerTargetsNote(
      dayKind: dayKind,
      setByTrainer: goals.targetsSetByTrainer,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final text =
        !setByTrainer
            ? dayKind ?? ''
            : dayKind == null
            ? l10n.setByYourTrainer
            : '${l10n.setByYourTrainer} · $dayKind';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          setByTrainer ? Icons.sports_outlined : Icons.event_outlined,
          size: 16,
          color: style?.color,
        ),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: style)),
      ],
    );
  }
}
