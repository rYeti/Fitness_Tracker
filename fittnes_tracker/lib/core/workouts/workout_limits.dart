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
