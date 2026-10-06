import 'dart:convert';

/// One day's nutrition targets: calories, and each macro in grams if set.
///
/// The JSON shape is the API's `DayTargetsDto`.
class DayTargets {
  final int calories;
  final int? proteinG;
  final int? carbsG;
  final int? fatG;

  const DayTargets({
    required this.calories,
    this.proteinG,
    this.carbsG,
    this.fatG,
  });

  /// The kcal the macro targets add up to (4/4/9 kcal per gram), or null when
  /// no macro target is set. A trainer types calories and macros separately,
  /// and nothing forces the two to agree — the console shows this beside the
  /// calorie target so a mismatch is visible before it's saved.
  int? get macroCalories {
    if (proteinG == null && carbsG == null && fatG == null) return null;
    return (proteinG ?? 0) * 4 + (carbsG ?? 0) * 4 + (fatG ?? 0) * 9;
  }

  static DayTargets? fromJson(Object? json) {
    if (json is! Map) return null;
    final calories = json['calories'];
    if (calories is! num) return null;
    int? grams(Object? value) => value is num ? value.round() : null;
    return DayTargets(
      calories: calories.round(),
      proteinG: grams(json['proteinG']),
      carbsG: grams(json['carbsG']),
      fatG: grams(json['fatG']),
    );
  }

  Map<String, dynamic> toJson() => {
    'calories': calories,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
  };

  @override
  bool operator ==(Object other) =>
      other is DayTargets &&
      other.calories == calories &&
      other.proteinG == proteinG &&
      other.carbsG == carbsG &&
      other.fatG == fatG;

  @override
  int get hashCode => Object.hash(calories, proteinG, carbsG, fatG);
}

/// The nutrition targets a trainer set for a client: one set for every day, or
/// one for training days and another for rest days.
///
/// Read by the trainee app (from the settings the sync pulls, where it is
/// stored whole as `user_settings.trainer_targets_json`) and by the Trainer
/// Console (from the nutrition summary), in the API's `NutritionTargetsDto`
/// shape. Which target applies on a day is [forDay]'s to say on this side and
/// `NutritionTargets.EffectiveFor` on the server's — the same rule, kept the
/// same. See docs/trainer-nutrition-targets.md.
class NutritionTargets {
  /// The targets on a training day — on every day when [restDay] is null.
  final DayTargets trainingDay;

  /// The targets on a rest day; null when every day has the same targets.
  final DayTargets? restDay;

  const NutritionTargets({required this.trainingDay, this.restDay});

  /// Whether training and rest days have different targets — the only case in
  /// which it matters which kind of day it is, so the only one that asks.
  bool get hasRestDay => restDay != null;

  DayTargets forDay({required bool trainingDay}) =>
      trainingDay || restDay == null ? this.trainingDay : restDay!;

  /// Null for anything that isn't a well-formed targets object, null included:
  /// a malformed answer means "no targets" rather than a crash in every
  /// screen that shows a goal.
  static NutritionTargets? fromJson(Object? json) {
    if (json is! Map) return null;
    final trainingDay = DayTargets.fromJson(json['trainingDay']);
    if (trainingDay == null) return null;
    return NutritionTargets(
      trainingDay: trainingDay,
      restDay: DayTargets.fromJson(json['restDay']),
    );
  }

  Map<String, dynamic> toJson() => {
    'trainingDay': trainingDay.toJson(),
    'restDay': restDay?.toJson(),
  };

  /// Reads the stored column; null when there is none or it doesn't parse.
  static NutritionTargets? decode(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    try {
      return fromJson(jsonDecode(stored));
    } on FormatException {
      return null;
    }
  }

  String encode() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is NutritionTargets &&
      other.trainingDay == trainingDay &&
      other.restDay == restDay;

  @override
  int get hashCode => Object.hash(trainingDay, restDay);
}
