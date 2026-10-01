import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';
import 'package:ForgeForm/feature/food_tracking/data/repositories/meal_template_repository.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/meal_templates_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Logging a portion of a batch template. Two things went wrong here without
/// a type error between them (docs/mobile-data-usage.md): the portion field
/// read "175,5" with `double.tryParse`, got null, and silently logged the
/// whole batch; and a portion too large for one entry was saved as typed and
/// sent to the server as something else.
void main() {
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.test(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> bounded(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> openPizza(WidgetTester tester) async {
    await MealTemplateRepository(db).createMealTemplate(
      MealTemplate(
        name: 'Friday pizza',
        category: 'Breakfast',
        totalWeightGrams: 350,
        items: [
          MealTemplateItem(
            templateId: -1,
            foodId: 0,
            foodName: 'Pizza',
            quantity: 350,
            unit: 'g',
            calories: 746,
            protein: 35,
            carbs: 95,
            fat: 25,
          ),
        ],
      ),
    );
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          Provider<MealTemplateRepository>(
            create: (_) => MealTemplateRepository(db),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MealTemplatesScreen(),
        ),
      ),
    );
    await bounded(tester);
    await tester.tap(find.text('Friday pizza'));
    await bounded(tester);
  }

  Finder portionField() => find.byType(TextField).first;

  testWidgets('a portion typed with a decimal comma is that portion', (
    tester,
  ) async {
    await openPizza(tester);

    await tester.enterText(portionField(), '175,5');
    await bounded(tester);

    // 175.5 g of a 350 g, 746 kcal batch. The whole batch (746) is what
    // "175,5" used to log.
    expect(find.text('374'), findsOneWidget);
    expect(find.text('746'), findsNothing);
  });

  testWidgets('a portion too large for one entry is refused', (tester) async {
    await openPizza(tester);

    // 10 kg of it is 21,314 kcal; one entry holds 20,000.
    await tester.enterText(portionField(), '10000');
    await bounded(tester);

    expect(find.text('Too much for one entry — log it as two'), findsOneWidget);
    final log = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Log Portion'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(log.onPressed, isNull);
  });
}
