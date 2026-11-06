import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

/// Where the legal texts live: pages on the website, so a wording change never
/// needs a release. The imprint and the privacy policy must be reachable
/// without signing in (§5 DDG, Art. 13 GDPR); see
/// docs/legal-compliance-eu-de.md §5, §6, §19 and §20.
///
/// German pages for an app shown in German, the English pages for every other
/// language. The app's language follows the browser or phone unless the user
/// picked one, so the texts are in the language the user is reading.
abstract final class LegalLinks {
  static const _site = 'https://forgeform.de';

  static bool _german(Locale locale) => locale.languageCode == 'de';

  static Uri imprint(Locale locale) =>
      Uri.parse(_german(locale) ? '$_site/de/impressum' : '$_site/impressum');
  static Uri privacy(Locale locale) => Uri.parse(
    _german(locale) ? '$_site/de/datenschutz' : '$_site/privacy-policy',
  );
  static Uri terms(Locale locale) =>
      Uri.parse(_german(locale) ? '$_site/de/agb' : '$_site/terms');
  static Uri withdrawal(Locale locale) => Uri.parse(
    _german(locale) ? '$_site/de/agb#widerruf' : '$_site/terms#withdrawal',
  );

  /// The "Verträge hier kündigen" page (§312k BGB), which needs no sign-in.
  static Uri cancellation(Locale locale) =>
      Uri.parse(_german(locale) ? '$_site/de/kuendigen' : '$_site/cancel');
}

/// The row of legal links shown on every screen a visitor meets before or
/// while handing over data: welcome, login, registration, settings, paywall.
/// [sale] adds the terms, the withdrawal notice and the cancellation page,
/// which only a screen that sells something needs.
class LegalLinksRow extends StatelessWidget {
  const LegalLinksRow({super.key, this.sale = false});

  final bool sale;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final links = [
      if (sale) (l10n.legalTerms, LegalLinks.terms(locale)),
      if (sale) (l10n.legalWithdrawal, LegalLinks.withdrawal(locale)),
      if (sale) (l10n.legalCancel, LegalLinks.cancellation(locale)),
      (l10n.legalPrivacy, LegalLinks.privacy(locale)),
      (l10n.legalImprint, LegalLinks.imprint(locale)),
    ];
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final (label, uri) in links)
          TextButton(
            onPressed:
                () => launchUrl(uri, mode: LaunchMode.externalApplication),
            child: Text(label),
          ),
      ],
    );
  }
}
