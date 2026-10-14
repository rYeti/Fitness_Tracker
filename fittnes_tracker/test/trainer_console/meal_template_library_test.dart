import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/nutrition_provider.dart';

import 'fakes.dart';

/// The console's meal template library (docs/trainer-nutrition-targets.md §8):
/// what is written to the server, and what a failure turns into.
void main() {
  MealTemplate meal({ExtendedNutrients? nutrients}) => MealTemplate(
    name: 'Overnight oats',
    description: 'Prep the night before',
    category: 'Breakfast',
    totalWeightGrams: 420,
    items: [
      MealTemplateItem(
        templateId: -1,
        foodId: 0,
        foodName: 'Oats',
        quantity: 80,
        unit: 'g',
        calories: 300.5,
        protein: 11,
        carbs: 50,
        fat: 6,
        extendedNutrients: nutrients,
      ),
    ],
  );

  NutritionProvider provider(FakeTrainerConsoleRepository repository) =>
      NutritionProvider(repository: repository);

  FakeTrainerConsoleRepository fake() =>
      FakeTrainerConsoleRepository(rosterWithStats: [fakeRosterEntry()], nutrition: fakeNutrition());

  DioException answered(int status) {
    final options = RequestOptions(path: 'api/TrainerConsole');
    return DioException(
      requestOptions: options,
      response: Response(requestOptions: options, statusCode: status),
      type: DioExceptionType.badResponse,
    );
  }

  group('the request body', () {
    test('carries the minted id and the item exactly, with no micronutrients as null', () {
      final body = TrainerMealTemplate.requestBody(meal(), 'id-1');

      expect(body['id'], 'id-1');
      expect(body['name'], 'Overnight oats');
      expect(body['totalWeightGrams'], 420);
      final item = (body['items'] as List).single as Map<String, dynamic>;
      expect(item['calories'], 300.5);
      // "No data" must never become an empty object, which reads as "all zero".
      expect(item['extendedNutrientsJson'], isNull);
    });

    test('keeps a micronutrient blob through a library round trip', () {
      final nutrients = ExtendedNutrients.fromJsonString('{"fiber":0.008}');
      final body = TrainerMealTemplate.requestBody(meal(nutrients: nutrients), 'id-1');
      final sent = (body['items'] as List).single['extendedNutrientsJson'] as String;

      final read = TrainerMealTemplate.fromJson({
        'id': 'id-1',
        'name': 'Overnight oats',
        'category': 'Breakfast',
        'items': [
          {'foodName': 'Oats', 'quantity': 80, 'unit': 'g', 'calories': 1, 'protein': 1, 'carbs': 1, 'fat': 1, 'extendedNutrientsJson': sent},
        ],
      });

      expect(read.items.single.extendedNutrients?.toJsonString(), sent);
    });

    test('a blob that does not parse costs the item its micronutrients, not the list its meals', () {
      final read = TrainerMealTemplate.fromJson({
        'id': 'id-1',
        'name': 'Overnight oats',
        'category': 'Breakfast',
        'items': [
          {'foodName': 'Oats', 'extendedNutrientsJson': 'not json'},
        ],
      });

      expect(read.items.single.extendedNutrients, isNull);
      expect(read.itemCount, 1);
    });

    test('is kept inside the API ranges rather than refused by it on every save', () {
      final huge = meal();
      final body = TrainerMealTemplate.requestBody(
        MealTemplate(name: '', category: '', items: huge.items, totalWeightGrams: 1e9),
        'id-1',
      );

      expect(body['name'], isNotEmpty);
      expect(body['category'], isNotEmpty);
      expect(body['totalWeightGrams'], 100000);
    });
  });

  group('saving', () {
    test('a new meal is a create, an existing one an update, both under the id given', () async {
      final repository = fake();
      final nutrition = provider(repository);

      expect(await nutrition.saveMealTemplate(meal(), 'new-id', existing: false), isNull);
      expect(await nutrition.saveMealTemplate(meal(), 'old-id', existing: true), isNull);

      expect(repository.templateWrites.map((w) => (w.op, w.id)), [('create', 'new-id'), ('update', 'old-id')]);
    });

    test('a create sent again after a lost answer names the same meal', () async {
      final repository = fake()..templateWriteFailure = DioException(
        requestOptions: RequestOptions(path: 'x'),
        type: DioExceptionType.receiveTimeout,
      );
      final nutrition = provider(repository);

      expect(await nutrition.saveMealTemplate(meal(), 'new-id', existing: false), ConsoleError.saveMealTemplate);
      expect(await nutrition.saveMealTemplate(meal(), 'new-id', existing: false), isNull);

      expect(repository.templateWrites.map((w) => w.id), ['new-id', 'new-id']);
    });

    test('a lapsed licence is named, not reported as a failed save', () async {
      final repository = fake()..templateWriteFailure = answered(402);

      expect(
        await provider(repository).saveMealTemplate(meal(), 'id-1', existing: false),
        ConsoleError.licenceLapsed,
      );
    });
  });

  group('deleting', () {
    test('removes the library meal', () async {
      final repository = fake();

      expect(await provider(repository).deleteMealTemplate('tpl-oats'), isNull);
      expect(repository.templateWrites.single.op, 'delete');
    });

    test('a failure is an error to show, not a thrown exception', () async {
      final repository = fake()..templateWriteFailure = answered(500);

      expect(await provider(repository).deleteMealTemplate('tpl-oats'), ConsoleError.deleteMealTemplate);
    });
  });
}
