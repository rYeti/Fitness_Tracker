import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// The meal template's twin of `food_item_push_limits_test.dart`. A food saved
/// before the API's ranges were kept on this device still has its empty name —
/// the database stores what it is given — and putting it into a template sent
/// `foodName: ''`, which `MealTemplateItemRequestDto` refuses (`[Required]`).
/// The refusal no longer holds the pull's cursor, but the template itself never
/// synced. The request body is where every template passes on its way to the
/// server, so it is where `MealTemplateRequestDto`'s and
/// `MealTemplateItemRequestDto`'s ranges are kept (docs/mobile-data-usage.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeApiClient api;
  late SyncService sync;
  late MealTemplateDao templates;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncService.resetForTesting();
    db = AppDatabase.test(NativeDatabase.memory());
    api = FakeApiClient()..stubEmptyPull();
    templates = MealTemplateDao(db);
    sync = SyncService(db: db, apiClient: api, mealTemplateDao: templates);
  });

  tearDown(() => db.close());

  Map<String, dynamic> sentTemplate() =>
      api.posts.singleWhere((p) => p.path == 'api/MealTemplate').data
          as Map<String, dynamic>;

  test('a template the API would refuse is sent inside its ranges', () async {
    await templates.insertTemplate({
      'name': '   ',
      'description': 'd' * 2500,
      'category': 'Breakfast',
      'total_weight_grams': 250000.0,
      'items': [
        {
          'foodName': '',
          'quantity': 200000.0,
          'unit': '',
          'calories': 30000.0,
          'protein': -1.0,
          'carbs': 6000.0,
          'fat': 12.5,
          'extendedNutrientsJson': 'x' * 4001,
        },
      ],
    });

    await sync.syncAll();

    final sent = sentTemplate();
    expect(sent['name'], 'Unknown');
    expect((sent['description'] as String).length, 2000);
    expect(sent['category'], 'Breakfast');
    expect(sent['totalWeightGrams'], 100000.0);
    final item = (sent['items'] as List).single as Map;
    expect(item['foodName'], 'Unknown');
    expect(item['quantity'], 100000.0);
    expect(item['unit'], 'g');
    expect(item['calories'], 20000.0);
    expect(item['protein'], 0.0);
    expect(item['carbs'], 5000.0);
    expect(item['fat'], 12.5);
    expect(item['extendedNutrientsJson'], isNull);
  });

  test('a valid template is sent exactly as saved', () async {
    await templates.insertTemplate({
      'name': 'Overnight oats',
      'description': 'Soak the night before.',
      'category': 'Breakfast',
      'total_weight_grams': 350.0,
      'items': [
        {
          'foodName': 'Rolled oats',
          'quantity': 80.0,
          'unit': 'g',
          'calories': 303.0,
          'protein': 10.4,
          'carbs': 53.6,
          'fat': 5.6,
          'extendedNutrientsJson': '{"fiber":7.4}',
        },
      ],
    });

    await sync.syncAll();

    final sent = sentTemplate();
    expect(sent['name'], 'Overnight oats');
    expect(sent['description'], 'Soak the night before.');
    expect(sent['totalWeightGrams'], 350.0);
    final item = (sent['items'] as List).single as Map;
    expect(item['foodName'], 'Rolled oats');
    expect(item['quantity'], 80.0);
    expect(item['protein'], 10.4);
    expect(item['extendedNutrientsJson'], '{"fiber":7.4}');
  });
}
