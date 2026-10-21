import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/utils/stored_day.dart';

void main() {
  test('a server-laid day, an exact UTC midnight, is that calendar day', () {
    expect(storedDayOf(DateTime.utc(2026, 10, 26)), DateTime(2026, 10, 26));
  });

  test('a day a device stored, its local midnight in UTC, is read back in local time', () {
    final mondayHere = DateTime(2026, 10, 26);
    expect(storedDayOf(mondayHere.toUtc()), mondayHere);
  });

  test('a time of day is dropped', () {
    expect(storedDayOf(DateTime(2026, 10, 26, 18, 45)), DateTime(2026, 10, 26));
  });
}
