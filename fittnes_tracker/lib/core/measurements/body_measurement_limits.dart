import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';

/// Reads a [BodyMeasure] out of a stored entry. Here, not on the enum, so the
/// enum carries no database and the Trainer Console's models can use it.
extension BodyMeasureOfRecord on BodyMeasure {
  /// This measure's value in [r]; null when the entry did not record it.
  double? of(BodyMeasurementRecordData r) => switch (this) {
    BodyMeasure.waist => r.waistCm,
    BodyMeasure.hips => r.hipsCm,
    BodyMeasure.chest => r.chestCm,
    BodyMeasure.upperArm => r.upperArmCm,
    BodyMeasure.thigh => r.thighCm,
    BodyMeasure.bodyFat => r.bodyFatPercent,
  };
}

/// The API's ranges for `POST`/`PUT api/BodyMeasurement`, kept where
/// `docs/mobile-data-usage.md` keeps them for food items: where the request
/// body is built ([requestBody]), and on the screen that takes the values,
/// which refuses out loud ([parse] and [isInRange]).
///
/// Never in the DAO, which also stores what the server sent. And never a
/// silent clamp on the screen: a value the user typed that is moved to the
/// nearest end without a word is a measurement they did not take.
abstract final class BodyMeasurementLimits {
  static const maxNoteLength = 1000;

  /// The body for [r]: every field inside the API's range, a field the entry
  /// does not hold sent as null.
  ///
  /// A value outside the range is moved to the nearest end rather than sent
  /// as is — a refused body would hold the row on the phone for good and
  /// every pull of the table with it. The form is what keeps such a value
  /// from being stored; this is for a row that already holds one. A value
  /// that is not a finite number is dropped, as nothing sensible is nearest.
  static Map<String, dynamic> requestBody(BodyMeasurementRecordData r) => {
    'date': r.date.toIso8601String(),
    for (final measure in BodyMeasure.values)
      measure.wireName: _clamped(measure, measure.of(r)),
    'note': _note(r.note),
  };

  static double? _clamped(BodyMeasure measure, double? value) =>
      value == null || !value.isFinite
          ? null
          : value.clamp(measure.min, measure.max).toDouble();

  static String? _note(String? note) {
    final trimmed = note?.trim() ?? '';
    return trimmed.isEmpty ? null : FoodItemLimits.cut(trimmed, maxNoteLength);
  }

  /// A measurement typed with a decimal point or comma ("84,5"): null for
  /// nothing, text or a number that is not finite. Not a range check —
  /// [isInRange] is, so the form can say which of the two went wrong.
  static double? parse(String? text) {
    final trimmed = (text ?? '').trim();
    if (trimmed.isEmpty) return null;
    final parsed = double.tryParse(trimmed.replaceAll(',', '.'));
    return parsed == null || !parsed.isFinite ? null : parsed;
  }

  /// Whether [value] is a value the API takes for [measure].
  static bool isInRange(BodyMeasure measure, double value) =>
      value >= measure.min && value <= measure.max;
}
