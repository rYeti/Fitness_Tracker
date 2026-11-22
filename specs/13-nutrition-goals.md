# Nutrition goals — spec

Prefix `GOAL` · Status: as-built 2026-11-22 · Code: app `lib/core/providers/user_goals_provider.dart`, `lib/core/nutrition/nutrition_targets.dart`, `lib/core/settings/`, `lib/core/database/daos/user_settings_dao.dart`, `lib/feature/food_tracking/data/adaptive_tdee_service.dart`, `lib/core/widgets/trainer_targets_note.dart`; API `Models/UserSettings.cs`, `Nutrition/NutritionTargets.cs`, `Services/UserSettingsService.cs`, `Controllers/UserSettingsController.cs`

## 1. Purpose
What a trainee's day is measured against: their own calorie goal, or — when a trainer has set
them — the trainer's calorie and macro targets, optionally different on rest days.

## 2. Scope
In: `UserSettings` (goals, profile numbers, theme), the goal a screen shows, training vs rest
day, adaptive TDEE.
Out: how the trainer sets targets (`TNUT`), weight goals (`WEIGHT`).

## 3. Domain model
- **UserSettings** (one row per user, synced, no tombstone): user-owned `DailyCalorieGoal`,
  `ThemeMode`, `Name`, `Age`, `HeightCm`, `Sex`, `ActivityLevel`, `GoalType`,
  `StartingWeight?`, `GoalWeight?`; **server-owned** `TrainerTargetsSetById`,
  `TrainerCalorieTarget`, `TrainerProtein/Carbs/FatTargetG`, and the four `TrainerRest…`
  columns (one JSON column on the device).
- `DayTargets` (`calories`, optional macros) from `UserGoalsProvider.targetFor(trainingDay:)`.
- **Training day**: a session in the current programme (`InCurrentProgramme`) whose workout has
  an exercise it hasn't retired — completed or skipped alike.

## 4. Requirements
- GOAL-R1 `calorieGoal` SHALL be the user's own goal; anything that *shows* a goal SHALL ask
  `targetFor(trainingDay:)`.
- GOAL-R2 WHEN trainer targets exist, `targetFor` SHALL return them (rest-day set on a rest day
  when one is set), else the user's own goal; the user's goal stays as fallback.
- GOAL-R3 The settings push SHALL be a whole-row PUT of user-owned fields only; trainer
  columns SHALL never be sent (`DB-R9`).
- GOAL-R4 The pull SHALL write trainer columns even over a dirty row, only when the answer
  names them (`SYNC-R20`).
- GOAL-R5 Whether a day is a training day SHALL be decided by the same rule on both sides
  (`ScheduledWorkoutDao.isTrainingDay`, `GetTrainingDaysAsync`) — never by a workout's name.
- GOAL-R6 The dashboard's workout card and its "Rest day" SHALL come from one
  `trainingSessionIdsOn` read.
- GOAL-R7 Trainer targets SHALL be cleared in the same save whenever the relationship stops
  being Active (accept of another trainer, removal, trainer account deletion).
- GOAL-R8 WHILE trainer targets are in force, the Food tab and goal screens SHALL show
  `TrainerTargetsNote` and the user's own goal editor SHALL say it is the fallback.
- GOAL-R9 The settings PUT body SHALL be built by `UserSettingsLimits.requestBody`; screens
  SHALL refuse out-of-range input out loud.
- GOAL-R10 `kMinimumCalorieTarget` SHALL be the one calorie floor for both the formula and the
  adaptive estimate.
- GOAL-R11 WHERE the user has Pro, the adaptive TDEE estimate SHALL be shown once there is
  enough consistent logging (intake trend vs EWMA-smoothed weight trend, 7 700 kcal/kg), and
  withheld otherwise; "Apply" SHALL write `DailyCalorieGoal`.
- GOAL-R12 A value nobody supplied (starting or goal weight) SHALL be null, never a default.
- GOAL-R13 Schema 48 SHALL re-read settings once (`sync_refetch` `('settings','')`) for targets
  an older build skipped.

## 5. Invariants
- GOAL-I1 A value a second party owns never goes in a user-owned field of a whole-row PUT
  (`docs/trainer-nutrition-targets.md`).
- GOAL-I2 A default of 70 kg starting weight showed 21.6 kg lost after one weigh-in
  (`docs/weight-goal-defaults.md`).

## 6. Interfaces
`GET/PUT api/UserSettings`; `UserGoalsProvider` (`calorieGoal`, `targetFor`,
`isTrainingDay`), `UserSettingsDao`, `AdaptiveTdeeService`.

## 7. Non-functional
- Settings follow the synced-table rules (schema 46+).

## 8. Acceptance criteria
- Given trainer targets 2 200 kcal training / 1 900 rest and today has no live session, the
  Food tab ring shows 1 900 (GOAL-R2, GOAL-R5).
- Given the client edits their own goal while trainer targets exist, the push carries no
  trainer column and the trainer's targets remain (GOAL-R3).
- Given the trainer removes the client, the client's next pull clears the targets (GOAL-R7).

## 9. Open questions
None.

## 10. Sources
`docs/trainer-nutrition-targets.md` (§11, §12), `docs/weight-goal-defaults.md`,
`docs/trainee-screens-audit-2026-10.md` "After the review", `docs/legal-compliance-eu-de.md` §19.
