import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/utils/cycle_calendar.dart';

void main() {
  test('days are calendar days, even across a clock change', () {
    // Europe/Berlin leaves summer time on 25 Oct 2026. Run under TZ=Europe/Berlin,
    // anchor.add(Duration(days: 6)) is 23:00 on the 25th, not midnight on the 26th.
    final days = cycleDays(
      anchor: DateTime(2026, 10, 20),
      slots: ['A', 'B'],
      fromIndex: 4,
      toIndex: 9,
    );

    expect([for (final d in days) d.day], [
      for (var i = 24; i <= 28; i++) DateTime(2026, 10, i),
    ]);
    expect([for (final d in days) d.name], ['A', 'B', 'A', 'B', 'A']);
  });

  test('a slot comes from the distance to the first day, wherever the extension starts', () {
    final days = cycleDays(anchor: DateTime(2026, 1, 1), slots: ['A', 'B', 'C'], fromIndex: 10, toIndex: 13);

    expect([for (final d in days) d.name], ['B', 'C', 'A']);
  });

  test('nothing is laid for a cycle with no days', () {
    expect(cycleDays(anchor: DateTime(2026, 1, 1), slots: [], fromIndex: 0, toIndex: 7), isEmpty);
  });

  test('an extension starts at the plan\'s end, or today if the plan ran out', () {
    expect(extensionWindow(durationDays: 84, daysSinceStart: 10, weeks: 4), (from: 84, to: 112));
    expect(extensionWindow(durationDays: 84, daysSinceStart: 100, weeks: 4), (from: 100, to: 128));
  });

  test('calendar days are counted by their fields, not by the hours between them', () {
    expect(calendarDaysBetween(DateTime(2026, 10, 25), DateTime(2026, 10, 26, 0, 30)), 1);
    expect(calendarDaysBetween(DateTime(2026, 10, 26, 23, 59), DateTime(2026, 10, 26)), 0);
  });
}
