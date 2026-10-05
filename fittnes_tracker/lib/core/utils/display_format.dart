import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

/// Numbers, weights, macros and dates the way the reader's language writes
/// them.
///
/// Every screen used to build these by hand: `toStringAsFixed(1)` always
/// writes a decimal point, so a German screen read "96.1 kg" under a keyboard
/// whose decimal key is a comma; `'${grams}g'` dropped the space every other
/// screen puts before a unit; the food search spelled its macro line in
/// English ("P: 13g · C: 68g · F: 7g", "cal • 13g protein") whatever the
/// language; and a `DateFormat('MMMM d, y')` with no locale prints English
/// months in every language. None of that fails a build or a test that only
/// asks whether the number is on screen. See `docs/food-details-ui.md` §9.
class DisplayFormat {
  DisplayFormat(this.locale, this.loc);

  factory DisplayFormat.of(BuildContext context) => DisplayFormat(
    Localizations.localeOf(context).toString(),
    AppLocalizations.of(context)!,
  );

  final String locale;
  final AppLocalizations loc;

  /// [value] with exactly [digits] decimals, in the locale's separators:
  /// `96.1` → "96,1" in German. [digits] 0 groups thousands ("2.900").
  String decimal(num value, {int digits = 1}) =>
      NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: digits,
      ).format(value);

  /// A body weight or a load: "96,1 kg".
  String kg(num value, {int digits = 1}) => '${decimal(value, digits: digits)} kg';

  /// A whole number of grams, with the unit's space: "42 g".
  String grams(num value) => loc.gramsShort(value.round());

  /// "379 kcal"
  String kcal(num value) => '${decimal(value, digits: 0)} ${loc.kcal}';

  /// One food's macros on one line: "379 kcal · P 13 g · K 68 g · F 7 g",
  /// with the language's own short letters. The Trainer Console's meal
  /// detail already spelled it this way; the trainee screens now do too.
  String macroLine({
    required num calories,
    required num protein,
    required num carbs,
    required num fat,
  }) =>
      '${kcal(calories)} · ${loc.proteinShort} ${grams(protein)} · '
      '${loc.carbsShort} ${grams(carbs)} · ${loc.fatShort} ${grams(fat)}';

  // Dates. German takes the locale's own patterns ("3. Okt.", "Samstag,
  // 3. Oktober"). English takes day-first patterns spelled out, because the
  // app's English is British ("Fibre", "recognised") and the `en` skeletons
  // are American: `DateFormat.MMMd('en')` is "Oct 3", which the licence
  // banner's test already refuses ("3 Sep", not "Sep 3").
  bool get _english => locale.startsWith('en');

  String _date(DateTime date, String english, DateFormat Function(String) other) =>
      (_english ? DateFormat(english, locale) : other(locale)).format(date);

  /// "3 Oct" / "3. Okt."
  String dayMonth(DateTime d) => _date(d, 'd MMM', DateFormat.MMMd);

  /// "3 Oct 2026" / "3. Okt. 2026"
  String dayMonthYear(DateTime d) => _date(d, 'd MMM y', DateFormat.yMMMd);

  /// "3 October 2026" / "3. Oktober 2026"
  String longDate(DateTime d) => _date(d, 'd MMMM y', DateFormat.yMMMMd);

  /// "Saturday, 3 October 2026" / "Samstag, 3. Oktober 2026"
  String fullDate(DateTime d) =>
      _date(d, 'EEEE, d MMMM y', DateFormat.yMMMMEEEEd);

  /// "Saturday, 3 October" / "Samstag, 3. Oktober"
  String weekdayDayMonth(DateTime d) =>
      _date(d, 'EEEE, d MMMM', DateFormat.MMMMEEEEd);

  /// "Sat, 3 Oct 2026" / "Sa., 3. Okt. 2026"
  String shortWeekdayDate(DateTime d) =>
      _date(d, 'EEE, d MMM y', DateFormat.yMMMEd);

  /// "Sat 3/10" / "Sa., 3.10." — a date bar with little room beside its
  /// arrows (the Gym tab's, at 360 dp).
  String shortWeekdayNumeric(DateTime d) =>
      _date(d, 'EEE d/M', DateFormat.MEd);

  /// "3/10" / "3.10." — a chart axis.
  String numericDayMonth(DateTime d) =>
      DateFormat(_english ? 'd/M' : 'd.M.', locale).format(d);
}
