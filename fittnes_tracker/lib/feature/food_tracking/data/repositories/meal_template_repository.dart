import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import '../models/meal_template.dart';

class MealTemplateRepository {
  final AppDatabase db;
  late final MealTemplateDao _mealTemplateDao;

  MealTemplateRepository(this.db) {
    _mealTemplateDao = MealTemplateDao(db);
  }

  // Create a new meal template
  Future<int> createMealTemplate(MealTemplate template) async {
    // Convert MealTemplate to Map
    final templateMap = {
      'name': template.name,
      'description': template.description ?? '',
      'category': template.category,
      if (template.totalWeightGrams != null)
        'total_weight_grams': template.totalWeightGrams,
      'items': [],
    };

    // Insert the template and get the ID
    final templateId = await _mealTemplateDao.insertTemplate(templateMap);

    // Insert each item with the template ID
    for (var item in template.items) {
      final itemMap = {
        'templateId': templateId,
        'foodId': item.foodId,
        'foodName': item.foodName,
        'quantity': item.quantity,
        'unit': item.unit,
        'calories': item.calories,
        'protein': item.protein,
        'carbs': item.carbs,
        'fat': item.fat,
        'extendedNutrientsJson': item.extendedNutrients?.toJsonString(),
      };

      await _mealTemplateDao.insertTemplateItem(itemMap);
    }

    return templateId;
  }

  /// Saves a logged meal's foods as a new template, each at the amount and
  /// with the nutrients it was logged with (a logged row already stores them
  /// scaled to its own `gramm`). See docs/meal-as-template.md.
  Future<int> saveMealAsTemplate({
    required String name,
    required String category,
    required List<FoodItemData> foods,
  }) {
    return createMealTemplate(
      MealTemplate(
        name: name,
        category: category,
        items: [
          for (final food in foods)
            MealTemplateItem(
              templateId: -1,
              // Not tied to the logged row: applying the template must log a
              // fresh copy, never link this entry into a second meal.
              foodId: 0,
              foodName: food.name,
              // `gramm` 0 means "per 100 g" to every reader; say so here.
              quantity: (food.gramm > 0 ? food.gramm : 100).toDouble(),
              unit: 'g',
              calories: food.calories.toDouble(),
              protein: food.protein.toDouble(),
              carbs: food.carbs.toDouble(),
              fat: food.fat.toDouble(),
              extendedNutrients: food.extendedNutrientsJson == null
                  ? null
                  : ExtendedNutrients.fromJsonString(
                      food.extendedNutrientsJson!,
                    ),
            ),
        ],
      ),
    );
  }

  // Get all meal templates
  Future<List<MealTemplate>> getAllTemplates() async {
    final templateMaps = await _mealTemplateDao.getAllTemplates();
    return _convertToTemplates(templateMaps);
  }

  // Get templates by category
  Future<List<MealTemplate>> getTemplatesByCategory(String category) async {
    final templateMaps = await _mealTemplateDao.getTemplatesByCategory(
      category,
    );
    return _convertToTemplates(templateMaps);
  }

  // Get all items for a template
  Future<List<MealTemplateItem>> getTemplateItems(int templateId) async {
    final itemMaps = await _mealTemplateDao.getTemplateItems(templateId);
    return itemMaps
        .map(
          (map) => MealTemplateItem(
            id: map['id'],
            templateId: map['templateId'],
            foodId: map['foodId'],
            foodName: map['foodName'],
            quantity: map['quantity'],
            unit: map['unit'],
            calories: map['calories'],
            protein: map['protein'],
            carbs: map['carbs'],
            fat: map['fat'],
            extendedNutrients: parseTemplateItemNutrients(map),
          ),
        )
        .toList();
  }

  // Helper to convert template maps to MealTemplate objects
  List<MealTemplate> _convertToTemplates(
    List<Map<String, dynamic>> templateMaps,
  ) {
    return templateMaps.map((map) {
      final items =
          (map['items'] as List<dynamic>)
              .map(
                (item) => MealTemplateItem(
                  id: item['id'],
                  templateId: map['id'],
                  // Templates pulled from the server before the sync fix
                  // never stored a foodId for their items — fall back to the
                  // same "not tied to a food-catalog row" sentinel used when
                  // creating templates locally.
                  foodId: item['foodId'] ?? 0,
                  foodName: item['foodName'] ?? '',
                  quantity: (item['quantity'] as num?)?.toDouble() ?? 0.0,
                  unit: item['unit'] ?? 'g',
                  calories: (item['calories'] as num?)?.toDouble() ?? 0.0,
                  protein: (item['protein'] as num?)?.toDouble() ?? 0.0,
                  carbs: (item['carbs'] as num?)?.toDouble() ?? 0.0,
                  fat: (item['fat'] as num?)?.toDouble() ?? 0.0,
                  extendedNutrients: parseTemplateItemNutrients(
                    Map<String, dynamic>.from(item as Map),
                  ),
                ),
              )
              .toList();

      return MealTemplate(
        id: map['id'],
        name: map['name'],
        description: map['description'],
        category: map['category'],
        items: items,
        totalWeightGrams: (map['total_weight_grams'] as num?)?.toDouble(),
        sentByTrainer: map['sent_by_trainer'] == true,
      );
    }).toList();
  }

  /// The free plan's limit on templates. It counts only the templates the
  /// user made: one their trainer sent can't use up the room for their own.
  static const freeTemplateLimit = 10;

  /// Whether a user without premium may create another template. The one
  /// check both "create" buttons on the templates screen use.
  Future<bool> canCreateOnFreePlan() async {
    final own = (await getAllTemplates()).where((t) => !t.sentByTrainer);
    return own.length < freeTemplateLimit;
  }

  // Update an existing template
  Future<void> updateMealTemplate(MealTemplate template) async {
    if (template.id == null) {
      throw Exception('Cannot update template without an ID');
    }

    // First delete all existing items for this template
    await _mealTemplateDao.deleteTemplateItems(template.id!);

    // Create template map with base data (without items)
    final templateMap = {
      'id': template.id,
      'name': template.name,
      'description': template.description ?? '',
      'category': template.category,
      if (template.totalWeightGrams != null)
        'total_weight_grams': template.totalWeightGrams,
      'items': [],
    };

    // Update the template
    final success = await _mealTemplateDao.updateTemplate(
      templateMap,
      template.id!,
    );

    if (success) {
      // Add all items one by one
      for (var item in template.items) {
        final itemMap = {
          'templateId': template.id,
          'foodId': item.foodId,
          'foodName': item.foodName,
          'quantity': item.quantity,
          'unit': item.unit,
          'calories': item.calories,
          'protein': item.protein,
          'carbs': item.carbs,
          'fat': item.fat,
          'extendedNutrientsJson': item.extendedNutrients?.toJsonString(),
        };

        await _mealTemplateDao.insertTemplateItem(itemMap);
      }

    } else {
      throw Exception('Template not found or could not be updated');
    }
  }

  // Delete a template
  Future<void> deleteMealTemplate(int templateId) async {
    await _mealTemplateDao.deleteTemplate(templateId);
  }
}
