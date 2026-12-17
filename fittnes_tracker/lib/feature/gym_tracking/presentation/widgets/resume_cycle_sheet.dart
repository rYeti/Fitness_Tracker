import 'package:flutter/material.dart';

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/plan_duration_chips.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Going from Free choice back to a Cycle: shows the workout the cycle carries on with
/// and asks how many weeks it runs; pops the answer, or nothing to stay on Free choice
/// (`docs/trainer-plan-schedules.md` §14).
class ResumeCycleSheet extends StatefulWidget {
  final ({DateTime day, String name}) next;

  const ResumeCycleSheet({super.key, required this.next});

  @override
  State<ResumeCycleSheet> createState() => _ResumeCycleSheetState();
}

class _ResumeCycleSheetState extends State<ResumeCycleSheet> {
  int _weeks = PlanDurationChips.freeOptions.first;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.switchToCyclePlanTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            l10n.switchToCyclePlanBody,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.event_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.cycleResumesWith(
                    widget.next.name,
                    DisplayFormat.of(context).shortWeekdayDate(widget.next.day),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          PlanDurationChips(weeks: _weeks, onChanged: (weeks) => setState(() => _weeks = weeks)),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_weeks),
            child: Text(l10n.switchToCycle),
          ),
        ],
      ),
    );
  }
}
