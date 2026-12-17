# A user's own nutrition goals: macros, and a rest-day set

A user without a coach can now set their own protein, carbs and fat goals in
grams, and, with Pro, a separate set of calorie and macro goals for rest days.
Until now only a trainer could do either: their targets live in server-owned
columns (`docs/trainer-nutrition-targets.md`), and a solo user had a single
calorie goal. The market research (`founder/market-research.md` §4, the
"skeptic") names linking training and food as the only reason to use one app
instead of two, and training-day calories is its first example.

Most of this document is about one problem the feature had to get past. The
settings row is sent whole by every device, including every build that has
already shipped, so a new user-owned field has to survive being overwritten by
code that has never heard of it. The rest is about which set of numbers a day
is measured against, and what changes when the user rather than a trainer owns
them.

Line references are to the commit that introduces this document.

---

## 1. What existed

| | Before | After |
| --- | --- | --- |
| A solo user's calorie goal | `DailyCalorieGoal`, one number for every day | the same column, now the **training-day** calories when a rest-day set exists |
| A solo user's macro goals | none: the Food tab showed each macro as a share of calories | `ProteinGoalG`, `CarbsGoalG`, `FatGoalG` |
| A solo user's rest-day goals | none | `RestDayCalorieGoal` and three `RestDay…GoalG` columns |
| A trainer's targets | nine server-owned columns, replacing the user's goal while set | unchanged; now they replace the user's whole set of goals |
| Which day is a training day | the rule in `docs/trainer-nutrition-targets.md` §4 | the same rule, unchanged |

The shape of the user's goals is the trainer's shape, `NutritionTargets`:
a training-day `DayTargets` (calories plus optional macros) and an optional
rest-day one. The same class decodes both, the same `forDay` picks between
training and rest day, and the same editor fields (`DayTargetsFields`,
`DayTargetsGroup`, moved out of the console's sheet into
`lib/core/widgets/day_targets_fields.dart`) edit both.

## 2. Why the trainer's columns couldn't be reused

The obvious shortcut was to let a user with no trainer write the
`Trainer…Target` columns: the whole pipeline already exists for them, and the
phone, the console and the check-in all read them. But those columns are
server-owned for a reason. The user's PUT never names them, the pull writes
them even over a row with an unsent edit, and they are cleared whenever a
relationship ends. A user's own goals need the opposite of each of those
rules. They are pushed. A pull must not overwrite an unsent edit. And they have
to survive a trainer arriving and leaving: while a trainer's targets are set,
the user's own goals wait underneath, and they come back when the trainer
clears theirs, exactly as `DailyCalorieGoal` always did. One set of columns
can't be owned by both parties, which is the lesson of
`docs/trainer-nutrition-targets.md` §9 read the other way round.

So the user's goals are seven new user-owned columns
(`FitTracker.Api/Models/UserSettings.cs`, migration `OwnNutritionGoals`), all
nullable, all read and written only through `NutritionTargets.ReadGoals` and
`WriteGoals`. The training-day calories get no eighth column: they **are**
`DailyCalorieGoal`. Every screen that already writes the calorie goal alone
(onboarding, "Calculate & save", the Settings field, and Apply without a
rest-day set) therefore keeps writing the training-day calories, and nothing
has two copies of the same number to disagree about.

## 3. On the wire: one object, present or absent

`docs/adr/0001-settings-goals-travel-as-one-object.md` records the decision;
this is the reasoning behind it.

`PUT api/UserSettings` is a whole-row replace. Every device with an unsent edit
sends every user field (`UserSettingsLimits.requestBody`). That includes every
build in the Play store today, and none of them knows the new columns. If the
new fields were siblings of `DailyCalorieGoal` and a missing one meant "no
goal", this would happen:

```
web (new build)       sets 170 g protein and a 2100 kcal rest day → server stores them
phone (old build)     user switches to dark theme → PUT without the new fields
server                protein: null, rest day: null — gone
```

Nothing fails. The web shows the goals until its next pull, then they vanish.
The repository's existing rule for this (`docs/logged-set-sync.md`: a field an
older client doesn't send is nullable, and null means "leave it") keeps them
safe, but then a user can never clear one macro, because "no carbs goal" and
"an old build that doesn't know carbs" arrive as the same null. The first plan
for a single rest-day calorie value used `0` as "clear". Once macros joined, 0 g
carbs became a real goal, and the sentinel stopped working.

The answer is to send all of them as one object, `goals`, in the
`NutritionTargetsDto` shape:

- **Present:** it replaces all seven columns, and `trainingDay.calories` is
  written into `DailyCalorieGoal`. A macro left out, or `restDay: null`, clears
  that value.
- **Absent:** every older build, and any device that has never held goals
  (below). The seven columns stay as they are, and only `DailyCalorieGoal`
  changes, as it always did.

`UserSettingsRepository.UpsertAsync` takes the object as its own parameter, so
nothing can write the columns by accident while copying the user's other fields.
The response and the changes feed carry `goals` too, built by the same `ToDto`.
Older builds ignore it.

## 4. On the device: one pushed column, sent only once it's held

The device keeps the user's goals in one nullable text column,
`user_settings.own_goals_json` (schema 52), in the same JSON shape as
`trainer_targets_json`. Unlike the trainer's, it is a **pushed** column: it is
listed in `sync_triggers.dart`, so saving it marks the row dirty, bumps
`local_rev` and wakes a push, like the calorie goal beside it.

Three details keep it from fighting the rules above.

**The calorie goal is the authority for the training-day calories.**
`NutritionTargets.ownGoals(stored, calories)` decodes the column and always
takes the training-day calories from `daily_calorie_goal`, never from the JSON.
Older screens write the calorie goal alone. Without this, the JSON's copy would
go stale after the first "Calculate & save", and the next push would send the
stale number back as `goals.trainingDay.calories`, undoing the user's own change.

**`goals` is sent only when the column is not null.** A phone that has never
held goals, such as a fresh install or a build just upgraded, has a null
column. If its next theme switch sent `goals: {trainingDay: {calories}}`, it
would clear every macro another device had saved. With the column null, the
push leaves `goals` out, and the server keeps what it has.

**The pull takes `goals` only into a clean row,** like every other user field.
A dirty row keeps its unsent edit for the push. That raised an old problem
(`docs/sync-architecture.md` §37): the server stamps a row only when a value
actually changes, so a push that writes back what the server already holds
leaves nothing in the feed, and the server's copy that the pull skipped never
arrives. For the settings row this was always true of the theme and the name,
and nobody noticed. With goals it would lose real data: set macros on the web
while the phone has an unsent theme switch that changes nothing, and the phone
never learns of them. So the dirty branch of `_pullUserSettings` now calls
`_holdBack('settings', '')`. The settings are remembered in `sync_refetch` in
the same transaction as the cursor and read once more after the push, as meals
and workouts already were. `_stillUnsent` used to answer "never unsent" for the
settings, because the only thing a re-read had to deliver was the trainer's
targets, which the pull applies whatever the row's state. It now answers from
the row's `sync_status`, like any other root. The trainer's targets still
arrive through the dirty branch without waiting.

**The upgrade gap** is schema 48's (`docs/trainer-nutrition-targets.md` §3)
over again. A phone on the previous build pulls settings that already carry
`goals`, ignores the unknown property, and moves its cursor past them. The
schema-52 migration records `('settings', '')` in `sync_refetch`, so the next
pull reads `api/UserSettings` once. Clearing the cursor instead would download
the whole account on every upgraded phone (`docs/mobile-data-usage.md`).

## 5. Which set a day is measured against

There is now one more source of numbers, so the rule is written in one place on
each side and named:

> **In force** is the trainer's targets when set, **whole**, and otherwise the
> user's own goals. A day's target is the in-force set's training-day or
> rest-day half.

`NutritionTargets.InForce` on the server and `UserGoalsProvider.inForce` on the
device are that rule. `EffectiveFor` and `targetFor` take a day from it, and
nothing else picks between the two sources. "Whole" matters in one case: a
trainer who set one target for every day, over a user who had a rest-day set.
Mixing the trainer's training day with the user's rest day would hold the user
to a plan neither of them made, so the trainer's single set applies every day.

The question "is today a training day?" costs a query, and it is asked only
when the answer can change something: when the **set in force** has a rest-day
half. That gate used to read `TrainerTargets?.RestDay != null` in three places
(the console's nutrition summary, the check-in calculator and the progress
screen), and each would have gone on ignoring a user's own rest-day goals,
compiling and passing every test. All three now ask `InForce`, and the device's
`isTrainingDay` gate asks `inForce.hasRestDay`.

The console is the reason this matters beyond the phone. A client with their
own rest-day goals and no trainer targets is measured against them in the
console's ring, its seven-day bars and the weekly check-in's "days on target".
Without that, the phone would say "on target" for a rest day that the console
draws red. The summary also carries the client's `goals`, and the trainer's
editor starts from them when no targets are set, so a trainer begins from what
the client already eats towards instead of from 2000 kcal.

## 6. What a training day is, for someone with no coach

The rule is unchanged (`docs/trainer-nutrition-targets.md` §4): a session in the
current programme whose workout has an exercise it hasn't retired, whether
completed or skipped. It was written for a trainer's client, whose Cycle decides
every day in advance. A solo user on Free choice, or with no plan, has no
session on a day until they put one there. Their day therefore **starts as a
rest day and becomes a training day once a workout exists**: breakfast is
measured against the rest-day goal, and the target rises once they start a
session.

A second rule ("my training weekdays") would have avoided that, at the cost of
two definitions of a training day for the phone and the console to keep in
step. The switch is shown rather than avoided. Whenever the set in force has a
rest-day half, the Food tab and the dashboard show "Training day" or "Rest day"
beside the target (`TrainerTargetsNote.forGoals`, without "Set by your trainer"
when the goals are the user's own). The switch's subtitle in the goals sheet
says what counts as a training day.

## 7. What Pro buys, and what lapsing does

Macro goals for every day are free. MyFitnessPal and Yazio give them away, and
charging for them would weaken the free app against both. The rest-day set is
Pro, because it is the part that links training and food. In the goals sheet,
a free user who turns the rest-day switch on is taken to the paywall
(`openPaywall`), and the paywall lists it (`paywallFeatureRestDayGoals`).

The API never refuses a rest-day set for lack of Pro. A settings row the API
refuses stays dirty on the phone and holds back every settings pull
(`docs/trainee-screens-audit-2026-10.md`, "After the review"). When Pro lapses,
a set already saved keeps applying and stays visible. Its fields are disabled,
and turning it off is always allowed. This is the body-measurements precedent
(`docs/trainer-body-measurements.md`): what a user has is never taken away. The
alternative, ignoring the set while unentitled, would need the server's
`EffectiveFor` to know the client's entitlement, and it would quietly change
the targets of every logged day the moment a renewal failed.

## 8. Apply, with two goals

The adaptive estimate produces one number: the average daily intake the weight
trend says to eat. With a single goal, "Apply" writes it. With a rest-day set,
writing it into the training-day goal would leave the weekly average below the
estimate by however many rest days there are, which is the opposite of what the
user asked for.

`NutritionTargets.shiftedToAverage` moves both calorie goals by the same
amount, so that the estimate's own window of `AdaptiveTdeeService.windowDays`
days, split into the training and rest days it actually had (`trainingDaysIn`),
averages to the estimate. The gap between the two goals stays as it was,
neither goal goes below `kMinimumCalorieTarget`, and the macros are left alone.
The existing "macros add up to …" line flags them if they no longer match the
calories. When the floor bites, the average ends up above the estimate. That is
deliberate: the floor exists because a lower target is advice nobody should
take unsupervised (`docs/legal-compliance-eu-de.md` §13). The snackbar names
both new numbers. `test/nutrition/own_goals_apply_test.dart` pins both the
shift and the floor.

## 9. The screens

- **Settings:** under the calorie goal field is a "Macro and rest-day goals"
  row showing the current set. It opens `OwnGoalsSheet`, which has the same
  fields, the same rest-day switch (pre-filled from the training day) and the
  same macro-kcal line as the trainer's sheet, from the shared widgets. Saving
  writes the calorie goal too, so the field above is refreshed when the sheet
  closes. While a trainer's targets are set, the row isn't shown and the
  read-only targets stand in the field's place, as before.
- **Onboarding** still saves one calorie goal. It runs before anyone has Pro,
  and a longer first run is a worse trade than setting macros later.
- **Food tab and dashboard:** they already showed grams against a target's
  macros, so a user's own macro goals appear there with no new code.

## 10. Why nothing would have caught these

- **An old build's PUT erasing a new field.** It needs two devices on two
  builds, in the right order. Every test here runs one build.
- **A device sending an empty `goals` over another device's.** It needs a
  device that never held goals, and the tests make their goals on the device
  they test.
- **A stale JSON copy of the calorie goal.** It needs an older screen to write
  the goal after the new one did. Both write paths are correct on their own.
- **The three `TrainerTargets?.RestDay` gates.** Each compiled, and each was
  right for the only case it was written for. They were found by reading every
  caller of `EffectiveFor`, not by a failure.
- **The skipped settings copy that never comes back.** It needs a pull during
  an unsent edit, followed by a push that changes nothing. That shape had been
  present for the theme since schema 46 without anyone noticing.

The general lesson is the one `docs/trainer-nutrition-targets.md` §9 ends on,
seen from the other side. When a row is written whole by code that ships and
then stays installed, a new field on it is not just a new column: it is a
promise that every old writer leaves it alone. The type system can't express
"absent", and a test can't run last year's build, so the promise has to be
built into the shape of the request, where an old client physically cannot
reach the new field.

## 11. Open, and not checked

- **Data export:** the device's export (`data_exporter.dart`) has never included
  settings, so the goals aren't in it either. Adding a settings sheet is a
  GDPR Art. 20 question that covers every settings field, not only these, and
  it is left for its own change.
- **Not checked in a running app:** the goals sheet at 360 dp in German, the
  paywall from the switch, and a two-device round trip against a real API. The
  server's round trip is pinned by `OwnNutritionGoalTests`. The device's push
  and pull were checked by reading the code, not by a test of their own.

## 12. How it was checked

- **Server:** the whole suite passes, including two new tests in
  `OwnNutritionGoalTests`. One checks that a PUT without `goals` leaves them
  and that a PUT with `goals` replaces them all. The other checks that, with no
  trainer targets, the console measures a rest day against the client's own
  rest-day goals. `dotnet ef migrations has-pending-model-changes` reports none.
- **Device:** `flutter analyze` reports no errors. The whole suite passes
  (1188 tests, the new Apply test among them) apart from the three chat-crypto
  files, which fail the same way without this change wherever
  `webcrypto:setup` hasn't been run.
- **Not checked:** the Settings sheet and the Training day / Rest day labels
  were not looked at in a running app (360 dp, German), nor the paywall step,
  nor a round trip between two devices or in a browser. Do those by hand
  before release.
