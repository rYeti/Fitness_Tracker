import 'package:ForgeForm/core/utils/weight_format.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class WeightProgressCard extends StatelessWidget {
  final double currentWeight;
  final double startingWeight;
  final double goalWeight;
  final double progress; // Value between 0.0 and 1.0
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
    final locale = Localizations.localeOf(context).toString();
    final isWeightLoss = startingWeight > goalWeight;
    final weightChange = currentWeight - startingWeight;
    final isPositiveProgress =
        isWeightLoss ? weightChange < 0 : weightChange > 0;

    // The status-badge pair for the theme in use. Fixed light pastels drew
    // a pale pill on the dark card.
    final tone = isPositiveProgress ? StatusTone.ok : StatusTone.bad;
    final badgeColor = StatusBadge.tintOf(tone, theme.brightness);
    final badgeTextColor = StatusBadge.foregroundOf(tone, theme.brightness);
    final trendIcon = isPositiveProgress
        ? (isWeightLoss ? Icons.trending_down : Icons.trending_up)
        : (isWeightLoss ? Icons.trending_up : Icons.trending_down);
    final changeSign = weightChange > 0 ? '+' : '';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Extra right padding only here — two icon buttons (≈96 px) sit above this row
          Padding(
            padding: const EdgeInsets.only(right: 96),
            child: Text(
              l10n.weightProgress,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Text.rich, not RichText: RichText ignores the text scale and
              // the default text style, so this number stayed 32 px whatever
              // size the reader had asked their phone for.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: formatWeightFixed(currentWeight, locale),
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
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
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
                      '$changeSign${formatWeightFixed(weightChange, locale)} kg',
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
                '${l10n.weightStarting} ${formatWeight(startingWeight, locale)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              Text(
                '${l10n.weightGoalLabel} ${formatWeight(goalWeight, locale)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
