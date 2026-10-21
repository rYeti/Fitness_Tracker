import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/core/utils/plan_run_out.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The wording of the reminder that a plan is running out, in the reader's language.
/// Passed in, not looked up, because the code that arms the reminder runs after an
/// `await` where the `BuildContext` it was started from may be gone.
class PlanEndReminderText {
  final String title;
  final String Function(String planName) body;

  const PlanEndReminderText({required this.title, required this.body});

  factory PlanEndReminderText.of(AppLocalizations l10n) => PlanEndReminderText(
    title: l10n.planEndReminderTitle,
    body: (planName) => l10n.planEndReminderBody(planName, kPlanRunOutWarningDays),
  );
}

/// Arms, moves or drops the reminder that the user's own plan is running out, to match
/// where the plan stands now. Safe to call as often as is useful — on launch and
/// resume, after the plan is created or extended — because it always arrives at the
/// same answer from the same database: one reminder, [kPlanRunOutWarningDays] days
/// before the plan's last session, or none when no plan of theirs can run out.
Future<void> armPlanEndReminder({
  required AppDatabase db,
  required NotificationService notifications,
  required PlanEndReminderText text,
}) async {
  final end = await db.workoutPlanDao.ownCyclePlanEnd();
  final lastDay = end?.lastDay;
  if (end == null || lastDay == null) {
    await notifications.cancelPlanEndReminder();
    return;
  }
  await notifications.schedulePlanEndReminder(
    at: planEndReminderTime(lastDay),
    title: text.title,
    body: text.body(end.name),
  );
}
