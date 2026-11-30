import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/seed_verified_foods.dart';

/// A browser lost the seeded foods to the localStorage quota while the prefs
/// gate said "done", so it never seeded again (docs/web-database-storage.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('seeds again when the gate says done but the table is empty', () async {
    SharedPreferences.setMockInitialValues({
      verifiedFoodsSeedVersionPrefsKey: kVerifiedFoodsSeedVersion,
    });
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    await seedVerifiedFoodsIfNeeded(db);

    expect(await db.select(db.verifiedFoodTable).get(), isNotEmpty);
  });
}
