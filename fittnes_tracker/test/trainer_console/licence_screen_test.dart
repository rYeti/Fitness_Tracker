import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/licence_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/seat_meter.dart';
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
    testWidgets('shows a skeleton while loading', (tester) async {
      final gate = Completer<void>();
      await pump(tester, FakeTrainerLicenceRepository(gate: gate));
      await tester.pump();

      expect(find.bySemanticsLabel('Loading your plan'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('shows a retryable error', (tester) async {
      await pump(tester, FakeTrainerLicenceRepository(throwOnLoad: true));
      await tester.pumpAndSettle();

      expect(find.text('Could not load your plan.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('renders the plan once loaded', (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(tier: LicenceTier.pro, seatsUsed: 7, seatLimit: 30),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pro plan'), findsOneWidget);
      expect(find.text('7 of 30 clients'), findsOneWidget);
      expect(find.text('23 seats left'), findsOneWidget);
    });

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

    testWidgets('a tier with no price still shows', (tester) async {
      await pump(tester, FakeTrainerLicenceRepository());
      await tester.pumpAndSettle();

      expect(find.text('Up to 100 clients, Pro included'), findsOneWidget);
      expect(find.textContaining('/ month'), findsNothing);
    });
  });

  group('what the plan includes', () {
    testWidgets('a paid plan says Pro is covered', (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(current: licence(tier: LicenceTier.solo)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Pro included for you and every client'),
        findsOneWidget,
      );
    });

    testWidgets('the free plan says Pro is not covered', (tester) async {
      // The free tier is deliberately not a Pro dispenser; the screen has to
      // say so plainly or the upgrade makes no sense.
      await pump(tester, FakeTrainerLicenceRepository(current: freeLicence()));
      await tester.pumpAndSettle();

      expect(find.text('Free plan'), findsOneWidget);
      expect(
        find.text('Pro not included — upgrade to cover your clients'),
        findsOneWidget,
      );
    });

    testWidgets('a paid plan says demo videos are covered', (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(current: licence(tier: LicenceTier.solo)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Demo videos included'), findsOneWidget);
    });

    testWidgets('the free plan says they are not, where an upgrade is weighed',
        (tester) async {
      // A feature that is invisible on Free and unmentioned here has no path
      // back to itself.
      await pump(tester, FakeTrainerLicenceRepository(current: freeLicence()));
      await tester.pumpAndSettle();

      expect(
        find.text('Demo videos not included — upgrade to attach your own'),
        findsOneWidget,
      );
    });

    testWidgets('a lapsed paid plan is not covered either', (tester) async {
      // Same rule as Pro: paid *and* current.
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(
            tier: LicenceTier.pro,
            status: LicenceStatus.canceled,
            isEntitled: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Demo videos not included — upgrade to attach your own'),
        findsOneWidget,
      );
    });

    testWidgets('in German it reads in German', (tester) async {
      final provider = TrainerLicenceProvider(
        repository: FakeTrainerLicenceRepository(
          current: licence(tier: LicenceTier.solo),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LicenceScreen(provider: provider),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Demo-Videos enthalten'), findsOneWidget);
    });

    testWidgets('hides Manage billing when there is nothing to manage',
        (tester) async {
      await pump(tester, FakeTrainerLicenceRepository(current: freeLicence()));
      await tester.pumpAndSettle();

      expect(find.text('Manage billing'), findsNothing);
    });

    testWidgets('offers Manage billing once a subscription exists',
        (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(current: licence(tier: LicenceTier.pro)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Manage billing'), findsOneWidget);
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

    testWidgets('stays quiet on a healthy plan with room', (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(
          current: licence(seatsUsed: 2, seatLimit: 10),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('lapsed'), findsNothing);
      expect(find.text('Upgrade'), findsNothing);
    });
  });

  group('changing plan', () {
    testWidgets('lists the purchasable tiers and marks the current one',
        (tester) async {
      await pump(
        tester,
        FakeTrainerLicenceRepository(current: licence(tier: LicenceTier.solo)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Up to 10 clients, Pro included'), findsOneWidget);
      expect(find.text('Up to 30 clients, Pro included'), findsOneWidget);
      expect(find.text('Up to 100 clients, Pro included'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
    });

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

  testWidgets('an over-limit meter shows no seats left, never a negative count',
      (tester) async {
    await pump(
      tester,
      FakeTrainerLicenceRepository(
        current: licence(seatsUsed: 15, seatLimit: 10),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SeatMeter), findsOneWidget);
    expect(find.text('15 of 10 clients'), findsOneWidget);
    // "-5 seats left" would be the bug.
    expect(find.textContaining('seats left'), findsNothing);
    expect(find.textContaining("can't add more"), findsWidgets);
  });
}
