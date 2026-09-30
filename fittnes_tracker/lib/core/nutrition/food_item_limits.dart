/// The ranges the API accepts for a food item.
///
/// **`FitTracker.Api/DTOs/FoodItemRequestDto.cs` is the authority.** This
/// mirrors it, and must change with it: a food outside these ranges is refused
/// with a 400 on every push for ever. The meal holding it can then never be
/// sent, and a pull that holds a row back never stores its cursor, so the phone
/// downloaded its whole account again on every app open. Nothing about `0`
/// grams or an empty name is a type error, which is why every writer goes
/// through `FoodItemDao`, and `FoodItemDao` through here. See
/// `docs/mobile-data-usage.md`.
abstract final class FoodItemLimits {
  /// What a food nobody named is called. Open Food Facts answers
  /// `"product_name": ""` for products without one, and the API's `[Required]`
  /// refuses an empty name.
  static const fallbackName = 'Unknown';

  static const maxNameLength = 200;
  static const minGramm = 1;
  static const maxGramm = 100000;
  static const maxCalories = 20000;
  static const maxMacro = 5000;
  static const maxExtendedNutrientsJsonLength = 10000;

  /// [raw], trimmed and cut to [maxNameLength]; [fallbackName] when nothing is
  /// left of it.
  static String name(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallbackName;
    return trimmed.length > maxNameLength
        ? trimmed.substring(0, maxNameLength)
        : trimmed;
  }

  /// A number typed into a food form, read with a decimal point or a decimal
  /// comma; null for nothing, text, or a negative number. One parser for the
  /// validator and the save: the validator accepted "1,5" and `double.parse`
  /// then threw on it.
  static double? parseAmount(String? text) {
    final parsed = double.tryParse((text ?? '').trim().replaceAll(',', '.'));
    return parsed == null || parsed < 0 ? null : parsed;
  }

  /// At least [minGramm]: an amount that rounds to 0 g is refused.
  static int gramm(int value) => value.clamp(minGramm, maxGramm);

  static int calories(int value) => value.clamp(0, maxCalories);

  /// For protein, carbs and fat alike.
  static int macro(int value) => value.clamp(0, maxMacro);

  /// Null when [value] is over the API's limit. A cut-off JSON blob would no
  /// longer parse; "no micronutrient data" is the honest value.
  static String? extendedNutrientsJson(String? value) =>
      value != null && value.length > maxExtendedNutrientsJsonLength
          ? null
          : value;
}
