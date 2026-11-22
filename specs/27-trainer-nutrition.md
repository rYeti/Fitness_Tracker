# Trainer nutrition — spec

Prefix `TNUT` · Status: as-built 2026-11-22 · Code: API `Services/{TrainerClientNutritionService,TrainerMealTemplateService}.cs`, `ClientIntakeFolds.cs`, `Controllers/TrainerMealTemplateController.cs`, nutrition actions on `TrainerConsoleController`, `Models/{TrainerMealTemplate,TrainerNutrientPin}.cs`, `Nutrition/`; app console `view/{nutrition_screen,nutrition_targets_sheet,send_meal_template_sheet,meal_detail_screen}.dart`, `providers/nutrition_provider.dart`, `widgets/{calorie_ring,nutrition_targets_card}.dart`

## 1. Purpose
Let a trainer see what a client ate, set their calorie and macro targets (optionally separate for
rest days), choose which micronutrients they track, and send them meals from the trainer's own
library.

## 2. Scope
In: the Nutrition pane (calorie ring, macros, 7-day trend, logged meals, micronutrients), targets,
nutrient pins, the console meal library and send. Out: how the client's app applies targets
(`GOAL`) and logs food (`FOOD`).

## 3. Domain model
- Targets: server-owned columns on the client's `UserSettings` (`GOAL` §3).
- **TrainerNutrientPin** `(TrainerId, ClientId, NutrientKey, SortOrder)`; a client without a
  trainer has `UserNutrientPin`s; default pins fibre/sugar/sodium.
- **TrainerMealTemplate** `(TrainerId, Name, Description, Category, TotalWeightGrams, ItemsJson)` —
  console-only, not a synced root, never a `MealTemplate`.
- A sent meal is a copy as the client's `MealTemplate` with `SentByTrainerId`.

## 4. Requirements

**Reading**
- TNUT-R1 The summary SHALL be one bounded read: the requested day plus a 7-day trend, one row per
  meal per day per category.
- TNUT-R2 The day total SHALL be folded from the already-deduplicated `loggedMeals`
  (`CollapseRepushedMeals`), never a second traversal of raw rows.
- TNUT-R3 The ring and every trend bar SHALL be measured against the target for that day
  (training or rest, `GOAL-R5`), falling back to the client's own goal.
- TNUT-R4 Micronutrient values SHALL be absent from the payload (not merely hidden) unless both the
  trainer's licence and the client's entitlement allow them; a nutrient nobody reported stays null.

**Targets**
- TNUT-R5 `PUT {clientId}/nutrition-targets` SHALL set calories and protein/carbs/fat grams, with an
  optional rest-day set; it SHALL carry `RequireEntitledLicenceFilter`.
- TNUT-R6 `DELETE {clientId}/nutrition-targets` SHALL release the client and SHALL NOT carry the
  filter (a lapsed trainer can still release).
- TNUT-R7 Setting or clearing targets SHALL send the client `sync_requested` (`PUSH-R3`).

**Pins**
- TNUT-R8 A pin write SHALL replace the whole set (`[BatchLimit]`), one write at a time; the trainer's
  pins SHALL decide the client's tracked nutrients.

**Meal library**
- TNUT-R9 The console's meals SHALL be `TrainerMealTemplate` rows, never the trainer's own diary
  templates (a `MealTemplate` row would land on their phone).
- TNUT-R10 A meal SHALL be saved from the trainee food form through its `onSave`.
- TNUT-R11 Sending SHALL create a copy under a console-minted id; a retry SHALL resolve to the
  existing copy unchanged; sent copies SHALL NOT count toward the client's free 3 (`FOOD-R16`).
- TNUT-R12 The old send-a-diary-template endpoint (`POST {clientId}/meal-templates`) SHALL stay only
  for shipped builds.
- TNUT-R13 The API SHALL store nutrient blobs opaquely.

## 5. Invariants
- TNUT-I1 Duplicate meals came from two category spellings and an instant used as a day
  (`docs/trainer-nutrition-duplicate-meals.md`).
- TNUT-I2 A read-side fold with its own idea of a duplicate silently disagreed with the write
  (`docs/trainer-console-duplicate-rows.md`).

## 6. Interfaces
`api/TrainerConsole/{clientId}/`: `nutrition-summary` (GET), `nutrient-pins` (PUT),
`nutrition-targets` (PUT, DELETE), `meal-templates` (POST, legacy).
`api/TrainerConsole/meal-templates`: GET, POST, `{id}` PUT/DELETE, `{id}/send` POST.
App: `NutritionScreen`, `NutritionTargetsSheet`, `NutritionTargetsCard`, `CalorieRing`,
`SendMealTemplateSheet`, `MealDetailScreen`, `NutritionProvider`.

## 7. Non-functional
Macro colours fixed (`UI` §3); a refresh never flashes the skeleton (`CON-R21`).

## 8. Acceptance criteria
- Given a meal pushed twice, the ring counts it once (TNUT-R2).
- Given a lapsed trainer, `DELETE nutrition-targets` succeeds and `PUT` is refused (TNUT-R5, R6).
- Given a send retried after a lost answer, the client has one copy (TNUT-R11).
- Given a free client, the payload has no micronutrient values (TNUT-R4).

## 9. Open questions
None.

## 10. Sources
`docs/trainer-nutrition-targets.md`, `docs/trainer-console-micronutrients.md`,
`docs/trainer-nutrition-duplicate-meals.md`, `docs/trainer-console-duplicate-rows.md`,
`docs/revenuecat-self-managed-pins.md`.
