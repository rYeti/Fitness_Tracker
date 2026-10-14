import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/auth/presentation/view/health_consent_gate.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Art. 9(2)(a) GDPR: health data is processed only on explicit consent. New
/// accounts give it at registration; this gate is how an older account gives it,
/// once. Nothing about it fails to compile or crashes when wrong, so it is pinned.
void main() {
  const childKey = Key('app');

  Future<AccessProvider> pump(
    WidgetTester tester, {
    required AccessProvider access,
    Future<bool> Function()? record,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: ChangeNotifierProvider<AccessProvider>.value(
          value: access,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: HealthConsentGate(
              record: record,
              child: const SizedBox(key: childKey),
            ),
          ),
        ),
      ),
    );
    return access;
  }

  testWidgets('an account that has consented goes straight through',
      (tester) async {
    await pump(tester, access: AccessProvider.withState());

    expect(find.byKey(childKey), findsOneWidget);
    expect(find.text('Agree and continue'), findsNothing);
  });

  testWidgets('does not ask before the server has answered', (tester) async {
    // The flag arrives with the role; asking from a default would flash the
    // question at everyone on every start.
    await pump(
      tester,
      access: AccessProvider.withState(
        roleResolved: false,
        healthConsentRequired: true,
      ),
    );

    expect(find.byKey(childKey), findsOneWidget);
  });

  testWidgets('asks an account the server says never agreed, and holds the app back',
      (tester) async {
    await pump(
      tester,
      access: AccessProvider.withState(healthConsentRequired: true),
    );

    expect(find.byKey(childKey), findsNothing);
    expect(find.text('Agree and continue'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  testWidgets('cannot continue without ticking, and then lets the app in',
      (tester) async {
    var recorded = 0;
    await pump(
      tester,
      access: AccessProvider.withState(healthConsentRequired: true),
      record: () async {
        recorded++;
        return true;
      },
    );

    final button = find.widgetWithText(FilledButton, 'Agree and continue');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(recorded, 1);
    expect(find.byKey(childKey), findsOneWidget);
  });

  testWidgets('a consent that could not be saved keeps the question up and says so',
      (tester) async {
    await pump(
      tester,
      access: AccessProvider.withState(healthConsentRequired: true),
      record: () async => false,
    );

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Agree and continue'));
    await tester.pumpAndSettle();

    expect(find.byKey(childKey), findsNothing);
    expect(
      find.text("Couldn't save your consent. Check your connection and try again."),
      findsOneWidget,
    );
  });

  testWidgets('fits a 360 px phone in German without overflowing', (tester) async {
    // docs/text-wrap-check.md: a new label is checked at 360 px in both languages.
    // An overflow throws in a widget test, so pumping is the assertion.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HealthConsentScreen(onAgree: () async => true, onSignOut: () async {}),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Zustimmen und weiter'), findsOneWidget);
  });

  test('the status answer carries the question and the relationship to leave', () {
    final access = AccessProvider.withState();
    access.applyStatusPayload({
      'isTrainerClient': true,
      'trainerId': 't1',
      'trainerName': 'Nina Brandt',
      'relationshipId': 'r1',
      'healthConsentRequired': true,
    });

    expect(access.healthConsentRequired, isTrue);
    expect(access.relationshipId, 'r1');

    access.healthConsentGiven();
    expect(access.healthConsentRequired, isFalse);

    // An older API sends neither; that must read as "nothing to ask".
    access.applyStatusPayload({'isTrainerClient': false});
    expect(access.healthConsentRequired, isFalse);
    expect(access.relationshipId, isNull);
  });
}
