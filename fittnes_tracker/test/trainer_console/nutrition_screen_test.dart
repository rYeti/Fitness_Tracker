import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/nutrition_screen.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final activeClient = ActiveClientProvider(repository: repository);
  await activeClient.loadClients();

  await tester.pumpWidget(
    ChangeNotifierProvider<ActiveClientProvider>.value(
      value: activeClient,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NutritionScreen(repository: repository),
      ),
    ),
  );
}

void main() {

  testWidgets('the app\'s own "Snacks" spelling is labelled and ordered', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(
          meals: const [
            LoggedMeal(
              mealId: 'm2',
              category: 'dinner',
              foodNames: ['Salmon'],
              calories: 720,
              macros: MacroTotals(protein: 50, carbs: 60, fat: 25),
            ),
            // What the tracker actually writes — not the "snack" the API's
            // own DTOs document, which is all this screen used to match.
            LoggedMeal(
              mealId: 'm3',
              category: 'Snacks',
              foodNames: ['Almonds'],
              calories: 180,
              macros: MacroTotals(protein: 6, carbs: 6, fat: 15),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Snacks'), findsOneWidget);
    expect(find.byIcon(Icons.cookie_outlined), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Snacks')).dy,
      lessThan(tester.getTopLeft(find.text('Dinner')).dy),
    );
  });

  testWidgets('the day switcher cannot page past today', (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      ),
    );
    await tester.pumpAndSettle();

    // Starts on today, so forward is disabled until the trainer goes back.
    final forward = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right_rounded),
        matching: find.byType(IconButton),
      ),
    );
    expect(forward.onPressed, isNull);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();

    final forwardAfter = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.chevron_right_rounded),
        matching: find.byType(IconButton),
      ),
    );
    expect(forwardAfter.onPressed, isNotNull);
  });

  testWidgets('locked micronutrients shows the upgrade prompt', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(micronutrientsLocked: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tracked nutrients'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
  });

  testWidgets('toggling a pin calls through to the repository', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(
        micronutrientsLocked: false,
        pinnedNutrients: const ['iron'],
        micronutrients: const ExtendedNutrients(iron: 0.0052),
      ),
    );
    await _pump(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Iron'));
    await tester.pumpAndSettle();

    expect(repository.savedNutrientPins, isNotEmpty);
    expect(repository.savedNutrientPins.last.nutrientKeys, isEmpty);
  });
}
