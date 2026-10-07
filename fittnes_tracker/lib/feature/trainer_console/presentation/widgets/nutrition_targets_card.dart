import 'package:flutter/material.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The client's nutrition targets on the Nutrition pane: what the trainer set
/// — one line for every day, or one each for training and rest days — or, when
/// nothing is set, an empty state saying the client is on their own goal.
///
/// Read-only; [onEdit] opens the editor (`NutritionTargetsSheet`). See
/// docs/trainer-nutrition-targets.md.
class NutritionTargetsCard extends StatelessWidget {
  final NutritionTargets? targets;
  final String clientName;
  final VoidCallback onEdit;

  const NutritionTargetsCard({
    super.key,
    required this.targets,
    required this.clientName,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final targets = this.targets;
    final colors = Theme.of(context).colorScheme;
    final format = DisplayFormat.of(context);

    if (targets == null) {
      return EmptyStateView(
        inCard: true,
        icon: Icons.track_changes_outlined,
        title: l10n.nutritionTargetsEmptyTitle,
        message: l10n.nutritionTargetsEmptyBody(clientName),
        action: FilledButton(
          onPressed: onEdit,
          child: Text(l10n.nutritionTargetsSet),
        ),
      );
    }

    Widget line(String label, DayTargets day) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            format.dayTargets(day),
            style: const TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    final rest = targets.restDay;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title: l10n.nutritionTargetsTitle,
            trailing: TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l10n.edit),
            ),
          ),
          if (rest == null)
            line(l10n.nutritionTargetsEveryDay, targets.trainingDay)
          else ...[
            line(l10n.trainingDay, targets.trainingDay),
            line(l10n.restDay, rest),
          ],
        ],
      ),
    );
  }
}
