import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/widgets/personal_best_card.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A personal best read "102.5 kg × 5 reps" to a German lifter, on screen and
/// to TalkBack: `toStringAsFixed` and a literal "reps".
/// docs/trainee-screens-audit-2026-10.md.
void main() {
  Future<void> pump(WidgetTester tester, Locale locale) => tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
        body: PersonalBestCard(
          best: (weight: 102.5, reps: 5),
          label: 'PB',
          icon: Icons.emoji_events,
          foreground: Colors.black,
        ),
      ),
    ),
  );

  testWidgets('German: decimal comma and "Wiederholungen"', (tester) async {
    await pump(tester, const Locale('de'));
    expect(find.text('PB: 102,5 kg × 5 Wiederholungen'), findsOneWidget);
  });

  testWidgets('English: decimal point and "reps"', (tester) async {
    await pump(tester, const Locale('en'));
    expect(find.text('PB: 102.5 kg × 5 reps'), findsOneWidget);
  });
}
