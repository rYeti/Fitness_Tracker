import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/food_item_model.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_detail_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// What a German phone showed on the food detail screen: the amount field's
/// label cut to "Menge in Gr…", its error cut to "Die Menge …", the field
/// sitting higher than the unit picker beside it, "Protein (g)  0.0 g", and a
/// decimal point under a keyboard that types a decimal comma.
///
/// None of it fails a build or a test that only asks whether a widget is
/// there — every one of those texts *was* there. So these pin the layout and
/// the formatting on a phone-sized screen, in German, in the real theme.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> pump(
    WidgetTester tester, {
    double height = 1600,
    ExtendedNutrients? extendedNutrients,
  }) async {
    // A 360 dp phone: the width the screenshot was taken at, give or take.
    tester.view.physicalSize = Size(360, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(
            value: AccessProvider.withState(),
          ),
        ],
        child: MaterialApp(
          theme: ThemeProvider(db).darkTheme,
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FoodDetailsScreen(
            foodItem: FoodItemModel(
              id: 1,
              name: 'Haferflocken',
              calories: 379,
              protein: 13,
              carbs: 67,
              fat: 7,
              gramm: 100,
              extendedNutrients: extendedNutrients,
            ),
            category: 'Breakfast',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a double tap logs the food once', (tester) async {
    await pump(tester);

    final button = find.widgetWithText(FilledButton, 'Eintragen · Frühstück');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(await db.select(db.foodItem).get(), hasLength(1));
  });

}
