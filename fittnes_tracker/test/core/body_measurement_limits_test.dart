import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/body_measurement_limits.dart';
import 'package:flutter_test/flutter_test.dart';

BodyMeasurementRecordData _record({
  double? waist,
  double? hips,
  double? chest,
  double? upperArm,
  double? thigh,
  double? bodyFat,
  String? note,
}) => BodyMeasurementRecordData(
  id: 1,
  date: DateTime(2026, 3, 2),
  waistCm: waist,
  hipsCm: hips,
  chestCm: chest,
  upperArmCm: upperArm,
  thighCm: thigh,
  bodyFatPercent: bodyFat,
  note: note,
  syncStatus: 0,
  localRev: 0,
  serverId: 'x',
);

/// The ranges are the API's (`BodyMeasurementRequestDto`), kept where the
/// request body is built (`docs/mobile-data-usage.md`). The server has a test
/// for each of its ends; this is the copy of them on the phone.
void main() {
  group('requestBody', () {
    test('sends a measure the entry does not hold as null, not zero', () {
      final body = BodyMeasurementLimits.requestBody(_record(waist: 84.5));

      expect(body['waistCm'], 84.5);
      for (final key in ['hipsCm', 'chestCm', 'upperArmCm', 'thighCm']) {
        expect(body.containsKey(key), isTrue, reason: key);
        expect(body[key], isNull, reason: key);
      }
      expect(body['bodyFatPercent'], isNull);
    });

    test('moves a value outside the API\'s range to the nearest end', () {
      final body = BodyMeasurementLimits.requestBody(
        _record(waist: 3, hips: 999, upperArm: 1, thigh: 500, bodyFat: 90),
      );

      expect(body['waistCm'], 20);
      expect(body['hipsCm'], 300);
      expect(body['upperArmCm'], 5);
      expect(body['thighCm'], 200);
      expect(body['bodyFatPercent'], 75);
    });

    test('drops a value that is not a finite number', () {
      final body = BodyMeasurementLimits.requestBody(
        _record(waist: double.nan, hips: double.infinity),
      );

      expect(body['waistCm'], isNull);
      expect(body['hipsCm'], isNull);
    });

    test('trims a note, sends a blank one as null and cuts a long one', () {
      expect(
        BodyMeasurementLimits.requestBody(_record(note: '  ')) ['note'],
        isNull,
      );
      expect(
        BodyMeasurementLimits.requestBody(_record(note: ' morning '))['note'],
        'morning',
      );
      expect(
        (BodyMeasurementLimits.requestBody(_record(note: 'x' * 2000))['note']
                as String)
            .length,
        1000,
      );
    });

    test('names every measure by the key the API uses', () {
      final body = BodyMeasurementLimits.requestBody(_record());

      expect(
        body.keys,
        containsAll(BodyMeasure.values.map((m) => m.wireName)),
      );
      expect(body.keys, containsAll(['date', 'note']));
    });
  });

  group('parse', () {
    test('reads a decimal point or a decimal comma', () {
      expect(BodyMeasurementLimits.parse('84.5'), 84.5);
      expect(BodyMeasurementLimits.parse(' 84,5 '), 84.5);
    });

    test('is null for nothing, text or a number that is not finite', () {
      expect(BodyMeasurementLimits.parse(null), isNull);
      expect(BodyMeasurementLimits.parse(''), isNull);
      expect(BodyMeasurementLimits.parse('abc'), isNull);
      expect(BodyMeasurementLimits.parse('NaN'), isNull);
      expect(BodyMeasurementLimits.parse('Infinity'), isNull);
    });
  });

  test('isInRange is inclusive at both ends of each measure\'s range', () {
    for (final m in BodyMeasure.values) {
      expect(BodyMeasurementLimits.isInRange(m, m.min.toDouble()), isTrue);
      expect(BodyMeasurementLimits.isInRange(m, m.max.toDouble()), isTrue);
      expect(BodyMeasurementLimits.isInRange(m, m.min - 0.1), isFalse);
      expect(BodyMeasurementLimits.isInRange(m, m.max + 0.1), isFalse);
    }
  });
}
