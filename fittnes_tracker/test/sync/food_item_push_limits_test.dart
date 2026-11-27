import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// The API refuses a food item outside `FoodItemRequestDto`'s ranges with a
/// 400, on every push, for ever — and the meal holding it with it, and with
/// that the pull's cursor (docs/mobile-data-usage.md). The request body is
/// the one place every food passes through on its way to the server, however
/// it came to be on the device, so it is where the ranges are kept: not the
/// screens that save foods (a row saved before the rule, or by a path nobody
/// thought of, would still be sent), and not the database (which would change
/// what the user saved, and what the server sent).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeApiClient api;
  late SyncService sync;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncService.resetForTesting();
    db = AppDatabase.test(NativeDatabase.memory());
    api = FakeApiClient()..stubEmptyPull();
    sync = SyncService(
      db: db,
      apiClient: api,
      mealTemplateDao: MealTemplateDao(db),
    );
  });

  tearDown(() => db.close());

  test('a food the server sends is kept exactly as sent', () async {
    // The device changing a server row as it stored it, then marking it
    // synced, would leave the two disagreeing with nothing to send.
    api.changes['foodItems'] = [
      {
        ...serverFoodItem(id: 'server-f9', name: 'y' * 250),
        'gramm': 0,
      },
    ];

    await sync.pullAll();

    final pulled = await db.foodItemDao.getByServerId('server-f9');
    expect(pulled!.name, 'y' * 250);
    expect(pulled.gramm, 0);
    expect(pulled.syncStatus, SyncStatus.synced.index);
  });
}
