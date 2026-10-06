import 'package:intl/intl.dart';

/// A weight as a person in [locale] writes it: `82,5` in German, `82.5` in
/// English, and no trailing `.0` on a whole number in either.
///
/// `double.toString()` is not a display format. It always writes a point and
/// always writes a fraction, so a German lifter saw `80.0` in a field whose
/// keyboard offers a comma, and a stored zero came back as `0.0`. The parse
/// side already took a comma (`replaceAll(',', '.')`), so what this writes
/// reads back unchanged. docs/test-phone-findings-2026-10.md §6.
///
/// No grouping separator: this goes into an editable field, and `1.250` in a
/// German weight field reads as one and a quarter.
String formatWeight(double weight, String locale) =>
    NumberFormat('0.##', locale).format(weight);

/// The empty weight field's hint — `0,0` or `0.0` — so even the placeholder
/// shows the decimal separator the keyboard will type.
String weightHint(String locale) => NumberFormat('0.0', locale).format(0);

/// A headline weight, always with one decimal — `85,0` in German, `85.0` in
/// English — for a figure that sits beside others it should line up with,
/// such as the current weight and the change since the start. Not for an
/// editable field, which takes [formatWeight].
String formatWeightFixed(double weight, String locale) =>
    NumberFormat('0.0', locale).format(weight);
