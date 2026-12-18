import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class WeightProgressCard extends StatelessWidget {
  // Each null until the user gives it; the card shows what it has and says
  // what is missing rather than filling it in.
  final double? currentWeight;
  final double? startingWeight;
  final double? goalWeight;
  final double? progress; // Value between 0.0 and 1.0
  final String? completionEstimate;

  const WeightProgressCard({
    Key? key,
    required this.currentWeight,
    required this.startingWeight,
    required this.goalWeight,
    required this.progress,
    this.completionEstimate,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final title = Padding(
      // Extra right padding only here — two icon buttons (≈96 px) sit above this row
      padding: const EdgeInsets.only(right: 96),
      child: Text(
        l10n.weightProgress,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final currentWeight = this.currentWeight;
    final startingWeight = this.startingWeight;
    final goalWeight = this.goalWeight;
    final progress = this.progress;
    if (currentWeight == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            const SizedBox(height: 8),
            Text(l10n.noWeightRecordsYet, style: hintStyle),
          ],
        ),
      );
    }
    final currentText = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: DisplayFormat.of(context).decimal(currentWeight),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          TextSpan(
            text: ' kg',
            style: TextStyle(
              fontSize: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    if (startingWeight == null || goalWeight == null || progress == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            const SizedBox(height: 8),
            currentText,
            const SizedBox(height: 8),
            Text(l10n.weightNoGoalSet, style: hintStyle),
          ],
        ),
      );
    }
    final isWeightLoss = startingWeight > goalWeight;
    final weightChange = currentWeight - startingWeight;
    final isPositiveProgress =
        isWeightLoss ? weightChange < 0 : weightChange > 0;
    // What the chip shows, "0.0 kg", is no change, whichever way the raw
    // difference leans: it read as a red rising arrow (#255).
    final unchanged = weightChange.abs() < 0.05;

    // The status-badge pair for the theme in use. Fixed light pastels drew
    // a pale pill on the dark card. No tone for no change.
    final tone = isPositiveProgress ? StatusTone.ok : StatusTone.bad;
    final badgeColor = unchanged
        ? theme.colorScheme.surfaceContainerHighest
        : StatusBadge.tintOf(tone, theme.brightness);
    final badgeTextColor = unchanged
        ? theme.colorScheme.onSurfaceVariant
        : StatusBadge.foregroundOf(tone, theme.brightness);
    final trendIcon = unchanged
        ? Icons.trending_flat
        : weightChange < 0
        ? Icons.trending_down
        : Icons.trending_up;
    final changeSign = weightChange > 0 && !unchanged ? '+' : '';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Text.rich, not RichText: RichText ignores the text scale and
              // the default text style, so this number stayed 32 px whatever
              // size the reader had asked their phone for.
              currentText,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(trendIcon, size: 16, color: badgeTextColor),
                    const SizedBox(width: 4),
                    Text(
                      '$changeSign${DisplayFormat.of(context).kg(unchanged ? 0 : weightChange)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: badgeTextColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              backgroundColor:
                  theme.colorScheme.onSurface.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(
                theme.colorScheme.primary,
              ),
              minHeight: 8,
              semanticsLabel: l10n.weightProgress,
              semanticsValue: '${(progress.clamp(0.0, 1.0) * 100).round()} %',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.weightStarting} ${DisplayFormat.of(context).compact(startingWeight)} ${l10n.kg}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '${l10n.weightGoalLabel} ${DisplayFormat.of(context).compact(goalWeight)} ${l10n.kg}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
