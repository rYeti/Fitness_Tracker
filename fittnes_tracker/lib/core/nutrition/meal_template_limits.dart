import 'food_item_limits.dart';

/// The ranges the API accepts for a meal template and its items.
///
/// **`FitTracker.Api/DTOs/MealTemplateRequestDto.cs` and
/// `MealTemplateItemRequestDto.cs` are the authority.** This mirrors them, as
/// [FoodItemLimits] mirrors `FoodItemRequestDto`, and is kept where the request
/// body is built (`NutritionSync._mealTemplateBody`) for the same reason: a
/// template outside these ranges is refused on every push, and a template can
/// hold a food saved before the food ranges were kept on this device — an
/// empty name, say, which the database still stores as it was given. See
/// `docs/mobile-data-usage.md`.
abstract final class MealTemplateLimits {
  static const maxNameLength = 200;
  static const maxDescriptionLength = 2000;
  static const maxCategoryLength = 50;
  static const maxWeight = 100000.0;
  static const maxItemNameLength = 200;
  static const maxUnitLength = 20;
  static const maxItemCalories = 20000.0;
  static const maxItemMacro = 5000.0;
  static const maxItemExtendedNutrientsJsonLength = 4000;

  /// The template's own name, which the API requires.
  static String name(String raw) => FoodItemLimits.requiredText(
    raw,
    maxLength: maxNameLength,
    fallback: FoodItemLimits.fallbackName,
  );

  static String? description(String? raw) =>
      raw == null ? null : FoodItemLimits.cut(raw, maxDescriptionLength);

  /// Required by the API; the app only ever writes one of its four meals.
  static String category(String raw) => FoodItemLimits.requiredText(
    raw,
    maxLength: maxCategoryLength,
    fallback: 'Snacks',
  );

  /// The batch weight, and an item's quantity: 0 to 100000.
  static double weight(double value) => value.clamp(0, maxWeight).toDouble();

  static String itemName(String raw) => FoodItemLimits.requiredText(
    raw,
    maxLength: maxItemNameLength,
    fallback: FoodItemLimits.fallbackName,
  );

  /// Required by the API; grams, unless the item says otherwise.
  static String unit(String raw) =>
      FoodItemLimits.requiredText(raw, maxLength: maxUnitLength, fallback: 'g');

  static double calories(double value) =>
      value.clamp(0, maxItemCalories).toDouble();

  /// For protein, carbs and fat alike.
  static double macro(double value) => value.clamp(0, maxItemMacro).toDouble();

  /// Null when over the API's limit, as [FoodItemLimits.extendedNutrientsJson]
  /// is for a food. A blob this device encoded is far below it; one the server
  /// sent on a food, written by another client, may not be.
  static String? extendedNutrientsJson(String? value) =>
      value != null && value.length > maxItemExtendedNutrientsJsonLength
          ? null
          : value;
}
