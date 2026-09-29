import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:ForgeForm/feature/premium/paywall_screen.dart';
import 'package:ForgeForm/l10n/app_localizations_de.dart';
import 'package:ForgeForm/l10n/app_localizations_en.dart';

Package _package(PackageType type, {String title = 'Store title'}) => Package(
  type.name,
  type,
  StoreProduct('sku', '', title, 4.79, '€4.79', 'EUR'),
  PresentedOfferingContext('default', null, null),
);

void main() {
  test('plan names follow the app language', () {
    final annual = _package(PackageType.annual);
    final monthly = _package(PackageType.monthly);
    expect(paywallPlanLabel(AppLocalizationsEn(), annual), 'Annual');
    expect(paywallPlanLabel(AppLocalizationsEn(), monthly), 'Monthly');
    expect(paywallPlanLabel(AppLocalizationsDe(), annual), 'Jährlich');
    expect(paywallPlanLabel(AppLocalizationsDe(), monthly), 'Monatlich');
  });

  test('a custom package shows the store title', () {
    expect(
      paywallPlanLabel(AppLocalizationsDe(), _package(PackageType.custom, title: 'Sommer-Abo')),
      'Sommer-Abo',
    );
  });
}
