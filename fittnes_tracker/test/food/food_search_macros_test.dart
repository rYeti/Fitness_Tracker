import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/food_add_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Two faults of the food search that compiled, rendered and passed (#251,
/// #252). The search list cut each per-100 g value with `toInt()` while the
/// detail screen and the diary rounded it, so "P 2 g" in the list opened as
/// "3 g"; and the custom-food form checked its fields only on Save, so an
/// error stayed under a field long after it was corrected.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// Bounded pumps: the recent list's spinner never settles.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpFoodAdd(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(
            value: AccessProvider.withState(isPremium: false),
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
  }

  /// Unmount, then let the screen's leftover timers (drift's stream close,
  /// the OpenFoodFacts prewarm's receive timeout) run out.
  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('the list and the detail round a food the same way', (
    tester,
  ) async {
    await db.into(db.verifiedFoodTable).insert(
          VerifiedFoodTableCompanion.insert(
            name: 'Porridge',
            calories: 71,
            protein: 2.6,
            carbs: 13.6,
            fat: 1.4,
          ),
        );
    await pumpFoodAdd(tester);

    await tester.enterText(find.byType(TextField).first, 'porridge');
    await tester.pump(const Duration(milliseconds: 400)); // search debounce
    await settle(tester);

    // Labelled with the amount it is for, rounded, not cut.
    expect(
      find.text('Per 100 g: 71 kcal · P 3 g · C 14 g · F 1 g'),
      findsOneWidget,
    );

    await tester.tap(find.text('Porridge'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // route transition

    // A verified food opens on 100 g, so the same numbers.
    expect(find.text('3 g'), findsOneWidget);
    expect(find.text('14 g'), findsOneWidget);
    expect(find.text('1 g'), findsOneWidget);

    await disposeTree(tester);
  });

  testWidgets('a custom-food error clears once the value is valid', (
    tester,
  ) async {
    await pumpFoodAdd(tester);
    await tester.tap(find.byTooltip('Add a custom food'));
    await settle(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Add to log'));
    await settle(tester);
    expect(find.text('Please enter calories'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Calories'),
      '120',
    );
    await settle(tester);
    expect(find.text('Please enter calories'), findsNothing);

    await disposeTree(tester);
  });
}
