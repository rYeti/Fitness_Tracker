import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The API's ranges for `PUT api/UserSettings` (`UserSettingsRequestDto`),
/// kept in the two places `docs/mobile-data-usage.md` gives food items:
/// where the request body is built ([requestBody]), and on the screens
/// that take the values, which refuse out loud ([ageError] and the rest).
///
/// The settings row has a sync status since schema 46, which made a refused
/// row worse than before. A questionnaire that took an age of 5 left a row
/// the API answered 400 on every push: it stayed dirty, so the scheduler
/// retried it every ten minutes, the sign-out warning never cleared, and the
/// pull — which keeps a dirty row for its push — stopped taking the theme
/// or calorie goal anyone else set. docs/trainee-screens-audit-2026-10.md.
///
/// Never applied in the DAO: it also stores what the server sent.
abstract final class UserSettingsLimits {
  static const minCalorieGoal = 500;
  static const maxCalorieGoal = 20000;
  static const maxNameLength = 100;
  static const minAge = 13;
  static const maxAge = 120;
  static const minHeightCm = 50;
  static const maxHeightCm = 272;
  static const minWeightKg = 1;
  static const maxWeightKg = 1000;
  static const maxActivityLevel = 4;
  static const maxGoalType = 2;

  /// The PUT body for [s], every field inside the API's range.
  ///
  /// A value outside it is moved to the nearest end rather than sent as is:
  /// a refused body would hold the row, and with it every other setting, on
  /// the phone for good. The screens below are what keep such a value from
  /// being stored in the first place; this is for a row that already holds
  /// one (stored by an older build, or by a screen that missed a check).
  /// The server's copy comes back on the next pull, so the phone ends up
  /// showing what was sent.
  static Map<String, dynamic> requestBody(UserSetting s) => {
    'dailyCalorieGoal': s.dailyCalorieGoal.clamp(minCalorieGoal, maxCalorieGoal),
    'themeMode': s.themeMode == 'dark' ? 'dark' : 'light',
    'name': FoodItemLimits.cut(s.name.trim(), maxNameLength),
    'age': s.age.clamp(minAge, maxAge),
    'heightCm': s.heightCm.clamp(minHeightCm, maxHeightCm),
    'sex': s.sex == 'female' ? 'female' : 'male',
    'activityLevel': s.activityLevel.clamp(0, maxActivityLevel),
    'goalType': s.goalType.clamp(0, maxGoalType),
    'startingWeight': _weight(s.startingWeight),
    'goalWeight': _weight(s.goalWeight),
  };

  static double? _weight(double? kg) => kg == null || !kg.isFinite
      ? null
      : kg.clamp(minWeightKg, maxWeightKg).toDouble();

  /// A whole number typed into a settings field, or null.
  static int? parseWhole(String? text) => int.tryParse((text ?? '').trim());

  /// A weight typed with a decimal point or comma ("82,5"), or null.
  static double? parseWeight(String? text) =>
      FoodItemLimits.parseAmount(text);

  /// Why [text] can't be stored as an age, or null when it can.
  static String? ageError(String? text, AppLocalizations l10n) =>
      _rangeError(parseWhole(text), minAge, maxAge, l10n.ageOutOfRange);

  static String? heightError(String? text, AppLocalizations l10n) =>
      _rangeError(
        parseWhole(text),
        minHeightCm,
        maxHeightCm,
        l10n.heightOutOfRange,
      );

  static String? calorieGoalError(String? text, AppLocalizations l10n) =>
      _rangeError(
        parseWhole(text),
        minCalorieGoal,
        maxCalorieGoal,
        l10n.calorieGoalOutOfRange,
      );

  static String? weightError(String? text, AppLocalizations l10n) =>
      _rangeError(
        parseWeight(text),
        minWeightKg,
        maxWeightKg,
        l10n.weightOutOfRange,
      );

  static String? _rangeError(
    num? value,
    int min,
    int max,
    String Function(int min, int max) message,
  ) => value == null || value < min || value > max ? message(min, max) : null;
}
