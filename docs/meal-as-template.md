# Saving a logged meal as a template

The Meal Templates screen, when empty, says *"Save a meal you log often and add
it in one tap."* There was no way to do that. **Create Template** opened an empty
form, and every food of a meal already sitting in the diary had to be searched
for and weighed again (#257). This document explains the action that closes the
gap, a bookmark button on each meal card in the Food diary, and the few choices
behind it that the diff does not explain.

Line references are to the commit that introduces this document.

---

## 1. Why nothing reported it

A feature that is missing has no code that can fail. The compiler checks the
code that exists, and the tests check the paths someone thought of. The only
place the path existed was a sentence in `intl_en.arb` (`createTemplateHint`),
and nothing reads a sentence to see whether it is true. A tester did.

So the lesson is about copy as much as code: an empty state that describes a
workflow commits the app to that workflow. Before shipping one, check that the
workflow exists.

## 2. One write path, not two

The new entry does not write a template itself. It builds a `MealTemplate` and
hands it to the same `MealTemplateRepository.createMealTemplate` the Create
Template form uses (`saveMealAsTemplate` in
`lib/feature/food_tracking/data/repositories/meal_template_repository.dart`).
Everything that hangs off that method comes along for free:

| Rule | Where it lives | What reusing the path buys |
| --- | --- | --- |
| A template is a synced root | `MealTemplateDao`, `sync_triggers.dart` | The row is marked dirty and pushed like any other template |
| The API's ranges | `MealTemplateLimits`, applied where `NutritionSync` builds the body | A logged food with an odd name or a huge amount is pushed within range, never refused on every push |
| Micronutrients travel with the item | `extendedNutrientsJson` on each item | No second encoding of the blob |

A second writer would have had to copy each of those rules, and the next rule
added to the first would have been missed in the second. That is how this
codebase ended up with `docs/trainer-console-duplicate-rows.md`.

## 3. The foods go in as logged

A logged `FoodItem` row already stores its macros and micronutrients scaled to
its own `gramm` (`docs/trainer-console-micronutrients.md`). A template item stores
them on the same basis: scaled to its `quantity`. So the copy is direct, with no
rescale: `quantity` is `gramm`, the macros are copied as they are, and the blob is
parsed into `ExtendedNutrients`. A food with no micronutrients stays `null`, and
it never becomes a zero.

There is one exception. A `gramm` of 0 means "per 100 g" to every reader
(`docs/mobile-data-usage.md`), so it is written as 100. A template item showing
"0 g" would be read as nothing at all.

## 4. The item is not linked to the logged row

The Create Template form stores the picked food's id in `foodId`. This path
stores `0`, the sentinel meaning "not tied to a food row", and the reason is in
`NutritionRepository.applyTemplateToMeal`. When it applies a template, it looks
for an existing food with the item's `foodId` and, if it finds one, adds *that
row* to the new meal. A logged entry is a row of its own: the diary's portion
edit (`_editPortion`) updates it in place. If the template pointed at it, applying
the template would put the same row in two meals. Editing Tuesday's lunch
portion would then change Wednesday's too, and the sync, which upserts a meal's
foods by id, would carry one food under two meals.

With `0`, applying the template creates fresh rows from the stored values. The
test `applying it logs new entries, not the original ones` in
`test/nutrition/meal_as_template_test.dart` pins this: it saves a lunch, applies
it to dinner, and checks that no row id appears in both meals.

The server ignores the item's `foodId` anyway (`_mealTemplateBody` sends an empty
GUID), so nothing is lost on the way up.

## 5. What it asks for, and what it leaves out

The dialog asks for a name only, prefilled with the meal's localized label
("Lunch", "Mittagessen"). The template's category is the meal's. It is its own
`StatefulWidget` (`_TemplateNameDialog`) so that the `TextEditingController` is
disposed with the dialog's state, after the close animation. A controller
disposed by the caller as soon as `showDialog` returns would still be in use for
the last frames of that animation.

The batch weight (`totalWeightGrams`) stays empty. It is the weight of a whole
cooked pot, which only the user can measure. Summing the items' grams would
fill in a number nobody supplied (`docs/weight-goal-defaults.md`), and
`applyTemplatePortion` would then scale portions against it.

## 6. The free plan's limit

Free users may keep ten templates of their own (`freeTemplateLimit`). The new
button asks `canCreateOnFreePlan()` before it opens the dialog, as both create
buttons on the templates screen do, and opens the paywall when the user is at
the limit. Making a template is not a new premium feature, only a new door to
an old one, so there is no new line in `PaywallScreen._features()`.

The button is disabled from the first tap until the save ends (`_savingTemplate`,
set before the first `await`), so a double tap opens one dialog and saves once.
A failed save shows `errorCreatingTemplate`, and success shows
`templateCreatedSuccessfully`, the same messages the form shows.
