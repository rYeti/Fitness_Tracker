import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// Every screen that saves a food goes through `FoodItemDao`, so this is where
/// a value the server would refuse (400 for ever, see
/// docs/mobile-data-usage.md) is stopped: one place, not nine call sites that
/// each have to remember the API's ranges.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<FoodItemData> row(int id) async =>
      (await db.foodItemDao.getFoodItemById(id))!;

  test('insertFoodItem saves a valid food exactly as given', () async {
    final id = await db.foodItemDao.insertFoodItem(
      FoodItemCompanion.insert(
        name: 'Rolled oats',
        calories: 379,
        protein: 13,
        carbs: 67,
        fat: 7,
        gramm: const Value(100),
      ),
    );

    final saved = await row(id);
    expect(saved.name, 'Rolled oats');
    expect(saved.calories, 379);
    expect(saved.gramm, 100);
  });

  test('insertFoodItem repairs what the API would refuse', () async {
    final id = await db.foodItemDao.insertFoodItem(
      FoodItemCompanion.insert(
        name: '',
        calories: 99999,
        protein: -4,
        carbs: 9000,
        fat: 0,
        gramm: const Value(0),
        extendedNutrientsJson: Value('x' * 10001),
      ),
    );

    final saved = await row(id);
    expect(saved.name, 'Unknown');
    expect(saved.calories, 20000);
    expect(saved.protein, 0);
    expect(saved.carbs, 5000);
    expect(saved.gramm, 1);
    expect(saved.extendedNutrientsJson, isNull);
  });

  test('insertFoodItem leaves an unset gramm to the column default', () async {
    final id = await db.foodItemDao.insertFoodItem(
      FoodItemCompanion.insert(
        name: 'Apple',
        calories: 52,
        protein: 0,
        carbs: 14,
        fat: 0,
      ),
    );

    expect((await row(id)).gramm, 100);
  });

  test('updateFoodItem repairs what the API would refuse', () async {
    final id = await db.foodItemDao.insertFoodItem(
      FoodItemCompanion.insert(
        name: 'Oats',
        calories: 320,
        protein: 12,
        carbs: 54,
        fat: 6,
      ),
    );

    await db.foodItemDao.updateFoodItem(
      id,
      calories: 25000,
      protein: -1,
      carbs: 54,
      fat: 6000,
      gramm: 0,
      extendedNutrientsJson: Value('x' * 10001),
    );

    final saved = await row(id);
    expect(saved.calories, 20000);
    expect(saved.protein, 0);
    expect(saved.fat, 5000);
    expect(saved.gramm, 1);
    expect(saved.extendedNutrientsJson, isNull);
  });

  test('updateFoodItem keeps a valid edit and leaves the blob alone', () async {
    final id = await db.foodItemDao.insertFoodItem(
      FoodItemCompanion.insert(
        name: 'Oats',
        calories: 320,
        protein: 12,
        carbs: 54,
        fat: 6,
        extendedNutrientsJson: const Value('{"fiber":9.3}'),
      ),
    );

    await db.foodItemDao.updateFoodItem(
      id,
      calories: 640,
      protein: 24,
      carbs: 108,
      fat: 12,
      gramm: 200,
    );

    final saved = await row(id);
    expect(saved.calories, 640);
    expect(saved.gramm, 200);
    expect(saved.extendedNutrientsJson, '{"fiber":9.3}');
  });
}
