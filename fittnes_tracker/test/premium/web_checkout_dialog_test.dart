import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The step before RevenueCat's hosted checkout, where Pro is sold on the web.
/// ForgeForm is the seller there, so the seller and the terms and withdrawal
/// links have to be in front of the order (§312j BGB, Art. 246a EGBGB): a build
/// that drops them fails here. docs/web-pro-billing.md.
void main() {
  Future<void> open(WidgetTester tester, Locale locale) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => showWebCheckout(
                      context,
                      Uri.parse('https://pay.rev.cat/token/user-id'),
                    ),
                child: const Text('open'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'names the seller and links the terms and the withdrawal notice',
    (tester) async {
      await open(tester, const Locale('en'));

      expect(find.text('Get ForgeForm Pro'), findsOneWidget);
      expect(
        find.text(
          'Sold by ForgeForm. RevenueCat and Stripe handle the payment.',
        ),
        findsOneWidget,
      );
      expect(find.text('Terms'), findsOneWidget);
      expect(find.text('Right of withdrawal'), findsOneWidget);
      expect(find.text('Continue to checkout'), findsOneWidget);
    },
  );

  testWidgets('says the same in German', (tester) async {
    await open(tester, const Locale('de'));

    expect(find.text('ForgeForm Pro holen'), findsOneWidget);
    expect(
      find.text(
        'Verkauf durch ForgeForm. Die Zahlung wickeln RevenueCat und Stripe ab.',
      ),
      findsOneWidget,
    );
    expect(find.text('Weiter zur Kasse'), findsOneWidget);
  });
}
