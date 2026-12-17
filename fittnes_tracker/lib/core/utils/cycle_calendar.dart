/// The days a Cycle puts a workout on — the phone's half of the server's
/// `CycleCalendar` (`docs/trainer-plan-schedules.md` §3), for the user's own plans.
///
/// A day's slot is its distance in calendar days from the plan's first day, counted
/// around the cycle. It is never "the slot after the last session": a session the user
/// postponed moves one day and the pattern behind it does not drift.
library;

/// Whole calendar days from [from] to [to], whatever the clock changes between them.
/// Both are read as the days their year, month and day fields name.
int calendarDaysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// The days an extension of a Cycle lays: `[fromIndex, toIndex)` counted from [anchor],
/// each with the name of the workout its slot holds.
///
/// Days come from `DateTime(y, m, d + i)`, never `anchor.add(Duration(days: i))`: that
/// adds 24-hour spans, and across a clock change it lands an hour off midnight, onto the
/// wrong calendar day for every session after it.
List<({DateTime day, String name})> cycleDays({
  required DateTime anchor,
  required List<String> slots,
  required int fromIndex,
  required int toIndex,
}) => [
  if (slots.isNotEmpty)
    for (var i = fromIndex; i < toIndex; i++)
      (
        day: DateTime(anchor.year, anchor.month, anchor.day + i),
        name: slots[i % slots.length],
      ),
];

/// Where an extension of [weeks] weeks starts and ends, as day indexes from the plan's
/// first day: from the end of the plan, or from today when the plan ran out some time
/// ago — nothing is laid in the past, where it would read as sessions the user missed.
({int from, int to}) extensionWindow({
  required int durationDays,
  required int daysSinceStart,
  required int weeks,
}) {
  final from = durationDays > daysSinceStart ? durationDays : daysSinceStart;
  return (from: from, to: from + weeks * 7);
}

/// The slot a Cycle carries on from when the user leaves Free choice: the one after
/// the first place [lastWorkout] holds in [slots], passing over one leading rest slot
/// for each rest day already taken since it ([restDaysTaken]). With no last workout
/// (none done, or none the cycle names) the cycle starts at its first slot
/// (`docs/trainer-plan-schedules.md` §14).
int resumeSlot({required List<String> slots, String? lastWorkout, int restDaysTaken = 0}) {
  final at = lastWorkout == null ? -1 : slots.indexOf(lastWorkout);
  if (at < 0) return 0;
  var next = (at + 1) % slots.length;
  // Ends by the latest back at [at], which is no rest day.
  for (var taken = restDaysTaken; taken > 0 && slots[next] == 'Rest Day'; taken--) {
    next = (next + 1) % slots.length;
  }
  return next;
}
