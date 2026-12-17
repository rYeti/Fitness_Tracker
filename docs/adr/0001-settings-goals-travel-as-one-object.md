# A user's nutrition goals travel as one optional `goals` object on the settings PUT

A user's own macro and rest-day goals are seven new user-owned columns on `UserSettings`. They are sent on `PUT api/UserSettings` as one optional `goals` object, shaped like a trainer's `NutritionTargetsDto`. When the object is present it replaces all seven, with `trainingDay.calories` written into `DailyCalorieGoal`. When it is absent the seven are left as they are. The settings PUT replaces the whole row and every build that has shipped sends it without these fields, so any design in which a missing field means "no goal" would let an old phone's theme change erase goals set on another device.

## Considered options

- **Seven nullable fields beside `DailyCalorieGoal`, null meaning "leave it".** A user could then never clear a single macro, because "no carbs goal" and "an old build that doesn't know carbs" would arrive as the same null.
- **Null means "leave it", `0` means "clear".** This works for one rest-day calorie value, and that was the first plan. With macros, 0 g carbs is a real goal, so `0` can't double as a sentinel.
- **A separate endpoint for goals.** This adds a second write path to a row that is already written whole by one. Its answer and the settings PUT's would race on the same row.

## Consequences

- A device sends `goals` only once it holds them (`own_goals_json` is not null), so a phone that has never seen any can't send an empty set over goals another device saved.
- `trainingDay.calories` is not stored twice: it *is* `DailyCalorieGoal`, so an old build that changes the calorie goal changes the training-day calories and leaves the rest consistent.

See `docs/own-nutrition-goals.md`.
