/// The calendar day a session's stored instant stands for, as a local
/// midnight — the form the device stores a day in.
///
/// The app stores a day as the device's local midnight converted to UTC, so
/// for a device west of UTC Monday arrives as Monday 05:00Z and `toLocal()`
/// gives it back. A trainer's Cycle is laid by the server, which knows no
/// client's zone and writes the day itself as its UTC midnight: Monday
/// 00:00Z, which `toLocal()` turns into Sunday evening for the same device.
/// No device stores a day as an exact UTC midnight unless it is in UTC,
/// where both readings agree, so an exact UTC midnight is read by its fields
/// and anything else is converted. See `docs/trainer-plan-schedules.md`.
DateTime storedDayOf(DateTime instant) {
  final utc = instant.toUtc();
  final isUtcMidnight =
      utc.hour == 0 && utc.minute == 0 && utc.second == 0 && utc.millisecond == 0 && utc.microsecond == 0;
  final day = isUtcMidnight ? utc : instant.toLocal();
  return DateTime(day.year, day.month, day.day);
}
