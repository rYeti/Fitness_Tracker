import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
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

  Future<FoodItemData> row(int id) async =>
      (await db.foodItemDao.getFoodItemById(id))!;

  test('a new food the API would refuse is sent inside its ranges, and the '
      'device keeps what the user saved', () async {
    final id = await db
        .into(db.foodItem)
        .insert(
          FoodItemCompanion.insert(
            name: '',
            calories: 99999,
            protein: -4,
            carbs: 9000,
            fat: 3,
            gramm: const Value(0),
            extendedNutrientsJson: Value('x' * 10001),
          ),
        );

    await sync.syncAll();

    final sent =
        api.posts.singleWhere((p) => p.path == 'api/FoodItem').data as Map;
    expect(sent['name'], 'Unknown');
    // 0 g is how the app says "per 100 g" — `gramm > 0 ? gramm : 100` on
    // every screen — so that is what the server is told.
    expect(sent['gramm'], 100);
    expect(sent['calories'], 20000);
    expect(sent['protein'], 0);
    expect(sent['carbs'], 5000);
    expect(sent['fat'], 3);
    expect(sent['extendedNutrientsJson'], isNull);

    final saved = await row(id);
    expect(saved.syncStatus, SyncStatus.synced.index);
    expect(saved.name, '');
    expect(saved.gramm, 0);
    expect(saved.calories, 99999);
  });

  test('an edit the API would refuse is sent inside its ranges too', () async {
    final id = await db.untracked(
      () => db
          .into(db.foodItem)
          .insert(
            FoodItemCompanion.insert(
              name: 'Oats',
              calories: 379,
              protein: 13,
              carbs: 67,
              fat: 7,
              serverId: const Value('server-f1'),
              syncStatus: const Value(1),
            ),
          ),
    );
    await (db.update(db.foodItem)..where((t) => t.id.equals(id))).write(
      const FoodItemCompanion(name: Value('   '), gramm: Value(0)),
    );

    await sync.syncAll();

    final sent =
        api.puts.singleWhere((p) => p.path == 'api/FoodItem/server-f1').data
            as Map;
    expect(sent['name'], 'Unknown');
    expect(sent['gramm'], 100);
    expect((await row(id)).syncStatus, SyncStatus.synced.index);
  });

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
