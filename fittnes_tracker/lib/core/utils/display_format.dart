import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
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

  /// An amount of money held in [currency]'s minor unit, as Stripe keeps it:
  /// 1900 EUR → "€19.00", "19,00 €" in German.
  String money(int minorUnits, String currency) {
    final format = NumberFormat.simpleCurrency(
      locale: locale,
      name: currency.toUpperCase(),
    );
    return format.format(minorUnits / math.pow(10, format.decimalDigits ?? 2));
  }

  /// A body weight or a load: "96,1 kg".
  String kg(num value, {int digits = 1}) => '${decimal(value, digits: digits)} kg';

  /// A tape measure: "84,5 cm". The unit is joined to the number with a
  /// no-break space, so a narrow row never wraps it onto a line of its own.
  String cm(num value) => '${decimal(value)}\u00A0cm';

  /// A body-fat share: "21.4%" in English, "21,4 %" in German.
  String percentValue(num value) =>
      _english ? '${decimal(value)}%' : '${decimal(value)}\u00A0%';

  /// A change with its sign: "+1,2" / "-1,2" / "0,0". For the difference
  /// between two readings, where the direction is the point.
  String signed(num value, {int digits = 1}) {
    final text = decimal(value, digits: digits);
    // The sign follows what is shown: 0.04 reads "0,0", not "+0,0".
    final shown = (value * math.pow(10, digits)).round();
    return shown > 0 ? '+$text' : text;
  }

  /// A weight shown, not edited, without a decimal it doesn't have: "80",
  /// "82,5", "13,75". Up to two decimals, trailing zeros dropped.
  /// `decimal(digits: 0)` rounded a goal of 82.5 to "83", and one fixed
  /// decimal rounded a 1.25 kg plate step, so 13.75 read "13,8".
  String compact(num value) => (NumberFormat.decimalPattern(locale)
        ..minimumFractionDigits = 0
        ..maximumFractionDigits = 2)
      .format(value);

  /// A number as it goes into an editable field: exactly the stored value,
  /// in the locale's decimal separator, with no grouping and no trailing
  /// ".0" — "82,5", "82,125", "80".
  ///
  /// Never rounded. A field's text is what gets saved when the user leaves
  /// it, so a rounding formatter here rewrites the stored value: 82.125
  /// shown as "82,13" came back as 82.13 on the next save, with nobody
  /// having typed anything. Every field parses with a comma
  /// (`replaceAll(',', '.')`), so this round-trips exactly.
  String field(num value) {
    final text = value == value.truncate()
        ? value.truncate().toString()
        : value.toString();
    final separator = NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP;
    return text.replaceAll('.', separator);
  }

  /// The empty number field's hint, in the locale's separator: "0,0".
  String fieldHint() => decimal(0);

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

  /// A target's whole grams, grouped like every other number on the screen
  /// ("2.000 g" in German), which `grams`' int placeholder is not.
  String _gramsText(int value) => '${decimal(value, digits: 0)} ${loc.unitG}';

  /// One day's targets on one line, in [macroLine]'s spelling, leaving out a
  /// macro nobody set: "2.600 kcal · P 180 g · K 300 g".
  String dayTargets(DayTargets targets) => [
    kcal(targets.calories),
    if (targets.proteinG != null)
      '${loc.proteinShort} ${_gramsText(targets.proteinG!)}',
    if (targets.carbsG != null)
      '${loc.carbsShort} ${_gramsText(targets.carbsG!)}',
    if (targets.fatG != null) '${loc.fatShort} ${_gramsText(targets.fatG!)}',
  ].join(' · ');

  /// Grams eaten against a macro target: "120 / 160 g".
  String gramsOfTarget(int grams, int target) => loc.gramsOfTarget(
    decimal(grams, digits: 0),
    decimal(target, digits: 0),
    loc.unitG,
  );

  /// A macro target on its own, under what was eaten: "of 160 g".
  String ofTargetGrams(int target) => loc.ofTargetGrams(_gramsText(target));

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

  /// "October 2026" / "Oktober 2026" — a month calendar's heading.
  String monthYear(DateTime d) => _date(d, 'MMMM y', DateFormat.yMMMM);

  /// The weekdays' first two letters, Monday first: "Mo Tu We …" /
  /// "Mo Di Mi …". A calendar's column heads.
  List<String> weekdayInitials() {
    final format = DateFormat.E(locale);
    // 1 January 2024 was a Monday.
    return [
      for (var d = 1; d <= 7; d++)
        format.format(DateTime(2024, 1, d)).replaceAll('.', '').substring(0, 2),
    ];
  }

  /// "Mon" / "Mo" — a list column with room for a few letters.
  String shortWeekday(DateTime d) => DateFormat.E(locale).format(d);

  /// The ISO weekday [isoDay] (1 = Monday … 7 = Sunday, as
  /// [DateTime.weekday] numbers it) by name: "Sunday" / "Sonntag".
  String weekdayName(int isoDay) =>
      // 1 January 2024 was a Monday.
      DateFormat.EEEE(locale).format(DateTime(2024, 1, isoDay));

  /// A change in body weight with its sign, so a loss and a gain can't be
  /// mistaken for each other: "+0,4 kg", "−0,6 kg", "0 kg".
  String signedKg(num change) {
    final magnitude = compact(change.abs());
    if (change == 0) return '$magnitude kg';
    // U+2212, the minus sign, not a hyphen: a screen reader says "minus".
    return '${change > 0 ? '+' : '\u2212'}$magnitude kg';
  }

  /// "3/10" / "3.10." — a chart axis.
  String numericDayMonth(DateTime d) =>
      DateFormat(_english ? 'd/M' : 'd.M.', locale).format(d);
}
