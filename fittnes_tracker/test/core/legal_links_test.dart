import 'package:ForgeForm/core/widgets/legal_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The legal texts open in the language the app is shown in: German pages for
/// German, English for everything else. A screen that sells also links the
/// cancellation page (§312k BGB). docs/legal-compliance-eu-de.md §20.
void main() {
  test('German gets the German pages', () {
    const de = Locale('de');
    expect(
      LegalLinks.imprint(de).toString(),
      'https://forgeform.de/de/impressum',
    );
    expect(
      LegalLinks.privacy(de).toString(),
      'https://forgeform.de/de/datenschutz',
    );
    expect(LegalLinks.terms(de).toString(), 'https://forgeform.de/de/agb');
    expect(LegalLinks.withdrawal(de).fragment, 'widerruf');
    expect(
      LegalLinks.cancellation(de).toString(),
      'https://forgeform.de/de/kuendigen',
    );
  });

  test('every other language gets the English pages', () {
    for (final locale in const [
      Locale('en'),
      Locale('en', 'GB'),
      Locale('fr'),
    ]) {
      expect(
        LegalLinks.imprint(locale).toString(),
        'https://forgeform.de/impressum',
      );
      expect(
        LegalLinks.privacy(locale).toString(),
        'https://forgeform.de/privacy-policy',
      );
      expect(LegalLinks.terms(locale).toString(), 'https://forgeform.de/terms');
      expect(LegalLinks.withdrawal(locale).fragment, 'withdrawal');
      expect(
        LegalLinks.cancellation(locale).toString(),
        'https://forgeform.de/cancel',
      );
    }
  });

}
