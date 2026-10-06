import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/widgets/food_entry_tile.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The Food tab's per-food edit and delete buttons measured 48x40 in a
/// browser at phone width, while every other icon button measured 44x44.
///
/// The buttons were themed correctly. The room they had was not: a dense
/// [ListTile] caps its trailing slot at 48px tall plus its density
/// adjustment, and the density defaults to `adaptivePlatformDensity` —
/// compact on web and desktop, -8. So the slot was 40px, and the button was
/// squeezed into it.
///
/// The first fix set standard density in `listTileTheme`, for every list in
/// the app, to give two rows their 48px. The row now sets it itself
/// ([FoodEntryTile]), and the theme leaves every other list alone.
///
/// Two details make this test mean anything:
/// - the theme is built *after* the platform override. `ThemeData` reads the
///   platform when it is constructed, and tests run as Android — so a theme
///   built in `setUp` is standard-density and the defect cannot appear.
///   The first version of this test did exactly that and passed without the
///   fix.
/// - it mounts the screen's own row. A copy of it, which the second version
///   built, keeps passing when the row it copies changes.
///
/// docs/test-phone-findings-2026-10.md §4,
/// docs/trainee-screens-audit-2026-10.md, "After the review".
void main() {
  const food = FoodItemData(
    id: 1,
    name: 'Greek yoghurt',
    calories: 146,
    protein: 10,
    carbs: 5,
    fat: 4,
    gramm: 100,
    hiddenFromRecent: false,
    syncStatus: 1,
    localRev: 0,
  );

  Widget row(ThemeData theme) => MaterialApp(
    theme: theme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: FoodEntryTile(
        food: food,
        onTap: () {},
        onEdit: () {},
        onDelete: () {},
      ),
    ),
  );

  ThemeProvider themesOn(TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    return ThemeProvider(AppDatabase.test(NativeDatabase.memory()));
  }

  for (final platform in [
    TargetPlatform.linux,
    TargetPlatform.windows,
    TargetPlatform.macOS,
    TargetPlatform.android,
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
        'edit and delete are at least 44x44 on ${platform.name}'
        '${dark ? ' (dark)' : ''}',
        (tester) async {
          try {
            final themes = themesOn(platform);
            await tester.pumpWidget(
              row(dark ? themes.darkTheme : themes.lightTheme),
            );

            for (final tooltip in [
              'Edit Greek yoghurt',
              'Delete Greek yoghurt',
            ]) {
              final button = find.ancestor(
                of: find.byTooltip(tooltip),
                matching: find.byType(IconButton),
              );
              final size = tester.getSize(button);
              expect(size.width, greaterThanOrEqualTo(44), reason: tooltip);
              expect(size.height, greaterThanOrEqualTo(44), reason: tooltip);
            }
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }

  test('the theme leaves every other list at the platform\'s density', () {
    // A list whose rows don't hold 44px buttons stays as dense as the
    // platform makes it: the console's tables on a desktop, for one.
    try {
      final themes = themesOn(TargetPlatform.linux);
      for (final theme in [themes.lightTheme, themes.darkTheme]) {
        expect(theme.listTileTheme.visualDensity, isNull);
        expect(theme.visualDensity, VisualDensity.compact);
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
