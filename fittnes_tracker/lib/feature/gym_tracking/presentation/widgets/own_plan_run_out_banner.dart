import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/database/daos/workout_plan_dao.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/core/services/plan_end_reminder.dart';
import 'package:ForgeForm/core/utils/plan_run_out.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/plan_duration_chips.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// On the Gym tab, when the user's own Cycle plan is running out: how long is left and
/// the one action that helps. Nothing for a Free-choice plan, a trainer's plan (its
/// schedule is the trainer's, and the trainer is told instead — `docs/trainer-plan-schedules.md`
/// §9), or a plan with more than a week left.
class OwnPlanRunOutBanner extends StatelessWidget {
  /// Called once the plan has been extended, so the calendar and the day's list read the
  /// sessions that were just laid.
  final VoidCallback? onExtended;

  /// The user's today; a test passes its own.
  final DateTime? now;

  const OwnPlanRunOutBanner({super.key, this.onExtended, this.now});

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    return StreamBuilder<OwnCyclePlanEnd?>(
      stream: db.workoutPlanDao.watchOwnCyclePlanEnd(),
      builder: (context, snapshot) {
        final end = snapshot.data;
        final state = end == null ? null : planRunOut(end.lastDay, now ?? DateTime.now());
        if (end == null || state == null) return const SizedBox.shrink();

        final l10n = AppLocalizations.of(context)!;
        final brightness = Theme.of(context).brightness;
        final tone = switch (state) {
          PlanEndsIn() => StatusTone.warn,
          PlanEnded() => StatusTone.bad,
        };
        final color = StatusBadge.foregroundOf(tone, brightness);
        final label = switch (state) {
          PlanEndsIn(:final days) => l10n.yourPlanEndsIn(days),
          PlanEnded() => l10n.yourPlanEnded,
        };

        return Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: StatusBadge.tintOf(tone, brightness),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.event_busy_rounded, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontFamily: 'Exo 2', fontWeight: FontWeight.w700, fontSize: 13, color: color),
                ),
              ),
              TextButton(
                onPressed: () => _extend(context, end),
                style: TextButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: color),
                child: Text(l10n.scheduleExtend),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _extend(BuildContext context, OwnCyclePlanEnd end) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final db = context.read<AppDatabase>();
    final weeks = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExtendPlanSheet(planName: end.name),
    );
    if (weeks == null) return;

    await db.workoutPlanDao.extendCyclePlan(end.planId, weeks);
    // The plan's last session has moved, and so has the day to be reminded on.
    try {
      await armPlanEndReminder(
        db: db,
        notifications: sl<NotificationService>(),
        text: PlanEndReminderText.of(l10n),
      );
    } catch (_) {
      // A reminder that can't be armed doesn't undo an extension.
    }
    messenger.showSnackBar(SnackBar(content: Text(l10n.planExtendedBy(weeks))));
    onExtended?.call();
  }
}

/// Asks how many weeks to add; pops the answer. 4, 8 and 12 are free, 26 and 52 are
/// Premium and open the paywall — extending itself is free, so a plan that has run out
/// can always be carried on (`docs/trainer-plan-schedules.md` §10).
class _ExtendPlanSheet extends StatefulWidget {
  final String planName;
  const _ExtendPlanSheet({required this.planName});

  @override
  State<_ExtendPlanSheet> createState() => _ExtendPlanSheetState();
}

class _ExtendPlanSheetState extends State<_ExtendPlanSheet> {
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
          Text(
            l10n.extendPlanTitle(widget.planName),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.extendPlanBody,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          PlanDurationChips(weeks: _weeks, onChanged: (weeks) => setState(() => _weeks = weeks)),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_weeks),
            child: Text(l10n.scheduleExtend),
          ),
        ],
      ),
    );
  }
}
