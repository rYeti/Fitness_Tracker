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
}
