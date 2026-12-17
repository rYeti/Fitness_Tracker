import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';

/// The adaptive estimate's "Apply" with separate rest-day goals: the estimate
/// is an average intake, so both goals move by the same amount until the
/// window's training and rest days average it. See
/// docs/own-nutrition-goals.md.
void main() {
  const split = NutritionTargets(
    trainingDay: DayTargets(calories: 2600, proteinG: 170, carbsG: 300),
    restDay: DayTargets(calories: 2100, proteinG: 170, carbsG: 180),
  );

  test('both goals move by the same amount, to the estimate on average, and '
      'neither goes below the floor', () {
    // 12 training days at 2600 and 17 rest days at 2100 average 2307; an
    // estimate of 2207 moves both down by 100, keeping the 500 kcal gap.
    final applied = split.shiftedToAverage(
      2207,
      trainingDays: 12,
      restDays: 17,
      floor: 1200,
    );
    expect(applied.trainingDay.calories, 2500);
    expect(applied.restDay!.calories, 2000);
    expect(applied.trainingDay.carbsG, 300);
    expect(applied.restDay!.carbsG, 180);

    final floored = split.shiftedToAverage(
      1300,
      trainingDays: 12,
      restDays: 17,
      floor: 1200,
    );
    expect(floored.restDay!.calories, 1200);
    expect(floored.trainingDay.calories, greaterThan(1200));
  });
}
