import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/feature/progress/presentation/view/progress_dashboard_view.dart';

/// The Progress screen measures each day against that day's own goal. With a
/// trainer's separate rest-day targets a day of 2,000 kcal is on target on a
/// rest day and well under it on a training day; one flat goal for the whole
/// range got one of the two wrong, on a screen the console and the Food tab
/// agreed with each other about. See docs/trainer-nutrition-targets.md.
void main() {
  DailyNutritionData day(int date, int calories, {bool logged = true}) =>
      DailyNutritionData(
        date: DateTime(2026, 8, date),
        calories: calories,
        protein: 0,
        carbs: 0,
        fat: 0,
        logged: logged,
      );

  const targets = NutritionTargets(
    trainingDay: DayTargets(calories: 2600),
    restDay: DayTargets(calories: 2000),
  );
  // The 18th is a rest day.
  int goalOn(DateTime d) => targets.forDay(trainingDay: d.day != 18).calories;

  test('a rest day is on target at the rest-day goal', () {
    final days = [day(17, 2600), day(18, 2000), day(19, 2000)];

    // 17th (training, 2600) and 18th (rest, 2000) are on target; the 19th
    // is a training day eaten at the rest-day goal.
    expect(daysOnTarget(days, goalOn), 2);
    // One flat training-day goal would have counted the rest day as off.
    expect(daysOnTarget(days, (_) => 2600), 1);
  });

  test('a day nobody logged is never on target', () {
    expect(daysOnTarget([day(18, 0, logged: false)], goalOn), 0);
  });

  // The summary card's "Avg Calories" and the weekly "kcal/day" rows once
  // disagreed: one skipped unlogged days, the other averaged them in as 0.
  test('an average skips days nobody logged', () {
    final week = [
      day(17, 2400),
      day(18, 0, logged: false),
      day(19, 2000),
      day(20, 0, logged: false),
    ];
    expect(loggedAverage(week, (d) => d.calories), 2200);
  });

  test('an average of a range with nothing logged is null, not zero', () {
    expect(loggedAverage([day(18, 0, logged: false)], (d) => d.calories), isNull);
  });
}
