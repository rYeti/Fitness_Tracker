import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// How long a Cycle runs, in weeks, for the user's own plans: the same choices
/// when a plan is made and when it is extended. 4, 8 and 12 are free; 26 and 52 are
/// Premium, shown locked and opening the paywall for a free user.
class PlanDurationChips extends StatelessWidget {
  final int weeks;
  final ValueChanged<int> onChanged;

  const PlanDurationChips({super.key, required this.weeks, required this.onChanged});

  static const freeOptions = [4, 8, 12];
  static const premiumOptions = [26, 52];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPremium = context.read<AccessProvider>().hasPremiumAccess;

    return Wrap(
      spacing: 8,
      // Larger text wraps the five onto more lines; without this the lines
      // sat closer together than the chips beside each other.
      runSpacing: 8,
      children: [
        for (final option in [...freeOptions, ...premiumOptions])
          Builder(
            builder: (context) {
              final isLocked = premiumOptions.contains(option) && !hasPremium;
              return ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.nWeeks(option)),
                    if (isLocked) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.lock, size: 14),
                    ],
                  ],
                ),
                selected: weeks == option,
                onSelected: (_) {
                  if (isLocked) {
                    openPaywall(context);
                    return;
                  }
                  onChanged(option);
                },
              );
            },
          ),
      ],
    );
  }
}
