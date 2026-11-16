import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/trainer_dashboard_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';
import 'licence_fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1000),
  ValueChanged<TrainerRosterEntry>? onClientSelected,
  // The Dashboard reads a licence for its seat chip and invite action. Always
  // injected, or the widget would build a real repository and hit the network.
  TrainerLicence? plan,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  // The roster lives in the shared client-switcher state, which the console shell owns —
  // so a Dashboard pumped on its own needs one above it, fed by the same fake.
  final activeClient = ActiveClientProvider(repository: repository);
  unawaited(activeClient.loadClients());
  addTearDown(activeClient.dispose);

  await tester.pumpWidget(
    ChangeNotifierProvider<ActiveClientProvider>.value(
      value: activeClient,
      child: MaterialApp(
        builder: withAccount,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TrainerDashboardScreen(
          repository: repository,
          licenceProvider: TrainerLicenceProvider(
            repository: FakeTrainerLicenceRepository(
              current: plan ?? licence(seatsUsed: 1, seatLimit: 10),
            ),
          ),
          onClientSelected: onClientSelected,
        ),
      ),
    ),
  );
}

void main() {
  group('seats', _seatTests);

  testWidgets('a client with nothing scheduled reads as No data, not 0%', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry(adherence: null)],
        // Non-zero KPI adherence, so a stray "0%" can only have come from the
        // roster card under test rather than the KPI tile above it.
        kpis: const TrainerDashboardKpis(
          activeClientCount: 1,
          avgAdherencePercent: 73,
          sessionsThisWeek: 4,
          alertCount: 0,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No data'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

}

/// Seat affordances on the Dashboard: how full the plan is, and whether a new
/// client can be taken on.
void _seatTests() {

  testWidgets('disables the invite action at the limit, with a reason',
      (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(),
      plan: licence(seatsUsed: 10, seatLimit: 10),
    );
    await tester.pumpAndSettle();

    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Invite'),
    );
    expect(button.onPressed, isNull);
    // Both the header action and the empty-state action carry the reason.
    expect(
      find.byTooltip(
        'All 10 seats are in use. Withdraw an invite or upgrade.',
      ),
      findsWidgets,
    );
  });

  testWidgets('disables the invite action once the licence has lapsed',
      (tester) async {
    await _pump(
      tester,
      FakeTrainerConsoleRepository(),
      plan: licence(
        status: LicenceStatus.canceled,
        graceEndsAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    );
    await tester.pumpAndSettle();

    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Invite'),
    );
    expect(button.onPressed, isNull);
  });

}
