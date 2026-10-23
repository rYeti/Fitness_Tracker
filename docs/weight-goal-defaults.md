# Weight goals: why a new user was shown someone else's progress

A new user, Lena, skipped the profile questionnaire. Her dashboard showed a
current weight of 85 kg, a starting weight of 90 kg and a goal of 80. After her
first real weigh-in, 68.4 kg, it told her she had lost 21.6 kg and reached 100%
of her goal. A second browser signed in to the same account showed different
invented numbers. None of them were hers.

This document explains where the numbers came from, why nothing in the build
objected, what the fix changes on the device and the API, and the rule it
leaves behind.

Line references are to the commit that introduced this document.

---

## 1. Three sets of defaults, none of them the user's

A weight goal is two numbers the user chooses: where they started and where
they want to be. Until they choose, the honest value of each is "not set". The
code had no way to say that, so it said something else in three places:

| Where | Starting | Goal | Current |
| --- | --- | --- | --- |
| `UserGoalsProvider`'s fields, before and without a settings row | 90 | 80 | 85 |
| The device's `user_settings` columns (`food_tables.dart`) and `updateProfile`'s insert | 80 | 70 | — |
| The API's `UserSettings` model and request DTO | 80 | 70 | — |

Each was a placeholder written so a non-nullable `double` had *something* in
it. Each was then read by `getWeightProgress()` and `WeightProgressCard` as a
measurement. The two browsers disagreed because they hit different rows of the
table: one had no settings row yet and showed the provider's 90/80/85; the
other had pulled a row the server had filled with its own 80/70 (any write of
the settings — a theme switch, or a trainer setting nutrition targets, which
creates the row if it is missing — stored the defaults as if chosen).

The current weight had the same flaw in a quieter place. `loadLatestWeight`
kept 85 when there was no weigh-in, and the Settings screen's "calculate my
calorie target" fed that 85 kg into the Mifflin-St Jeor formula, so a user
with no weigh-in got a calorie target computed for a stranger.

## 2. Why nothing caught it

Nothing was wrong with any line on its own. A `double` with a default
compiles; a default of 80 passes the API's `[Range(1, 1000)]`; the progress
formula is correct for the numbers it is given. Every test that built a
provider or a settings row supplied real weights, because a test author writes
the case they are thinking about, and nobody thinks about the user who never
answered.

The failure only exists in the gap between two meanings of one value: "the
column holds 80" and "the user weighs 80". A type that cannot be null forces
those two meanings into the same bits. That is the shape of the mistake: **a
placeholder stored in the same field as a measurement becomes a measurement
for every reader that comes later.**

## 3. The fix: null means "not set", everywhere it travels

`startingWeight` and `goalWeight` are now nullable from the database to the
screen, on both sides of the API, and `currentWeight` is null until there is a
weigh-in.

**API.** `UserSettings.StartingWeight`/`GoalWeight`, the request DTO and the
response DTO are `double?` with no default. `[Range(1, 1000)]` still applies to
a value and lets null through. Migration `NullableWeightGoals` drops the NOT
NULL. A shipped app always sends both numbers, so it behaves as before.

**Device.** Schema 51 makes both columns nullable. SQLite cannot drop a NOT
NULL in place, so the upgrade rebuilds the table with drift's
`TableMigration`; the sync triggers on it go with the old table and come back
from `beforeOpen`, as on every open. `UserSettingsLimits.requestBody` sends
null as null. The pull now writes a null it is sent (`body_sync.dart`):
`Value.absentIfNull` used to read "no goal" as "field missing" and keep the
old value, which would have made a goal cleared elsewhere impossible to clear
here.

**Provider.** `UserGoalsProvider`'s three weights start null and go back to
null when the row or the weigh-ins are gone (after sign-out, the next account
inherited the last one's weight). `getWeightProgress()` and
`getProjectedCompletionDate()` return null unless all three are known. The two
unused setters, `setGoalWeight` and `setStartingWeight`, were deleted rather
than taught about null.

**Screens.** `WeightProgressCard` shows what it has and says what is missing:
"No weight records yet" with no weigh-in; the current weight and "No goal set
yet. Tap edit to add one." with no goal; the full card only with all three.
The edit forms (dashboard card and Weight Goals screen) offer the latest
weigh-in as the starting weight when none is set and leave the goal empty;
their existing range check refuses an empty field, so nothing unset can be
saved as a number. The Settings calorie calculation refuses, out loud, until
there is a weigh-in.

## 4. Healing the rows already written

Making the column nullable does not un-write the 80/70 already stored for
everyone who skipped the questionnaire. Those rows have to be told apart from
a user who really chose 80 → 70, and the value alone cannot do it.

The questionnaire can: it saves the starting weight *and* logs it as a
weigh-in (`profile_setup_screen.dart`). A real 80 → 70 therefore has a weigh-in
of exactly 80; an untouched default almost never does. Both migrations clear
the pair only when there is no such weigh-in:

- API: `UPDATE "UserSettings" … WHERE "StartingWeight" = 80 AND "GoalWeight" = 70
  AND NOT EXISTS (a WeightTrackings row of 80 for that user)`.
- Device (`if (from < 51)`): the same, against `weight_record`, under the
  `sync_apply_guard_table` guard as in schema 47, so the heal does not mark the
  row dirty. The server heals the same rows itself; a push would only resend
  the whole row from every device.

What the heal cannot see: a user who set 80 → 70 from the dashboard card
(which logs no weigh-in) and never weighed in at exactly 80 is cleared, and
sees "No goal set" until they enter it again. Someone who saved the provider's
90/80 through the edit form has stored them as their own, and keeps them.

## 5. What is left

A phone on an older build still holds 80/70 in its own row, and pushes them
again with the next settings change (a theme switch is enough). On the server
that puts the invented pair back for that account until the phone updates. It
is the same class of residue every whole-row PUT has; it ends with the update.

## 6. The rule

**A value nobody supplied is null, not a plausible number.** If a field means
"what the user told us", the type must be able to say "they haven't", and
every reader has to decide what to show in that case. A default is acceptable
only where the default *is* the answer (a calorie goal of 2000 is a goal the
app really applies; a starting weight of 80 is not a weight anyone has).

The same rule already runs through `docs/trainer-body-measurements.md` and
`docs/trainer-console-micronutrients.md` ("a measure nobody reported stays
null… never a zero"). This bug is the same mistake on the trainee's own
dashboard.

## 7. How it was checked

- API: 767 tests pass, plus `AClientWhoNeverSavedSettingsGetsARow` now asserts
  a row created by a trainer's targets carries no weights. `dotnet ef
  migrations has-pending-model-changes` reports none.
- Device: `weight_goal_defaults_test.dart` replays Lena (one weigh-in of 68.4,
  no goal: no progress, no completion date) and the card's three states;
  `settings_sync_test.dart` covers a goal cleared on the server and the
  upgrade from 50 (untouched defaults cleared and left clean, a real 80 → 70
  with a weigh-in of 80 kept, the column really NOT NULL before);
  `user_settings_limits_test.dart` covers null in the PUT body.
- `app_database.g.dart` was edited by hand for the two columns, following the
  shape drift generates for the nullable `trainer_targets_json` beside them:
  `build_runner` stalls on the locked toolchain (see
  `docs/trainer-body-measurements.md` §10).
