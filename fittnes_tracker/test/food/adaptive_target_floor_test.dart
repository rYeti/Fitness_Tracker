import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/feature/food_tracking/data/adaptive_tdee_service.dart';

/// The adaptive estimate subtracted its deficit with no lower limit, so a small,
/// light user could be shown a "recommended" intake far below what the formula
/// path ever allows (docs/legal-compliance-eu-de.md §13).
void main() {
  test('a deficit never recommends less than the floor', () {
    expect(
      AdaptiveTdeeService.recommendedTarget(1450, GoalType.weightLoss),
      kMinimumCalorieTarget,
    );
  });

  test('the floor holds for every goal', () {
    for (final goal in GoalType.values) {
      expect(
        AdaptiveTdeeService.recommendedTarget(900, goal),
        kMinimumCalorieTarget,
      );
    }
  });

  test('above the floor the goal adjustment is unchanged', () {
    expect(
      AdaptiveTdeeService.recommendedTarget(2400, GoalType.weightLoss),
      2000,
    );
    expect(
      AdaptiveTdeeService.recommendedTarget(2400, GoalType.muscleGain),
      2650,
    );
    expect(
      AdaptiveTdeeService.recommendedTarget(2400, GoalType.maintenance),
      2400,
    );
  });
}
