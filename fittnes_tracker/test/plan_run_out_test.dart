import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/utils/plan_run_out.dart';

void main() {
  // A trainer in Los Angeles, late on Monday 26 Oct: it is already Tuesday in UTC.
  final mondayEvening = DateTime(2026, 10, 26, 22, 30);

  PlanRunOut? at(DateTime last) => planRunOut(last, mondayEvening);

  test('more than a week away is not running out', () {
    expect(at(DateTime.utc(2026, 11, 3)), isNull);
  });

  test('a week away, to the day, is the first day it is', () {
    expect((at(DateTime.utc(2026, 11, 2)) as PlanEndsIn).days, 7);
  });

  test('the last session today is zero days, not ended', () {
    expect((at(DateTime.utc(2026, 10, 26)) as PlanEndsIn).days, 0);
  });

  test('the day after the last session it has ended', () {
    expect(at(DateTime.utc(2026, 10, 25)), isA<PlanEnded>());
  });

  test('a server day is read by its fields, whatever the viewer\'s zone', () {
    // 00:00Z on the 26th is the 25th in Los Angeles. Read as an instant it would
    // be a day early; as a day it is today.
    expect((at(DateTime.utc(2026, 10, 26)) as PlanEndsIn).days, 0);
  });

  test('a phone\'s local midnight is the same day', () {
    expect((planRunOut(DateTime(2026, 11, 1), mondayEvening) as PlanEndsIn).days, 6);
  });

  test('no sessions, no end', () {
    expect(planRunOut(null, mondayEvening), isNull);
  });

  test('days are counted across a clock change', () {
    // Europe changes its clocks on 25 Oct 2026; a Duration-based count is 6.96 days.
    expect((planRunOut(DateTime(2026, 11, 1), DateTime(2026, 10, 25, 23, 59)) as PlanEndsIn).days, 7);
  });

  group('the reminder time', () {
    test('is 18:00 local, a week before the last session', () {
      expect(planEndReminderTime(DateTime(2026, 11, 9)), DateTime(2026, 11, 2, 18));
    });

    test('is built from the calendar day, so it keeps 18:00 across a clock change', () {
      // The last session is after Europe's clock change on 25 Oct, the reminder before it.
      final at = planEndReminderTime(DateTime(2026, 10, 28));
      expect([at.month, at.day, at.hour, at.minute], [10, 21, 18, 0]);
      expect([planEndReminderTime(DateTime(2026, 11, 1)).hour], [18]);
    });

    test('crosses a month and a year', () {
      expect(planEndReminderTime(DateTime(2027, 1, 3)), DateTime(2026, 12, 27, 18));
    });
  });
}
