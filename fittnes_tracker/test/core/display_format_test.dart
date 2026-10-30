import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/l10n/app_localizations_de.dart';
import 'package:ForgeForm/l10n/app_localizations_en.dart';

/// What the screens print. Each expectation here was, before
/// `DisplayFormat`, a different string on some screen: "96.1 kg" in
/// German, "42g", "P: 13g · C: 68g" in every language, "Saturday, October 3,
/// 2026" on a German phone. See `docs/food-details-ui.md` §9.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('de');
    await initializeDateFormatting('en');
  });

  final de = DisplayFormat('de', AppLocalizationsDe());
  final en = DisplayFormat('en', AppLocalizationsEn());
  final day = DateTime(2026, 10, 3);

  test('decimals take the language\'s separator', () {
    expect(de.kg(96.1), '96,1 kg');
    expect(en.kg(96.1), '96.1 kg');
    expect(de.decimal(2900, digits: 0), '2.900');
    expect(de.decimal(0.0), '0,0');
  });

  test('a tape measure and a body-fat share keep their unit beside them', () {
    // A no-break space, so a narrow row never wraps the unit onto its own line.
    expect(de.cm(84.5), '84,5\u00A0cm');
    expect(en.cm(84.5), '84.5\u00A0cm');
    expect(de.percentValue(21.4), '21,4\u00A0%');
    expect(en.percentValue(21.4), '21.4%');
  });

  test('a change carries its sign, which follows what is shown', () {
    expect(de.signed(1.3), '+1,3');
    expect(en.signed(-2.5), '-2.5');
    expect(en.signed(0), '0.0');
    // Rounds to nothing, so it is not "+0.0".
    expect(en.signed(0.04), '0.0');
  });

  test('grams and kcal carry the unit\'s space', () {
    expect(de.grams(42), '42 g');
    expect(de.kcal(379), '379 kcal');
  });

  test('a macro line uses the language\'s short letters', () {
    expect(
      de.macroLine(calories: 379, protein: 13, carbs: 68, fat: 7),
      '379 kcal · P 13 g · K 68 g · F 7 g',
    );
    expect(
      en.macroLine(calories: 379, protein: 13, carbs: 68, fat: 7),
      '379 kcal · P 13 g · C 68 g · F 7 g',
    );
  });

  test('German dates take German order and punctuation', () {
    expect(de.dayMonth(day), '3. Okt.');
    expect(de.weekdayDayMonth(day), 'Samstag, 3. Oktober');
    expect(de.fullDate(day), 'Samstag, 3. Oktober 2026');
    expect(de.numericDayMonth(day), '3.10.');
    expect(de.shortWeekdayNumeric(day), 'Sa., 3.10.');
  });

  // The app's English is British, and the licence banner's own test refuses
  // "Sep 3": the `en` skeletons would print American dates.
  test('English dates stay day-first', () {
    expect(en.dayMonth(day), '3 Oct');
    expect(en.shortWeekdayDate(day), 'Sat, 3 Oct 2026');
    expect(en.fullDate(day), 'Saturday, 3 October 2026');
    expect(en.numericDayMonth(day), '3/10');
    expect(en.shortWeekdayNumeric(day), 'Sat 3/10');
  });

  test('a calendar heads its month and weekdays in the language', () {
    expect(de.monthYear(day), 'Oktober 2026');
    expect(en.monthYear(day), 'October 2026');
    expect(de.weekdayInitials(), ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So']);
    expect(en.weekdayInitials(), ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']);
  });

  // An editable field. What it shows is what the next save stores, so it
  // must be the stored value exactly; the old `formatWeight` rounded to two
  // decimals and turned 82.125 into 82.13 the moment the user left the set.
  // docs/trainee-screens-audit-2026-10.md, "After the review".
  group('field', () {
    test('writes the stored value exactly, in the separator the keyboard '
        'types', () {
      expect(de.field(82.5), '82,5');
      expect(de.field(82.125), '82,125');
      expect(en.field(82.125), '82.125');
    });

    test('a whole number has no fraction and no grouping', () {
      expect(de.field(80), '80');
      expect(de.field(80.0), '80');
      expect(de.field(1250), '1250');
      expect(de.field(0), '0');
    });

    test('parses back to the same value the way every field parses', () {
      for (final w in [0.0, 2.25, 82.5, 82.125, 140.0, 0.1 + 0.2]) {
        expect(double.parse(de.field(w).replaceAll(',', '.')), w);
      }
    });

    test('the empty field\'s hint takes the separator too', () {
      expect(de.fieldHint(), '0,0');
      expect(en.fieldHint(), '0.0');
    });
  });

  test('compact drops a ".0" a shown weight doesn\'t have, and keeps up to '
      'two decimals otherwise', () {
    expect(de.compact(80), '80');
    expect(de.compact(82.5), '82,5');
    expect(en.compact(82.5), '82.5');
    expect(de.compact(1250), '1.250');
    expect(de.compact(13.75), '13,75');
    expect(en.compact(13.75), '13.75');
    expect(en.compact(0.1 + 0.2), '0.3');
  });
}
