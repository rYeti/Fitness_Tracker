import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/nutrition/food_item_limits.dart';

/// The API refuses a food item outside `FoodItemRequestDto`'s ranges with a
/// 400, and the push retries a refused row for ever: the meal holding the food
/// can never be sent, and a pull that holds a row back never stores its cursor
/// (docs/mobile-data-usage.md). Nothing about a `0` gram food is a type error,
/// so what's pinned here is the table itself — it must keep matching
/// `FitTracker.Api/DTOs/FoodItemRequestDto.cs`.
void main() {
  group('name', () {
    test('keeps a real name, trimmed', () {
      expect(FoodItemLimits.name('  Rolled oats '), 'Rolled oats');
    });

    test('an empty or blank name becomes "Unknown"', () {
      // Open Food Facts sends `"product_name": ""` for products nobody named,
      // and `??` only catches null.
      expect(FoodItemLimits.name(''), 'Unknown');
      expect(FoodItemLimits.name('   '), 'Unknown');
    });

    test('is cut at the API\'s 200 characters', () {
      final long = 'x' * 250;
      expect(FoodItemLimits.name(long), 'x' * 200);
    });

    test('a cut never leaves half of an emoji', () {
      // The API's MaxLength counts UTF-16 units, as Dart's `length` does —
      // but cutting at 200 of them can split a surrogate pair, and a lone
      // surrogate is not valid text to send.
      final name = 'a' + '\u{1F600}' * 150; // 301 units
      expect(FoodItemLimits.name(name), 'a' + '\u{1F600}' * 99);
    });
  });

  group('gramm', () {
    test('0 or less means "per 100 g", as every screen reads it', () {
      // `gramm > 0 ? gramm : 100` is how the diary, the detail screen and
      // both portion sheets read a food. Raising 0 to 1 instead would have
      // made a 250 kcal food 250 kcal per gram.
      expect(FoodItemLimits.gramm(0), 100);
      expect(FoodItemLimits.gramm(-5), 100);
    });

    test('is at most 100000', () {
      expect(FoodItemLimits.gramm(100001), 100000);
    });

    test('leaves a valid amount alone', () {
      expect(FoodItemLimits.gramm(1), 1);
      expect(FoodItemLimits.gramm(250), 250);
      expect(FoodItemLimits.gramm(100000), 100000);
    });
  });

  group('calories', () {
    test('stays between 0 and 20000', () {
      expect(FoodItemLimits.calories(-1), 0);
      expect(FoodItemLimits.calories(0), 0);
      expect(FoodItemLimits.calories(20000), 20000);
      expect(FoodItemLimits.calories(20001), 20000);
    });
  });

  group('protein, carbs and fat', () {
    test('stay between 0 and 5000', () {
      expect(FoodItemLimits.macro(-1), 0);
      expect(FoodItemLimits.macro(0), 0);
      expect(FoodItemLimits.macro(5000), 5000);
      expect(FoodItemLimits.macro(5001), 5000);
    });
  });

  group('parseAmount', () {
    // The custom-food form accepted "1,5" in its validators and then saved
    // with `double.parse`, which throws on the comma: one parser for both.
    test('reads a number with a decimal point or a decimal comma', () {
      expect(FoodItemLimits.parseAmount('12'), 12);
      expect(FoodItemLimits.parseAmount('1.5'), 1.5);
      expect(FoodItemLimits.parseAmount('1,5'), 1.5);
      expect(FoodItemLimits.parseAmount(' 7 '), 7);
    });

    test('refuses nothing, text and negative numbers', () {
      expect(FoodItemLimits.parseAmount(null), isNull);
      expect(FoodItemLimits.parseAmount(''), isNull);
      expect(FoodItemLimits.parseAmount('abc'), isNull);
      expect(FoodItemLimits.parseAmount('-3'), isNull);
    });

    test('refuses what is not a finite number', () {
      // `double.tryParse` reads all three; `.round()` then throws on them.
      expect(FoodItemLimits.parseAmount('NaN'), isNull);
      expect(FoodItemLimits.parseAmount('Infinity'), isNull);
      expect(FoodItemLimits.parseAmount('1e999'), isNull);
    });
  });

  group('fitsOneEntry', () {
    test('up to every limit, an entry fits', () {
      expect(
        FoodItemLimits.fitsOneEntry(
          gramm: 100000,
          calories: 20000,
          protein: 5000,
          carbs: 5000,
          fat: 5000,
        ),
        isTrue,
      );
    });

    test('one over any limit, it does not', () {
      bool fits({
        int? gramm = 100,
        int calories = 100,
        int protein = 10,
        int carbs = 10,
        int fat = 10,
      }) => FoodItemLimits.fitsOneEntry(
        gramm: gramm,
        calories: calories,
        protein: protein,
        carbs: carbs,
        fat: fat,
      );

      expect(fits(gramm: 100001), isFalse);
      expect(fits(calories: 20001), isFalse);
      expect(fits(protein: 5001), isFalse);
      expect(fits(carbs: 5001), isFalse);
      expect(fits(fat: 5001), isFalse);
    });

    test('an entry with no weight of its own is judged on its values', () {
      expect(
        FoodItemLimits.fitsOneEntry(
          calories: 500,
          protein: 20,
          carbs: 60,
          fat: 15,
        ),
        isTrue,
      );
    });
  });

  group('extendedNutrientsJson', () {
    test('null stays null and a short blob stays as it is', () {
      expect(FoodItemLimits.extendedNutrientsJson(null), isNull);
      expect(FoodItemLimits.extendedNutrientsJson('{"fiber":9.3}'), '{"fiber":9.3}');
    });

    test('a blob over 10000 characters is dropped rather than cut', () {
      // Cutting JSON mid-way would leave something that no longer parses;
      // "no micronutrient data" is the honest value.
      expect(FoodItemLimits.extendedNutrientsJson('x' * 10001), isNull);
      expect(FoodItemLimits.extendedNutrientsJson('x' * 10000), 'x' * 10000);
    });
  });
}
