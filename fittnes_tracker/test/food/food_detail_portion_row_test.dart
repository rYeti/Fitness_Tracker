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
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';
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

  final unitPicker = find.byWidgetPredicate(
    (w) => w is DropdownButtonFormField,
  );

  Finder decoratorOf(Finder field) => find
      .descendant(of: field, matching: find.byType(InputDecorator))
      .first;

  testWidgets('the amount field and the unit picker are one row of equal boxes',
      (tester) async {
    await pump(tester);

    final amount = decoratorOf(find.byType(TextField));
    final unit = decoratorOf(unitPicker);

    expect(tester.getTopLeft(amount).dy, tester.getTopLeft(unit).dy);
    expect(tester.getSize(amount).height, tester.getSize(unit).height);
    // Short labels, both floating on the border: the unit lives in the picker,
    // so the field no longer says "Menge in Gramm" beside a picker that said
    // it again.
    expect(find.text('Menge'), findsOneWidget);
    expect(find.text('Einheit'), findsOneWidget);
    expect(find.text('Gramm (g)'), findsOneWidget);
  });

  Future<void> leaveField(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  const minError = 'Die Menge muss mindestens 1 g betragen';

  testWidgets('clearing the field to retype is not an error until it is left',
      (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    // Mid-entry: no message, but nothing invalid can be added either.
    expect(find.text(minError), findsNothing);
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);

    await leaveField(tester);
    expect(find.text(minError), findsOneWidget);
  });

  testWidgets('an amount error spans the row and leaves the boxes in line',
      (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '');
    await leaveField(tester);

    const error = minError;
    expect(find.text(error), findsOneWidget);
    // Wider than the field: it is no longer the field's `errorText`, which
    // had two fifths of the row to fit in and was cut to "Die Menge …".
    expect(
      tester.getSize(find.text(error)).width,
      greaterThan(tester.getSize(find.byType(TextField)).width),
    );
    expect(
      tester.getTopLeft(decoratorOf(find.byType(TextField))).dy,
      tester.getTopLeft(
        decoratorOf(unitPicker),
      ).dy,
    );
  });

  testWidgets('nutrients read in German, with the unit said once',
      (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '20');
    await tester.pumpAndSettle();

    // 20 g of 379 kcal / 13 g protein per 100 g.
    expect(find.text('76 kcal'), findsOneWidget);
    expect(find.text('2,6 g'), findsOneWidget);
    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('Protein (g)'), findsNothing);
  });

  testWidgets('nothing reads "0.0"', (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    expect(find.text('0 kcal'), findsOneWidget);
    // Three macros and the card's own "0 g" caption.
    expect(find.text('0 g'), findsNWidgets(4));
  });

  testWidgets('the values sit under the amount that drives them', (
    tester,
  ) async {
    await pump(tester);

    await tester.enterText(find.byType(TextField), '20');
    await tester.pumpAndSettle();

    // Above it, they scrolled away under the keyboard while it was typed.
    expect(
      tester.getTopLeft(find.text('Nährwertinformationen')).dy,
      greaterThan(tester.getTopLeft(find.text('Portionsgröße')).dy),
    );
    expect(find.text('20 g'), findsOneWidget);
  });

  testWidgets('the add button is on screen without scrolling, naming the meal',
      (tester) async {
    // A short phone, so the content is taller than the screen.
    await pump(
      tester,
      height: 560,
      extendedNutrients: const ExtendedNutrients(fiber: 10, sugar: 1),
    );

    final button = find.widgetWithText(FilledButton, 'Eintragen · Frühstück');
    expect(button, findsOneWidget);
    expect(tester.getRect(button).bottom, lessThanOrEqualTo(560));
  });

  testWidgets('a double tap logs the food once', (tester) async {
    await pump(tester);

    final button = find.widgetWithText(FilledButton, 'Eintragen · Frühstück');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(await db.select(db.foodItem).get(), hasLength(1));
  });

  testWidgets('the Premium chip is the shared status badge', (tester) async {
    await pump(
      tester,
      extendedNutrients: const ExtendedNutrients(fiber: 10),
    );

    // An amber fill under default-coloured text measured under 2:1;
    // StatusBadge's pair is measured in contrast_test.dart.
    expect(
      find.widgetWithText(StatusBadge, 'Premium'),
      findsOneWidget,
    );
  });
}
