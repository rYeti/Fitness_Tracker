import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// Client Detail's body-measurements card: every state it can be in, and the
/// rule behind the locked one — the server leaves the values out, so the model
/// has nothing to show and the card says why, in words.
void main() {
  Map<String, dynamic> entry(
    String date, {
    num? waist,
    num? hips,
    num? bodyFat,
    String? note,
  }) => {
    'id': 'e-$date',
    'date': '${date}T00:00:00Z',
    'waistCm': waist,
    'hipsCm': hips,
    'chestCm': null,
    'upperArmCm': null,
    'thighCm': null,
    'bodyFatPercent': bodyFat,
    'note': note,
  };

  ClientMeasurements model(List<Map<String, dynamic>> entries) =>
      ClientMeasurements.fromJson({'locked': false, 'entries': entries});

  group('the model', () {
    test('keeps a measure the client did not record out of the values, '
        'never as zero', () {
      final m = model([entry('2026-03-01', waist: 90)]);

      expect(m.entries.single.values.keys, [BodyMeasure.waist]);
      expect(m.latest(BodyMeasure.hips), isNull);
    });

    test('is oldest first whatever order it arrives in', () {
      final m = model([
        entry('2026-04-01', waist: 87.5),
        entry('2026-03-01', waist: 90),
      ]);

      expect(m.entries.map((e) => e.values[BodyMeasure.waist]), [90, 87.5]);
      expect(m.latest(BodyMeasure.waist), 87.5);
      expect(m.change(BodyMeasure.waist), -2.5);
    });

    test('a single reading has no change', () {
      expect(
        model([entry('2026-03-01', waist: 90)]).change(BodyMeasure.waist),
        isNull,
      );
    });

    test('a locked answer is locked with nothing in it, even if values were '
        'sent anyway', () {
      final m = ClientMeasurements.fromJson({
        'locked': true,
        'entries': [entry('2026-03-01', waist: 90)],
      });

      expect(m.locked, isTrue);
      expect(m.entries, isEmpty);
    });
  });

  group('the provider', () {
    test('loads the section with the rest, and a failing one costs only '
        'itself', () async {
      final repository = FakeTrainerConsoleRepository(
        nutrition: fakeNutrition(),
        measurements: model([entry('2026-03-01', waist: 90)]),
      )..throwOnMeasurements = true;
      final provider = ClientDetailProvider(
        clientId: 'c1',
        repository: repository,
      );

      await provider.load();

      expect(provider.measurements, isNull);
      expect(provider.measurementsFailed, isTrue);
      expect(provider.workoutSummary, isNotNull, reason: 'the rest loaded');

      repository.throwOnMeasurements = false;
      await provider.load(keepShown: true);

      expect(provider.measurements!.entries, hasLength(1));
      expect(provider.measurementsFailed, isFalse);
      expect(provider.hasAnyData, isTrue);
    });

    test('a failed refresh keeps what was shown', () async {
      final repository = FakeTrainerConsoleRepository(
        nutrition: fakeNutrition(),
        measurements: model([entry('2026-03-01', waist: 90)]),
      );
      final provider = ClientDetailProvider(
        clientId: 'c1',
        repository: repository,
      );
      await provider.load();

      repository.throwOnMeasurements = true;
      await provider.load(keepShown: true);

      expect(provider.measurements!.entries, hasLength(1));
      expect(provider.measurementsFailed, isFalse);
      expect(provider.refreshFailed, isTrue);
    });
  });

  group('the card', () {
    Future<FakeTrainerConsoleRepository> pump(
      WidgetTester tester, {
      required FakeTrainerConsoleRepository repository,
      Size size = const Size(390, 3000),
      String locale = 'en',
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ClientDetailScreen(
            clientId: 'c1',
            clientName: 'Maya Chen',
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('populated: the latest of each measure, its change since the '
        'first entry, and a chart for the chosen one', (tester) async {
      await pump(
        tester,
        repository: FakeTrainerConsoleRepository(
          nutrition: fakeNutrition(),
          measurements: model([
            entry('2026-03-01', waist: 90, hips: 100),
            entry('2026-04-01', waist: 87.5, bodyFat: 21.4),
          ]),
        ),
      );

      expect(find.text('Body measurements'), findsOneWidget);
      expect(find.text('87.5 cm'), findsOneWidget);
      expect(find.text('-2.5'), findsOneWidget);
      expect(find.text('21.4%'), findsOneWidget);
      // Hips once: a value, and no trend.
      expect(find.text('100.0 cm'), findsOneWidget);
      expect(find.text('Chest'), findsNothing, reason: 'never recorded');
      // The chart for the chosen measure; one with a single reading says so.
      expect(find.bySemanticsLabel(RegExp('Waist from')), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Hips'));
      await tester.pumpAndSettle();
      expect(find.text('Add two readings to see a trend.'), findsOneWidget);
    });

    testWidgets('locked: says why, with an icon and words, and shows no '
        'value', (tester) async {
      await pump(
        tester,
        repository: FakeTrainerConsoleRepository(
          nutrition: fakeNutrition(),
          measurements: const ClientMeasurements(locked: true),
        ),
      );

      expect(find.text('Measurements are locked'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(find.textContaining('Premium'), findsOneWidget);
      expect(find.textContaining('cm'), findsNothing);
    });

    testWidgets('empty: a client who has recorded none', (tester) async {
      await pump(tester, repository: FakeTrainerConsoleRepository(nutrition: fakeNutrition()));

      expect(find.text('No measurements yet'), findsOneWidget);
      expect(
        find.text("This client hasn't recorded any measurements yet."),
        findsOneWidget,
      );
    });

    testWidgets('error: its own card with its own retry, the rest of the '
        'picture still up', (tester) async {
      final repository = FakeTrainerConsoleRepository(
        nutrition: fakeNutrition(),
        measurements: model([entry('2026-03-01', waist: 90)]),
      )..throwOnMeasurements = true;
      await pump(tester, repository: repository);

      expect(find.text("Couldn't load measurements"), findsOneWidget);
      // The rest of the client's picture is still up.
      expect(find.text('Not enough weight data'), findsOneWidget);

      repository.throwOnMeasurements = false;
      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't load measurements"), findsNothing);
      expect(find.text('90.0 cm'), findsOneWidget);
    });

    testWidgets('lays out at 360 dp in German', (tester) async {
      await pump(
        tester,
        size: const Size(360, 3000),
        locale: 'de',
        repository: FakeTrainerConsoleRepository(
          nutrition: fakeNutrition(),
          measurements: model([
            entry('2026-03-01', waist: 90, hips: 100, bodyFat: 22.5),
            entry('2026-04-01', waist: 87.5, hips: 98, bodyFat: 21.4),
          ]),
        ),
      );

      expect(find.text('Körpermaße'), findsOneWidget);
      expect(find.text('Taille'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
