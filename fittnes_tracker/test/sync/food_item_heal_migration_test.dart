import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// The one-off repair in `onUpgrade`'s `if (from < 45)` branch.
///
/// A food item outside `FoodItemRequestDto`'s ranges (an empty name from an
/// unnamed barcode product, an amount that rounded to 0 g) is refused by the
/// API with a 400 on every push. The meal holding it can then never be sent,
/// and a pull that holds a row back never stores its cursor — so a phone with
/// one such food downloaded its whole account again on every app open
/// (docs/mobile-data-usage.md). Stopping new ones (`FoodItemLimits`) does
/// nothing for the phones that already hold one, and those are the phones
/// whose data is being spent. This repairs them in place.
///
/// Uses a file for the same reason as `plan_active_backfill_migration_test.dart`:
/// an in-memory database always takes `onCreate`, and `onUpgrade` never runs.
void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('forgeform_food_heal');
    file = File('${tempDir.path}/app.sqlite');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// A version-44 install holding the food items in [foods], each given as
  /// `(name, calories, gramm, blob, syncStatus)`; protein, carbs and fat are
  /// fixed and valid.
  Future<void> givenAnInstallAt44(
    List<(String, int, int, String?, int)> foods,
  ) async {
    final old = AppDatabase.test(NativeDatabase(file));
    await old.customStatement('SELECT 1');
    var id = 1;
    for (final (name, calories, gramm, blob, syncStatus) in foods) {
      await old.customStatement(
        'INSERT INTO food_item (id, name, calories, protein, carbs, fat, '
        'gramm, extended_nutrients_json, sync_status, server_id) '
        'VALUES (?, ?, ?, 10, 20, 5, ?, ?, ?, ?)',
        [id, name, calories, gramm, blob, syncStatus, 'srv-${id++}'],
      );
    }
    await old.customStatement('PRAGMA user_version = 44');
    await old.close();
  }

  Future<FoodItemData> food(AppDatabase db, int id) async =>
      (await db.foodItemDao.getFoodItemById(id))!;

  test('an empty name, 0 g and a huge value are repaired', () async {
    await givenAnInstallAt44([('', 99999, 0, null, 0)]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    final repaired = await food(db, 1);
    expect(repaired.name, 'Unknown');
    expect(repaired.calories, 20000);
    expect(repaired.gramm, 1);
    // What was valid about it is kept.
    expect(repaired.protein, 10);
    expect(repaired.carbs, 20);
  });

  test('a name of only whitespace is repaired, a long one is cut', () async {
    await givenAnInstallAt44([
      ('  \t ', 100, 100, null, 0),
      ('y' * 300, 100, 100, null, 0),
    ]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    expect((await food(db, 1)).name, 'Unknown');
    expect((await food(db, 2)).name, 'y' * 200);
  });

  test('a blob over 10000 characters is dropped', () async {
    await givenAnInstallAt44([('Oats', 100, 100, 'x' * 10001, 0)]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    expect((await food(db, 1)).extendedNutrientsJson, isNull);
  });

  test('a repaired food that is on the server is queued to be sent again', () async {
    // Its server copy is whatever was accepted before validation existed; the
    // ordinary pending-update push is what makes the two agree.
    await givenAnInstallAt44([('', 100, 0, null, 1)]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    expect((await food(db, 1)).syncStatus, 2);
  });

  test('a repaired food that never synced stays pending, and a delete stays a delete', () async {
    await givenAnInstallAt44([
      ('', 100, 0, null, 0),
      ('', 100, 0, null, 3),
    ]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    expect((await food(db, 1)).syncStatus, 0);
    expect((await food(db, 2)).syncStatus, 3);
  });

  test('a valid food is left exactly as it was', () async {
    await givenAnInstallAt44([('Rolled oats', 379, 100, '{"fiber":9.3}', 1)]);

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    final untouched = await food(db, 1);
    expect(untouched.name, 'Rolled oats');
    expect(untouched.calories, 379);
    expect(untouched.gramm, 100);
    expect(untouched.extendedNutrientsJson, '{"fiber":9.3}');
    // Still clean: nothing about it would be sent again.
    expect(untouched.syncStatus, 1);
  });

  test('schemaVersion stays ahead of the last version without the repair', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    expect(db.schemaVersion, greaterThan(44));
  });
}
