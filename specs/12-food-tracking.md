# Food tracking — spec

Prefix `FOOD` · Status: as-built 2026-11-22 · Code: app `lib/feature/food_tracking/`, `lib/core/nutrition/`, `lib/core/database/daos/{meal,food_item,search_cache}_dao.dart`, `lib/core/dao/meal_template_dao.dart`, `lib/core/seed_verified_foods.dart`; API `Controllers/{FoodItem,Meal,MealTemplate}Controller.cs`, `Services/{FoodItem,Meal,MealTemplate}Service.cs`, `Nutrition/`

## 1. Purpose
A trainee logs what they eat — by search, barcode, recent foods, custom foods or a saved meal
template — and sees the day's calories, macros and (Pro) micronutrients against their goal.

## 2. Scope
In: the Food tab diary, food search and barcode lookup, portions, food items, meals and meal
foods, meal templates (own and trainer-sent), micronutrient storage and display, recent foods.
Out: goals and targets (`GOAL`), the trainer's view and template library (`TNUT`).

## 3. Domain model
- **FoodItem** `(Id, Name, Calories, Protein, Carbs, Fat, Gramm, HiddenFromRecent,
  ExtendedNutrientsJson, openFoodFactsId on device)` — values per `Gramm` grams; `Gramm` 0
  means per 100 g.
- **Meal** `(Id, UserId, Date, Category)` with **MealFoodEntry** `(Id, MealId, FoodItemId)`.
  One meal per user, per day, per category.
- Categories: Breakfast, Lunch, Dinner, Snacks (also spelled `Snack` and lower-case in older
  data) — folded by `MealCategory.key`/`areSame`/`spellings` (app) and `MealCategory.AreSame`
  (API).
- **MealTemplate** `(Id, Name, Description, Category, TotalWeightGrams, SentByTrainerId,
  Items[FoodId, FoodName, Quantity, Unit, Calories, Protein, Carbs, Fat,
  ExtendedNutrientsJson])`.
- **ExtendedNutrients**: every value stored in grams; defined by `nutrient_defs.dart`.
- Local only: `verified_food` (seed), `search_cache`.

## 4. Requirements

**Logging**
- FOOD-R1 There SHALL be one meal row per user, per local day, per category; code (not a
  constraint) SHALL enforce it on both sides, comparing categories through the category fold.
- FOOD-R2 A meal's day SHALL be read through the client-day rules (`ClientDayWindow` on the
  API; the stored date is local midnight in UTC).
- FOOD-R3 Food search SHALL query Open Food Facts (`search.openfoodfacts.org` on devices,
  `world.openfoodfacts.org` on the web) with an identifying User-Agent, plus the verified seed
  and the user's own foods; results SHALL be ranked by `food_search_ranking.dart`.
- FOOD-R4 Barcode lookup SHALL use `mobile_scanner`; WHERE web, the ZXing reader SHALL be
  served from `web/zxing/` (never unpkg), and the torch SHALL be hidden.
- FOOD-R5 "Recently added" SHALL be per meal category, matched on name and ordered by
  `MealFoodTable.id`; foods with `HiddenFromRecent` SHALL be excluded.
- FOOD-R6 A food logged from a detail screen SHALL be guarded against a double tap before the
  first `await`.
- FOOD-R7 A food's amount SHALL accept a decimal comma (`parseAmount`); out-of-range values
  SHALL be refused on screen (`fitsOneEntry`), never clamped.

**Food items**
- FOOD-R8 A food item's request body SHALL be built by `FoodItemLimits`: name ≤200 chars
  (fallback "Unknown"), `Gramm` 1–100 000 (0 sent as 100), calories ≤20 000, each macro
  ≤5 000, extended-nutrients JSON ≤10 000 chars. The DAO SHALL NOT apply these limits.
- FOOD-R9 A `FoodItemData` SHALL become a `FoodItemModel` through `FoodItemModel.fromData`;
  the two scaling call sites (Add-to-Template, quick-add) SHALL carry every field.
- FOOD-R10 Editing a food SHALL keep its micronutrients.

**Micronutrients**
- FOOD-R11 Every nutrient value SHALL be stored in grams and converted only for display; units
  come from `NutrientDef`, never a string.
- FOOD-R12 A nutrient nobody reported SHALL stay null through every fold, never a reported 0.
- FOOD-R13 A food's nutrient blob SHALL be rescaled by its own `Gramm`, not assumed per 100 g.
- FOOD-R14 WHILE the user lacks Pro, micronutrient detail and the tracked-nutrients card SHALL
  be locked; WHEN the user has a trainer, the trainer's pins SHALL decide which nutrients are
  tracked, otherwise a Pro user picks their own (`GET/PUT api/TrainerClient/my-nutrient-pins`).
- FOOD-R15 The API SHALL store `ExtendedNutrientsJson` opaquely and never parse it.

**Meal templates**
- FOOD-R16 A free user SHALL be limited to 3 own meal templates (`freeTemplateLimit`);
  templates a trainer sent SHALL NOT count.
- FOOD-R17 Templates SHALL carry micronutrients end to end (item → device blob → both apply
  paths → `MealTemplateItems.ExtendedNutrientsJson`).
- FOOD-R18 The food search opened from the template editor SHALL know it is adding to a
  template, and its primary action SHALL be "Add to template".
- FOOD-R19 A template the trainer sent SHALL show it came from the trainer (`SentByTrainerId`).

**Sync**
- FOOD-R20 Meal foods SHALL be pushed per id (`SYNC-R10`); a food a meal references SHALL be on
  the server before the meal food is sent (`SYNC-R9`).

## 5. Invariants
- FOOD-I1 The console showed two of every meal because the date is an instant and the category
  had two spellings (`docs/trainer-nutrition-duplicate-meals.md`).
- FOOD-I2 One refused food held back its meal and the pull cursor: 214 MB in a month
  (`docs/mobile-data-usage.md`).
- FOOD-I3 Rebuilding a food row by hand silently dropped its micronutrients
  (`docs/trainer-console-micronutrients.md`).

## 6. Interfaces
`api/FoodItem` (CRUD), `api/Meal` (`all`, `?date`, CRUD, `{mealId}/foods/{foodItemId}`,
`{mealId}/foods/batch`, `{mealId}/foods/{id}` DELETE), `api/MealTemplate` (CRUD),
`api/TrainerClient/my-nutrient-pins`. Screens: `FoodTrackingScreen`, `FoodAddScreen`,
`FoodDetailView`, `BarcodeScannerView`, `PortionSheet`, `MealTemplatesScreen`,
`CreateMealTemplateScreen`, `EditMealTemplateScreen`; `NutritionRepository`,
`MealTemplateRepository`.

## 7. Non-functional
- Offline-first: logging works without network; search falls back to local foods.
- Food detail laid out for 360 dp in German (`docs/food-details-ui.md`).

## 8. Acceptance criteria
- Given a user logs two foods at breakfast on one day from two devices, the server holds one
  breakfast meal with both foods (FOOD-R1, FOOD-R20).
- Given a food with no fibre reported, the day's fibre reads "—", not 0 g (FOOD-R12).
- Given a free user with 3 own templates and 1 trainer-sent, creating another opens the
  paywall (FOOD-R16).
- Given "12,5" typed as an amount, 12.5 is stored (FOOD-R7).

## 9. Open questions
- Q-FOOD-1 `NutritionRepository.addFoodToMeal`, `getFoodItemsForCategory` and
  `MealDao.getMealByDateAndCategory` still compare categories with `==`
  (`docs/recent-foods-by-meal.md` §4). Convert them to the fold (a data change that could
  merge rows), and when?
- Q-FOOD-2 The web app calls Open Food Facts directly from the browser (CSP `connect-src`).
  Is that covered by the privacy policy as a third-party recipient, or should search go
  through the API?
- Custom-food limit for free users: see `Q-PREM-1`.

## 10. Sources
`docs/trainer-nutrition-duplicate-meals.md`, `docs/recent-foods-by-meal.md`,
`docs/meal-template-food-flow.md`, `docs/trainer-console-micronutrients.md`,
`docs/food-details-ui.md`, `docs/mobile-data-usage.md`, `docs/iphone-web-app.md`,
`docs/revenuecat-self-managed-pins.md`.
