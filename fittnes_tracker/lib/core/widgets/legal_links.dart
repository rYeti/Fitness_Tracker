import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

/// Where the legal texts live: pages on the website, so a wording change never
/// needs a release. The imprint and the privacy policy must be reachable
/// without signing in (§5 DDG, Art. 13 GDPR); see
/// docs/legal-compliance-eu-de.md §5, §6 and §19.
abstract final class LegalLinks {
  static final imprint = Uri.parse('https://forgefrom.netlify.app/impressum');
  static final privacy = Uri.parse(
    'https://forgefrom.netlify.app/privacy-policy',
  );
  static final terms = Uri.parse('https://forgefrom.netlify.app/terms');
  static final withdrawal = Uri.parse(
    'https://forgefrom.netlify.app/terms#withdrawal',
  );
}

/// The row of legal links shown on every screen a visitor meets before or
/// while handing over data: welcome, login, registration, settings, paywall.
/// [sale] adds the terms and the withdrawal notice, which only a screen that
/// sells something needs.
class LegalLinksRow extends StatelessWidget {
  const LegalLinksRow({super.key, this.sale = false});

  final bool sale;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final links = [
      if (sale) (l10n.legalTerms, LegalLinks.terms),
      if (sale) (l10n.legalWithdrawal, LegalLinks.withdrawal),
      (l10n.legalPrivacy, LegalLinks.privacy),
      (l10n.legalImprint, LegalLinks.imprint),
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
