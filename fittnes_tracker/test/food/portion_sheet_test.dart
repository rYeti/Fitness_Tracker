import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/widgets/portion_sheet.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The sheet that asks "how many grams?" — for the diary's edit-portion and
/// the recent list's quick-add, which used to be two copies of it. Both
/// accepted any whole number above 0 and wrote the food scaled to it, so an
/// amount too large for one entry was saved as the user typed it and then
/// sent to the server as something else (docs/mobile-data-usage.md). What's
/// pinned here: the sheet only ever closes with an amount a single entry can
/// hold, and says why when it won't.
void main() {
  const oats = FoodItemData(
    id: 1,
    name: 'Rolled oats',
    calories: 379,
    protein: 13,
    carbs: 67,
    fat: 7,
    gramm: 100,
    hiddenFromRecent: false,
    syncStatus: 1,
    localRev: 0,
  );

  late int? returned;
  late bool closed;

  Future<void> open(WidgetTester tester, {FoodItemData food = oats}) async {
    returned = null;
    closed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  returned = await showPortionSheet(
                    context,
                    food: food,
                    title: 'Edit Portion',
                  );
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field() => find.ancestor(
    of: find.text('Portion (g)'),
    matching: find.byType(TextField),
  );

  FilledButton update(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Update'));

  testWidgets('opens at the food\'s own amount and returns what is typed', (
    tester,
  ) async {
    await open(tester);
    expect(tester.widget<TextField>(field()).controller!.text, '100');

    await tester.enterText(field(), '250');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(returned, 250);
  });

  testWidgets('a food saved as 0 g opens at 100 g, as it is read', (
    tester,
  ) async {
    await open(tester, food: oats.copyWith(gramm: 0));

    expect(tester.widget<TextField>(field()).controller!.text, '100');
  });

  testWidgets('refuses 0 g, and says so', (tester) async {
    await open(tester);

    await tester.enterText(field(), '0');
    await tester.pumpAndSettle();

    expect(find.text('Amount must be at least 1 g'), findsOneWidget);
    expect(update(tester).onPressed, isNull);
    expect(closed, isFalse);
  });

  testWidgets('refuses more than one entry can hold, and says so', (
    tester,
  ) async {
    await open(tester);

    // 6000 g of oats is 22,740 kcal; one entry holds 20,000.
    await tester.enterText(field(), '6000');
    await tester.pumpAndSettle();

    expect(
      find.text('Too much for one entry — log it as two'),
      findsOneWidget,
    );
    expect(update(tester).onPressed, isNull);
  });

  testWidgets('cancel closes it with nothing', (tester) async {
    await open(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(returned, isNull);
  });

  // A modal sheet's bottom edge is the content's to keep clear: the buttons
  // used to sit under the system navigation bar. Visible only with a bottom
  // inset, which tests otherwise don't have (docs/app-chrome-and-insets.md).
  testWidgets('keeps its buttons above the navigation bar', (tester) async {
    const bottomInset = 48.0;
    const height = 800.0;
    tester.view.physicalSize = const Size(400, height);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(bottom: bottomInset);
    addTearDown(tester.view.reset);

    await open(tester);

    expect(
      tester.getBottomLeft(find.widgetWithText(FilledButton, 'Update')).dy,
      lessThanOrEqualTo(height - bottomInset),
    );
  });
}
