import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/meal_category_label.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_tracking_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/l10n/app_localizations_de.dart';

/// The Food tab, read in German by the Playwright sweep that followed the food
/// detail rework (`docs/food-details-ui.md` §8). Its day summary printed
/// "Samstag, Oktober 3", "0g" and "0.0%", drew the macro numbers in pastel
/// tints that measured 2.0-3.0:1 on white, and the "+" on each meal told a
/// screen reader "Lebensmittel zu Breakfast hinzufügen". Every one of those
/// strings was present, so nothing that only asked whether they were there
/// could fail.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      // The screen reads the signed-in account from Riverpod for its pins.
      ProviderScope(child: MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(
            value: AccessProvider.withState(),
          ),
          ChangeNotifierProvider<UserGoalsProvider>.value(
            value: UserGoalsProvider(db),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FoodTrackingScreen(),
        ),
      )),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the day reads in German order', (tester) async {
    await pump(tester);
    final today = DateFormat.MMMMEEEEd('de').format(DateTime.now());
    expect(find.text(today), findsOneWidget); // "Samstag, 3. Oktober"
  });

  testWidgets('macros carry a unit space and a German decimal comma', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('0 g'), findsNWidgets(3));
    expect(find.text('0g'), findsNothing);
    final percent = NumberFormat.decimalPercentPattern(
      locale: 'de',
      decimalDigits: 1,
    ).format(0);
    expect(find.text(percent), findsNWidgets(3)); // "0,0 %"
  });

  testWidgets('macro numbers are text-coloured, not pastel tints', (
    tester,
  ) async {
    await pump(tester);
    for (final value in tester.widgetList<Text>(find.text('0 g'))) {
      expect(value.style?.color, isNull);
    }
  });

  testWidgets('each "+" names its meal in the reader\'s language', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byTooltip('Lebensmittel zu Frühstück hinzufügen'), findsOneWidget);
    expect(find.byTooltip('Lebensmittel zu Breakfast hinzufügen'), findsNothing);
  });

  test('a stored category key is shown in the user\'s language', () {
    final de = AppLocalizationsDe();
    expect(mealCategoryLabel(de, 'Breakfast'), 'Frühstück');
    expect(mealCategoryLabel(de, 'Snacks'), de.mealSnacks);
    expect(mealCategoryLabel(de, 'Brunch'), 'Brunch');
  });
}
