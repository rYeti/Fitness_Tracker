import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_add_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The custom-food dialog checked only that each value parsed. A 250-character
/// name or 30,000 kcal was saved as typed, and then quietly cut or clamped by
/// the request body on its way to the server — the diary and the server
/// disagreeing, with nothing on screen to say so. Screens refuse what the API
/// would refuse, out loud (docs/mobile-data-usage.md).
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// Bounded pumps: the recent list shows a spinner until its stream emits,
  /// which `pumpAndSettle` would wait on for its whole timeout.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> openDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(
            value: AccessProvider.withState(isPremium: true),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FoodAddScreen(category: 'Breakfast'),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);
  }

  /// Unmount first, then let the timers both screens leave behind run out —
  /// see `recent_food_micronutrients_test.dart`'s `disposeTree`.
  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> fill(
    WidgetTester tester, {
    required String name,
    String calories = '250',
    String protein = '10',
    String carbs = '30',
    String fat = '8',
  }) async {
    Future<void> type(String label, String text) => tester.enterText(
      find.widgetWithText(TextFormField, label),
      text,
    );
    await type('Food Name', name);
    await type('Calories', calories);
    await type('Protein (g)', protein);
    await type('Carbs (g)', carbs);
    await type('Fat (g)', fat);
    await tester.tap(find.widgetWithText(FilledButton, 'Add to log'));
    await settle(tester);
  }

  testWidgets('a name longer than the API takes is refused, and says so', (
    tester,
  ) async {
    await openDialog(tester);

    await fill(tester, name: 'x' * 201);

    expect(find.text('At most 200 characters'), findsOneWidget);
    expect(await db.foodItemDao.getAllFoodItems(), isEmpty);
    await disposeTree(tester);
  });

  testWidgets('more calories than one entry holds are refused, and say so', (
    tester,
  ) async {
    await openDialog(tester);

    await fill(tester, name: 'Pemmican', calories: '30000');

    expect(find.text('Must be at most 20000'), findsOneWidget);
    expect(await db.foodItemDao.getAllFoodItems(), isEmpty);
    await disposeTree(tester);
  });

  testWidgets('more of a macro than one entry holds is refused, and says so', (
    tester,
  ) async {
    await openDialog(tester);

    await fill(tester, name: 'Pemmican', fat: '5001');

    expect(find.text('Must be at most 5000'), findsOneWidget);
    expect(await db.foodItemDao.getAllFoodItems(), isEmpty);
    await disposeTree(tester);
  });

  testWidgets('a food at every limit is saved as typed', (tester) async {
    await openDialog(tester);

    await fill(
      tester,
      name: 'y' * 200,
      calories: '20000',
      protein: '5000',
      carbs: '5000',
      fat: '5000',
    );

    final saved = await db.foodItemDao.getAllFoodItems();
    expect(saved, hasLength(1));
    expect(saved.single.name, 'y' * 200);
    expect(saved.single.calories, 20000);
    await disposeTree(tester);
  });
}
