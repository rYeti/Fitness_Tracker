import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/auth/data/Models/minimum_age.dart';

/// Same cases as the API's `The_minimum_age_is_counted_in_calendar_years`: the
/// two must agree, or the app lets through someone the API then refuses.
void main() {
  for (final (born, today, met) in [
    ('2008-10-16', '2024-10-16', true), // the 16th birthday
    ('2008-10-17', '2024-10-16', false), // the day before it
    (
      '2008-02-29',
      '2024-02-28',
      false,
    ), // a leap-day birthday, by calendar date
    ('2008-02-29', '2024-02-29', true),
    (
      '2009-01-01',
      '2024-12-31',
      false,
    ), // 365 × 16 days would let this one through
  ]) {
    test('born $born, on $today: $met', () {
      expect(meetsMinimumAge(DateTime.parse(born), DateTime.parse(today)), met);
    });
  }
}
