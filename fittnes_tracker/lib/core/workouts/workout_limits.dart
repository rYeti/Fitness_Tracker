import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';

/// The API's ranges for a workout (`WorkoutRequestDto`), kept where the
/// request body is built ([requestBody]), as `docs/mobile-data-usage.md` keeps
/// a food item's.
///
/// **`FitTracker.Api/DTOs/WorkoutRequestDto.cs` is the authority.** A workout
/// outside these ranges is refused with a 400 on every push, for ever, and
/// every session on it waits behind it. The plan wizard made the shared
/// "Rest Day" with a 0-minute duration, so a plan with a rest day never got
/// one rest day to the server (docs/mobile-data-usage.md §11).
///
/// Never applied in the DAO: it also stores what the server sent.
abstract final class WorkoutLimits {
  static const fallbackName = 'Workout';
  static const maxNameLength = 200;
  static const maxDescriptionLength = 2000;
  static const maxDifficulty = 2;
  static const minDurationMinutes = 1;
  static const maxDurationMinutes = 1440;

  /// A set's planned weight, in kg (`WorkoutSetTemplateRequestDto.TargetWeight`,
  /// the range of a logged set's weight). The editors refuse 0 as well: no
  /// target is an empty field, never 0 kg.
  static const maxTargetWeight = 2000.0;

  /// A target weight typed into a plan editor: `(null, true)` for an empty
  /// field (no target), `(kg, true)` for one in range, `(null, false)` for
  /// anything the editor must refuse. Takes a decimal comma.
  static (double?, bool) parseTargetWeight(String text) {
    if (text.trim().isEmpty) return (null, true);
    final kg = FoodItemLimits.parseAmount(text);
    return kg == null || kg <= 0 || kg > maxTargetWeight
        ? (null, false)
        : (kg, true);
  }

  /// The batch body's entry for one planned set.
  static Map<String, dynamic> setTemplateBody(WorkoutSetTemplateData t) => {
    'id': t.serverId,
    'setNumber': t.setNumber,
    'targetReps': t.targetReps,
    'targetWeight': t.targetWeight?.clamp(0, maxTargetWeight),
    'orderPosition': t.orderPosition,
  };

  /// The POST/PUT body for [w], every field inside the API's range.
  static Map<String, dynamic> requestBody(WorkoutTableData w) => {
    'name': FoodItemLimits.requiredText(
      w.name,
      maxLength: maxNameLength,
      fallback: fallbackName,
    ),
    'description':
        w.description == null
            ? null
            : FoodItemLimits.cut(w.description!, maxDescriptionLength),
    'difficulty': w.difficulty.clamp(0, maxDifficulty),
    'estimatedDurationMinutes': w.estimatedDurationMinutes.clamp(
      minDurationMinutes,
      maxDurationMinutes,
    ),
    'isTemplate': w.isTemplate,
    'scheduledDate': w.scheduledDate?.toUtc().toIso8601String(),
    'color': w.color?.toSigned(32),
  };
}
