import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/feature/food_tracking/data/repositories/meal_template_repository.dart';
import 'package:ForgeForm/feature/food_tracking/data/repositories/nutrition_repository.dart';

/// Saving a logged meal as a template keeps each food at the amount and with
/// the nutrients it was logged with, and applying that template logs fresh
/// rows rather than linking the original entries into a second meal.
/// See docs/meal-as-template.md.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late MealTemplateRepository templates;
  late NutritionRepository nutrition;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.test(NativeDatabase.memory());
    templates = MealTemplateRepository(db);
    nutrition = NutritionRepository(db);
  });
  tearDown(() => db.close());

  Future<List<FoodItemData>> logLunch() async {
    for (final (name, gramm, kcal, fibre) in [
      ('Oats', 80, 300, 8.0),
      ('Skyr', 250, 160, null),
    ]) {
      final id = await db.foodItemDao.insertFoodItem(
        FoodItemCompanion.insert(
          name: name,
          calories: kcal,
          protein: 12,
          carbs: 40,
          fat: 5,
          gramm: Value(gramm),
          extendedNutrientsJson: Value(
            fibre == null ? null : ExtendedNutrients(fiber: fibre).toJsonString(),
          ),
        ),
      );
      await nutrition.addFoodToMeal(
        'Lunch',
        (await db.foodItemDao.getFoodItemById(id))!,
      );
    }
    return nutrition.getFoodItemsForCategory('Lunch');
  }

  test('the template carries the meal\'s foods as logged', () async {
    final lunch = await logLunch();

    await templates.saveMealAsTemplate(
      name: 'Work lunch',
      category: 'Lunch',
      foods: lunch,
    );

    final saved = (await templates.getTemplatesByCategory('Lunch')).single;
    expect(saved.name, 'Work lunch');
    expect(
      saved.items.map((i) => (i.foodName, i.quantity, i.calories)),
      [('Oats', 80.0, 300.0), ('Skyr', 250.0, 160.0)],
    );
    expect(saved.items.first.extendedNutrients!.fiber, 8.0);
    // Nobody reported Skyr's micronutrients: still null, never zero.
    expect(saved.items.last.extendedNutrients, isNull);
  });

  test('applying it logs new entries, not the original ones', () async {
    final lunch = await logLunch();
    await templates.saveMealAsTemplate(
      name: 'Work lunch',
      category: 'Lunch',
      foods: lunch,
    );
    final saved = (await templates.getTemplatesByCategory('Lunch')).single;

    await nutrition.applyTemplateToMeal('Dinner', saved.items);

    final dinner = await nutrition.getFoodItemsForCategory('Dinner');
    expect(dinner.map((f) => (f.name, f.gramm)), [('Oats', 80), ('Skyr', 250)]);
    expect(
      dinner.map((f) => f.id).toSet().intersection(lunch.map((f) => f.id).toSet()),
      isEmpty,
    );
  });
}
