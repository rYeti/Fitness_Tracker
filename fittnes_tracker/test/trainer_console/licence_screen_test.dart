import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/licence_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'licence_fakes.dart';

void main() {
  Future<TrainerLicenceProvider> pump(
    WidgetTester tester,
    FakeTrainerLicenceRepository repo,
  ) async {
    final provider = TrainerLicenceProvider(repository: repo);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: LicenceScreen(provider: provider),
      ),
    );
    return provider;
  }

  group('states', () {

    testWidgets('says trainer-only when the account is not a trainer',
        (tester) async {
      // A null licence is the server's "not a trainer account" answer. The
      // screen used to offer a "Set up" button here whose only action was to
      // reload — and reloading is what provisioned a licence, so tapping it
      // silently turned the user into a trainer. There must be no action.
      await pump(tester, FakeTrainerLicenceRepository(notATrainer: true));
      await tester.pumpAndSettle();

      expect(find.text('Trainer access only'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Set up'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('prices', () {
    testWidgets('each paid tier shows its Stripe price with its period',
        (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          prices: {
            LicenceTier.solo: const PlanPrice(
              tier: LicenceTier.solo,
              unitAmount: 1900,
              currency: 'eur',
              interval: 'month',
            ),
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('€19.00 / month'), findsOneWidget);
    });

  });

  group('banners', () {
    testWidgets('warns during grace and names the date', (tester) async {
      // A licence is only in grace while the grace date is still ahead of it,
      // so the date has to be derived from today rather than written down. It
      // used to read `DateTime(2026, 9, 3)`, which was a passing test right up
      // to 3 Sep 2026 and a failing one from midnight that day: the fake reads
      // an elapsed grace date as unentitled, so the screen rendered the lapsed
      // banner and the grace banner this test is about was never built.
      final graceEnds = DateTime.now().add(const Duration(days: 30));

      // Built by hand, day-then-month, rather than with `DateFormat` — the
      // thing being pinned is that the banner says "3 Sep" and not "Sep 3",
      // and formatting the expectation the same way the widget does would
      // assert nothing at all.
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      final expectedDate = '${graceEnds.day} ${months[graceEnds.month - 1]}';

      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(
            status: LicenceStatus.pastDue,
            graceEndsAt: graceEnds,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Not `textContaining('Payment failed')`: the past-due *status chip*
      // reads "Payment failed" too, so that finder passes with no banner on
      // screen at all — which is why the real failure above showed up only on
      // the date assertion. This wording is the banner's alone.
      expect(find.textContaining('keeps working until'), findsOneWidget);
      expect(find.textContaining(expectedDate), findsOneWidget);
      expect(find.text('Fix payment'), findsOneWidget);
    });

    testWidgets('says the console is read-only once grace has elapsed',
        (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(
            status: LicenceStatus.canceled,
            graceEndsAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Your licence has lapsed'), findsOneWidget);
      expect(find.text('Renew'), findsOneWidget);
    });

    testWidgets('explains being over the limit without threatening removal',
        (tester) async {
      // The rule is "block new invites, never revoke". The copy has to make
      // that explicit or a trainer will assume clients are about to be cut.
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(tier: LicenceTier.free, seatsUsed: 12, seatLimit: 3),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Nobody is removed'), findsOneWidget);
      expect(find.text('12 of 3 clients'), findsOneWidget);
    });

  });

  group('changing plan', () {

    testWidgets('starts checkout for the chosen tier', (tester) async {
      final repo = FakeTrainerLicenceRepository(
        current: licence(tier: LicenceTier.solo),
      );
      await pump(tester, repo);
      await tester.pumpAndSettle();

      final proRow = find.text('Up to 30 clients, Pro included');
      await tester.ensureVisible(proRow);
      await tester.pumpAndSettle();
      await tester.tap(proRow);
      await tester.pumpAndSettle();

      expect(repo.checkoutTiers, [LicenceTier.pro]);
    });
  });

}
