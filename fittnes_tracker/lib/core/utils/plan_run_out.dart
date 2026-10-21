/// How many days before a plan's last session it counts as running out.
const int kPlanRunOutWarningDays = 7;

/// Where a Cycle plan stands against its last session: not near it yet
/// (`null` from [planRunOut]), [PlanEndsIn] the last session, or [PlanEnded].
sealed class PlanRunOut {
  const PlanRunOut();
}

/// The last session is [days] days away; 0 is today.
class PlanEndsIn extends PlanRunOut {
  final int days;
  const PlanEndsIn(this.days);
}

/// The last session is behind us.
class PlanEnded extends PlanRunOut {
  const PlanEnded();
}

/// Whether the plan whose last session is on [lastDay] is running out, as of
/// [now] — the one rule the roster, Client Detail, the Workout Builder and the
/// phone's own banner and reminder all use, so they cannot disagree.
///
/// Only calendar days are compared. [lastDay] is a day, not an instant: the
/// server sends it as a UTC midnight and the phone stores it as a local one,
/// and in both its year, month and day *are* the day. Converting it to local
/// time would move a server day to the evening before for anyone west of UTC
/// (`docs/trainer-console-session-dates.md`). [now] is read as the viewer's own
/// today. Both are rebuilt as UTC midnights so that subtracting them counts
/// days, never an hour more or less across a clock change.
PlanRunOut? planRunOut(DateTime? lastDay, DateTime now) {
  if (lastDay == null) return null;
  final last = DateTime.utc(lastDay.year, lastDay.month, lastDay.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  final days = last.difference(today).inDays;
  if (days < 0) return const PlanEnded();
  if (days <= kPlanRunOutWarningDays) return PlanEndsIn(days);
  return null;
}

/// The local hour the reminder that a plan is running out rings.
const int kPlanEndReminderHour = 18;

/// When to remind the user that the plan whose last session is on [lastDay] is running
/// out: [kPlanRunOutWarningDays] days before it, at [kPlanEndReminderHour] their time.
///
/// Built from [DateTime]'s local calendar fields, so the instant is right for the offset
/// in force on that date — a reminder armed before a clock change still rings at 18:00 —
/// the same reason the check-in reminders are (`docs/trainer-weekly-check-in.md` §8).
DateTime planEndReminderTime(DateTime lastDay) => DateTime(
  lastDay.year,
  lastDay.month,
  lastDay.day - kPlanRunOutWarningDays,
  kPlanEndReminderHour,
);
