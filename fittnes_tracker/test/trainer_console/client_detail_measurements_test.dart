import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';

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

}
