import 'package:ForgeForm/core/providers/locale_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// The date picker follows the device's region, not just its language
/// (#246): an en-GB phone types day-first dates and starts weeks on Monday.
void main() {
  Future<MaterialLocalizations> pumpApp(
    WidgetTester tester, {
    required List<Locale> device,
    Locale? chosen,
  }) async {
    tester.platformDispatcher.localesTestValue = device;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    late MaterialLocalizations material;
    await tester.pumpWidget(
      MaterialApp(
        locale: chosen,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('de')],
        localeListResolutionCallback: resolveAppLocale,
        home: Builder(
          builder: (context) {
            material = MaterialLocalizations.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    return material;
  }

  testWidgets('an en-GB phone types dates day-first, weeks from Monday', (
    tester,
  ) async {
    final material = await pumpApp(tester, device: [const Locale('en', 'GB')]);

    expect(material.parseCompactDate('14/03/1957'), DateTime(1957, 3, 14));
    expect(material.firstDayOfWeekIndex, 1);
  });

  testWidgets('English chosen in Settings keeps the device region', (
    tester,
  ) async {
    final material = await pumpApp(
      tester,
      device: [const Locale('de', 'DE'), const Locale('en', 'GB')],
      chosen: const Locale('en'),
    );

    expect(material.parseCompactDate('14/03/1957'), DateTime(1957, 3, 14));
  });
}
