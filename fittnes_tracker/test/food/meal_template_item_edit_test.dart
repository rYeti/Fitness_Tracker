import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';

/// A food in a meal template whose grams were mistyped used to be fixable only
/// by removing it and searching for it again. Its amount is now edited in
/// place; what's pinned here is that everything it carries scales with it.
void main() {
  MealTemplateItem oats({double quantity = 50}) => MealTemplateItem(
    templateId: 1,
    foodId: 7,
    foodName: 'Rolled oats',
    quantity: quantity,
    unit: 'g',
    calories: 190,
    protein: 6.5,
    carbs: 33.5,
    fat: 3.5,
    extendedNutrients: const ExtendedNutrients(fiber: 5),
  );

  test('withQuantity scales macros and micronutrients, null stays null', () {
    final edited = oats().withQuantity(80);

    expect(edited.quantity, 80);
    expect(edited.calories, closeTo(304, 1e-9));
    expect(edited.protein, closeTo(10.4, 1e-9));
    expect(edited.carbs, closeTo(53.6, 1e-9));
    expect(edited.fat, closeTo(5.6, 1e-9));
    expect(edited.extendedNutrients!.fiber, closeTo(8, 1e-9));
    expect(edited.extendedNutrients!.sugar, isNull);
    expect(edited.foodId, 7);
  });

  test('withQuantity reads a quantity of 0 as 100 g', () {
    expect(oats(quantity: 0).withQuantity(50).calories, closeTo(95, 1e-9));
  });

}
