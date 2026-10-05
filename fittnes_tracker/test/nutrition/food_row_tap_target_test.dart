import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';

/// The Food tab's per-food edit and delete buttons measured 48x40 in a
/// browser at phone width, while every other icon button measured 44x44.
///
/// The buttons were themed correctly. The room they had was not: a dense
/// [ListTile] caps its trailing slot at 48px tall plus its density
/// adjustment, and the density defaults to `adaptivePlatformDensity` —
/// compact on web and desktop, -8. So the slot was 40px, and the button was
/// squeezed into it. `listTileTheme` now sets standard density.
///
/// Two details make this test mean anything:
/// - the theme is built *after* the platform override. `ThemeData` reads the
///   platform when it is constructed, and tests run as Android — so a theme
///   built in `setUp` is standard-density and the defect cannot appear.
///   The first version of this test did exactly that and passed without the
///   fix.
/// - the row is the screen's own shape (dense, two-line, zero padding,
///   trailing Row of two IconButtons) rather than the whole screen, which
///   needs a database, a repository and a dashboard to mount.
///
/// docs/test-phone-findings-2026-10.md §4.
void main() {
  Widget row(ThemeData theme) => MaterialApp(
    theme: theme,
    home: Scaffold(
      body: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: const Text('Greek yoghurt'),
        subtitle: const Text('146 kcal · Protein: 10g · Carbs: 5g · Fat: 4g'),
        onTap: () {},
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, size: 18),
              tooltip: 'Edit',
              onPressed: () {},
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
              onPressed: () {},
            ),
          ],
        ),
      ),
    ),
  );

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
          debugDefaultTargetPlatformOverride = platform;
          try {
            final themes = ThemeProvider(
              AppDatabase.test(NativeDatabase.memory()),
            );
            await tester.pumpWidget(
              row(dark ? themes.darkTheme : themes.lightTheme),
            );

            for (final tooltip in ['Edit', 'Delete']) {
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
}
