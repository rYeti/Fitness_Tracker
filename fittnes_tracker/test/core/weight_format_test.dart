import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/utils/weight_format.dart';

/// The active workout's weight field wrote `double.toString()`: `80.0` and
/// `0.0` with a point, on a German phone whose keyboard types a comma.
/// docs/test-phone-findings-2026-10.md §6.
void main() {
  test('German writes a decimal comma', () {
    expect(formatWeight(82.5, 'de'), '82,5');
    expect(formatWeight(82.5, 'de_DE'), '82,5');
    expect(weightHint('de'), '0,0');
  });

  test('English writes a decimal point', () {
    expect(formatWeight(82.5, 'en'), '82.5');
    expect(weightHint('en'), '0.0');
  });

  test('a whole number has no fraction, and no grouping', () {
    expect(formatWeight(80, 'de'), '80');
    expect(formatWeight(0, 'de'), '0');
    expect(formatWeight(1250, 'de'), '1250');
    expect(formatWeight(1250, 'en'), '1250');
  });

  test('what it writes parses back the way the field parses it', () {
    for (final w in [0.0, 2.25, 82.5, 140.0]) {
      final text = formatWeight(w, 'de');
      expect(double.parse(text.replaceAll(',', '.')), w);
    }
  });

  test('a headline weight keeps one decimal, in the locale\'s separator', () {
    expect(formatWeightFixed(85, 'de'), '85,0');
    expect(formatWeightFixed(84.25, 'de'), '84,3');
    expect(formatWeightFixed(-2.5, 'de'), '-2,5');
    expect(formatWeightFixed(85, 'en'), '85.0');
  });
}
