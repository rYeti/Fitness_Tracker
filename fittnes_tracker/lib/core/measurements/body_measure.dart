/// The six things a body-measurement entry can hold, with the API's range for
/// each (`BodyMeasurementRequestDto`).
///
/// One list for the entry form, the chart's picker, the CSV and the request
/// body, so a measure added later is added once and the places that would
/// otherwise each carry their own `switch` cannot disagree about it.
enum BodyMeasure {
  waist(min: 20, max: 300, percent: false),
  hips(min: 20, max: 300, percent: false),
  chest(min: 20, max: 300, percent: false),
  upperArm(min: 5, max: 100, percent: false),
  thigh(min: 10, max: 200, percent: false),
  bodyFat(min: 1, max: 75, percent: true);

  const BodyMeasure({
    required this.min,
    required this.max,
    required this.percent,
  });

  /// The API's inclusive range, in centimetres, or percent for [bodyFat].
  final int min;
  final int max;

  /// Whether the value is a percentage rather than centimetres.
  final bool percent;

  /// The key the API and the Trainer Console use for this measure.
  String get wireName => switch (this) {
    waist => 'waistCm',
    hips => 'hipsCm',
    chest => 'chestCm',
    upperArm => 'upperArmCm',
    thigh => 'thighCm',
    bodyFat => 'bodyFatPercent',
  };
}
