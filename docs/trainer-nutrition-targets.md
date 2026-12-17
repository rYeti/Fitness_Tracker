# Trainer nutrition targets and sent meal templates

> A user without a coach can now set the same shape of goals for themselves,
> as user-owned columns beside these: `docs/own-nutrition-goals.md`. Where
> this document says "the client's own calorie goal", read "the client's own
> goals"; the trainer's targets replace them whole while set.

A trainer can now set a client's calorie target and protein, carbs and fat
targets in grams, optionally with a separate set for rest days, and can send a
client a copy of one of their own meal templates. This document is about how
that was built and why. Very little of it is a new screen. Most of it is about
where a value the trainer owns can live on a row the client owns, what "a
training day" means when the app has no such concept, and the three ways a
correct-looking design would have lost the trainer's change without any error.

Line references are to the commit that introduces this document.

---

## 1. What existed, and what didn't

Before this change exactly one nutrition goal existed anywhere: the client's own
`DailyCalorieGoal`, an `int` on `UserSettings` (`FitTracker.Api/Models/UserSettings.cs`),
mirrored in the device's `user_settings.daily_calorie_goal` and edited in
Settings, in the onboarding questionnaire, and by the adaptive-TDEE "Apply"
button on the progress screen. No protein, carbs or fat target existed on the
server, on the device or in the console. The percentages the Food tab showed
under each macro were shares of the *calorie* goal (`totalProtein * 4 /
calorieGoal`), not progress towards a macro target. The Trainer Console read the
client's own goal for its calorie ring and all seven trend bars, and had no
meal-template features at all.

So the feature needed three new things:

| Need | Where it lives |
| --- | --- |
| The trainer's targets, per client, for every day or for training and rest days | Nine server-owned columns on the client's `UserSettings` row; one JSON column on the device |
| Which target applies on a given day | `NutritionTargets.EffectiveFor` on the server, `NutritionTargets.forDay` + `UserGoalsProvider.targetFor` on the device |
| A template the trainer sends | A copy in the client's `MealTemplates`, marked `SentByTrainerId` |

## 2. Why the trainer's target can't be written into the client's goal

The obvious design is the one the request describes: the trainer sets the
client's calorie goal. `PUT api/TrainerConsole/{clientId}/nutrition-targets`
loads the client's settings row and writes `DailyCalorieGoal = 2600`. The
interceptor stamps the row, the changes feed carries it to the client's phone,
and the phone shows 2600. It compiles, it passes a test that sets a goal and
reads it back, and it loses the trainer's value the next time the client
changes their theme.

The reason is in how settings sync. The device sends its settings row **whole**:
`BodySync.syncUserSettings` PUTs every user field whenever the row is dirty, and
`UserSettingsRepository.UpsertAsync` copies all ten fields onto the stored row.
That is last-writer-wins at row level. So:

```
trainer  PUT nutrition-targets   → server: DailyCalorieGoal = 2600
client   switches to dark theme  → device row dirty (goal still 2100 locally)
device   PUT api/UserSettings    → server: DailyCalorieGoal = 2100, ThemeMode = dark
```

Worse, if the device's pull and push interleave — the pull applies a clean row,
but the user changed the theme before the pull ran — the pull skips the server's
copy (`_pullUserSettings` leaves a dirty row alone) and the push sends the old
goal back. Nothing fails. The trainer's console simply goes back to showing 2100
after the client's next trip to Settings.

Field-level merging would fix that, but the settings endpoint has no concept of
"fields this caller didn't mean to change". Old app versions will keep sending
the whole row for as long as they're installed, so the server can't learn to
tell a deliberate goal change from a stale one.

**The fix is to not share the field.** The trainer's targets are separate,
server-owned columns on the same row: `TrainerTargetsSetById`,
`TrainerCalorieTarget`, `TrainerProteinTargetG`, `TrainerCarbsTargetG`,
`TrainerFatTargetG`, and the four `TrainerRest…` equivalents
(`UserSettings.cs:53-94`). The client's PUT never names them — not the request
DTO, not `UpsertAsync`, not any app version past or present — so no client write
can reach them. The client's own `DailyCalorieGoal` stays exactly as it was
underneath, which turns out to be what you want: when the trainer clears the
targets, or the relationship ends, the client gets their own goal back rather
than whatever the trainer last typed.

### Why on `UserSettings`, and not a table of its own

A `TrainerNutritionTarget` table keyed by `(TrainerId, ClientId)`, like
`TrainerNutrientPin`, was the alternative. It would have needed:

- a new synced root, with `UpdatedAt`, a tombstone on delete, a place in the
  changes feed, a `DataAreas` row, an apply method on the device, a hold for a
  dirty copy and a case in `_goneElsewhere` (`docs/sync-architecture.md`, part
  three's checklist for a new root); **or**
- a separate read like the nutrient pins' `GET api/TrainerClient/my-nutrient-pins`,
  which works online and has nothing to show offline — and the calorie goal is
  on the dashboard, which must render with no network.

On the settings row, all of that already exists. A trainer's EF write to the
client's row is stamped by the interceptor, recorded in the `nutrition` area, sent
to the trainer's console as `ClientDataChanged`, and answered on the client's
phones by a `sync_requested` push. The targets reach the device in the changes
feed answer it already reads (`UserSettingsResponseDto.TrainerTargets`, built by
the same `ToDto` that serves the feed and `GET api/UserSettings`). Old apps
ignore the unknown property.

## 3. The device: a server-owned column on a synced row

On the device the targets are one nullable text column,
`user_settings.trainer_targets_json` (schema 48), holding exactly the
`trainerTargets` object the server sent. One column rather than eight because it
is only ever replaced whole, and because the drift code generator can't run on
the current Flutter SDK (its pinned analyzer predates the SDK's own syntax), so
`app_database.g.dart` was extended by hand. One nullable text column is about
forty lines of generated code to get right, and eight would have been several
hundred.

Two rules make a server-owned column safe on a row the device pushes.

**It is not a pushed column.** The sync triggers are generated from the list in
`lib/core/sync/sync_triggers.dart`, as `AFTER UPDATE OF <those columns>`. The
targets' column is not in that list, so writing it never marks the row dirty,
never bumps `local_rev`, and never wakes a push. The push body
(`UserSettingsLimits.requestBody`) names its fields explicitly, so it never
carries the targets either.

**The pull writes it even over a dirty row.** This is the one that's easy to get
wrong by following the existing pattern. `_pullUserSettings` used to return the
moment it saw a row with an unsent edit: the push sends the edit, and the server
then holds this device's values. That is right for the user's own fields. For the
trainer's, it loses them:

```
pull #1  answer has settings (trainer just set targets), cursor → T1
         local row is dirty (theme switch not sent yet) → whole answer skipped
push     PUT api/UserSettings → the server's row now changes, stamped T2
pull #2  answer has settings again (changed at T2) → targets arrive
```

That looks like it heals. It doesn't when the push changes nothing. The server
only stamps a row when a value actually changes, and a theme switched to dark and
back to light before the push is a dirty row whose PUT writes what the server
already has. Then there is no stamp, and no pull #2 that brings the settings
again. The cursor has moved past T1, and the targets never arrive. This is the
same shape as `docs/sync-architecture.md` §37, the "skipped server version that
never comes back".

So the dirty branch now writes `trainer_targets_json` alone, under `untracked`,
without touching `sync_status` (`body_sync.dart`, `_pullUserSettings`). A
server-owned field has no local edit to protect, so there is nothing to hold it
back for. And only an answer that *names* the key writes it. An answer without
`trainerTargets` (an older server) says nothing about the targets, and `null`
means "cleared".

### The upgrade gap

There's one more way to lose them. A phone still on the previous release pulls
settings that already carry a trainer's targets, ignores the unknown property,
and moves its cursor past them. After the upgrade nothing re-sends those
settings until they change again on the server. The schema-48 migration
therefore records a `sync_refetch` row `('settings', '')`. `_readHeldRoots` reads
`api/UserSettings` once on the next pull, `_applyReread` hands the answer to
`_pullUserSettings`, and the row is forgotten. `_stillUnsent` answers "no" for
settings unconditionally, because the pull applies the targets whatever state the
row is in. The alternative, clearing the cursor, would download the whole account
on every upgraded phone (`docs/mobile-data-usage.md`).

## 4. What a "training day" is

The app has no concept of a training day. It has scheduled workouts. The trainee
app's cycle plans schedule a literal workout called **"Rest Day"** with no
exercises (`create_view.dart`), a trainer's plan schedules nothing at all on a
rest day (`ScheduleClientPlanAsync`), and a plan the client moved off keeps every
date it ever scheduled, forever (`docs/trainer-session-review.md`).

The rule, the same on both sides:

> A day is a training day when it has a session **in the client's current
> programme** whose workout has **at least one exercise it hasn't retired**.
> Completed or skipped makes no difference.

Each clause rules out a specific wrong answer:

| Clause | Without it |
| --- | --- |
| current programme | A plan the client left two months ago makes every one of its old weekdays a training day. Reuses `ScheduledWorkoutRepository.InCurrentProgramme`, which `docs/trainer-console-loading.md` says exists in exactly one place. |
| at least one exercise | The cycle plan's "Rest Day" session counts as training. |
| not retired | A workout whose only exercise was swapped out still counts. |
| completed or skipped doesn't matter | A skipped session flips the day to a rest-day target after the fact, and the client's diary changes under them. The plan sets the target, not how the day went. |

Matching the name "Rest Day" would have been shorter, and wrong: a name is not an
identity (`docs/sync-architecture.md`), the name is English-only, and a
user can call a real workout anything.

The server's half is `IScheduledWorkoutRepository.GetTrainingDaysAsync`, one
query for the console's whole seven-day window, bucketed through
`ClientDayWindow` because a session's date is a day marker stored as an instant
(`docs/trainer-console-session-dates.md`). It only runs when the trainer set
rest-day targets, because otherwise the answer can't change anything. The device's
half is `ScheduledWorkoutDao.trainingDaysIn`, SQL against local midnights, with
`isTrainingDay(day)` as one day of it — one query whether it answers a day or the
Progress screen's whole range, so the rule exists once on the device. The two are
pinned by matching test cases (`TrainerNutritionTargetTests.ARestDayIsMeasuredAgainstTheRestDayTarget`
and `test/nutrition/training_day_test.dart`).

"Change both or neither" has exactly two clauses worth knowing, because the first
draft got both wrong in different directions:

- **A plan id with no plan row.** The first draft counted it as the current
  programme (`wp.id IS NULL`), on the thought that a missing plan means "no plan".
  The server's foreign key is `ON DELETE SET NULL` and the device nulls
  `workout_plan_id` when it deletes a plan, so a non-null id with no row behind it
  can only be a dangling reference, which the server's `WorkoutPlan.IsActive` does
  not count. The device now doesn't either.
- **A session deleted here and not yet pushed** (`sync_status = 3`). The device
  ignores it and the server, which can't know of it, still counts it. This is the
  one intended difference, and it is lag, not drift: the app goes by what its user
  has just done, the console catches up when the delete syncs (and is told, by
  `ClientDataChanged`), and a session scheduled here and not yet pushed differs the
  same way the other way round. Counting it on the device would make the app wrong
  for its own user until the sync ran. Both doc comments say so, and a test pins it.

## 5. Which target applies: one rule per side

`NutritionTargets.EffectiveFor(settings, trainingDay)` (`FitTracker.Api/Nutrition/NutritionTargets.cs`)
is the only place the server decides what a client is held to: the trainer's
training- or rest-day targets when set, otherwise the client's own calorie goal
with no macro targets (and the same 2000 kcal default the app shows when the
client never saved settings, the bug `UserSettings.DefaultDailyCalorieGoal`
exists for). The console's ring, `ClientNutritionSummaryDto.DayTargets` and every
trend bar's `Goal` go through it, so a rest day's bar is measured against the
rest-day target and is not drawn red for coming in under the training-day one.

On the device, `UserGoalsProvider.targetFor(trainingDay:)` is the same rule, and
`calorieGoal` stays what it always was: the user's **own** goal, which is what the
Settings field edits. The display sites changed from `calorieGoal` to
`targetFor(...)`: the Food tab's summary, the dashboard's calorie bar and the
progress chart's goal line. Nothing flags a site that was missed: the progress
chart read `calorieGoal` too, and would have gone on drawing the user's own goal
under a trainer's target, compiling and passing every test.

The progress chart then repeated the same mistake one level down. Its first fix
took the training-day target for the whole range, "because a single reference line
over several days can't be both" — which counted a 2000 kcal rest day as off target
and drew the line at 2600 for it, on a screen whose neighbours (the console's bars,
the Food tab, the dashboard) measured that same day against 2000. A rule that says
"each day against its own target" has to be applied to every day, so Progress now
asks `trainingDaysIn` once for its range and takes each day's goal from it: a
stepped goal line, `daysOnTarget` per day, and for the weekly view the mean of the
goals of the days the weekly average is of. With no separate rest-day targets
nothing is asked and the line is flat as before.

### When the day's kind is looked up

`UserGoalsProvider.isTrainingDay(day)` is the only way a screen asks, and it
answers `true` without touching the database unless the trainer set separate
rest-day targets. The first draft ran the query on every Food-tab load (every day
switch, food change and pull) and the dashboard's, for everyone, and kept an unused
`targetForDay` that duplicated the same gate inline. Both screens had asked
unconditionally because of a real ordering problem: after a pull the goals provider
was reloaded without being awaited, so a rest-day target that had just arrived
wasn't in memory when the screen decided whether to ask. The fix is at the cause:
`_pull` in `main.dart` awaits the goals reload (a local read, never waiting on
`mounted`) before it refreshes the screens, and refreshes Progress too.

`calorieGoal` was left meaning "the user's own goal" on purpose. Redefining it as
"the effective goal" would have turned every existing caller that *writes* it back
(`saveCalorieGoal(calorieGoal)` after a calculation) into one that copies the
trainer's number into the user's field. That copy is exactly the problem §2 avoids.

## 6. "Locked while set"

The client can't change their goal while their trainer sets it, but nothing on the
server refuses a client's goal change, and nothing needs to. The effective goal is
the trainer's whenever one is set, so a client who saves their own goal (an old app
version can) changes only their fallback. The lock is therefore UI only, and it
only explains and hides:

- Settings shows the targets read-only in place of the calorie field, with a
  "Set by your trainer" note. "Calculate & save" is not offered, and "Save" saves
  the profile without writing the goal. The profile fields on the same form stay
  editable.
- The progress screen's adaptive-TDEE "Apply" is replaced by the note, because
  applying the estimate to a goal nobody is held to would do nothing visible.
- The onboarding questionnaire still saves the computed goal as the client's own
  and says why it isn't the one in force.

When no settings row exists the provider goes back to nothing, not to "whatever it
last held". `loadCalorieGoal` used to assign only `if (settings != null)`, so after
sign-out emptied the table and reloaded it, the next account — one whose settings
the server doesn't hold yet — saw the previous account's targets, goal and name,
with the calorie field locked to a trainer who isn't theirs, until the app was
restarted. It is the same shape as the provider-reload rule in
`docs/test-phone-findings-2026-10.md` §8.1, from the other side: a reload has to be
able to clear, not only to fill.

`TrainerTargetsNote` is the one widget for that note (icon plus words, never colour
alone), shown on the Food tab and the dashboard too, with "Training day" or
"Rest day" after it when the targets differ between the two.

### Ending the relationship ends the targets

Targets set by a trainer who is no longer the client's trainer would lock the
client to someone who can no longer see them. They are cleared **in the same
save** as the relationship change, through the change tracker so each client's
settings are stamped and their phones told:

- `TrainerClientRepository.AcceptInviteAsync`, when accepting a new trainer
  revokes the old one;
- `RemoveRelationshipAsync`, by either party;
- `UserRepository.DeleteUserAsync`, when the trainer deletes their account and the
  relationship rows go with it, without passing through either of the above.

All three use `NutritionTargets.ClearWhereAsync`, which loads the rows and clears
them in memory. It doesn't use `ExecuteUpdate`, which would bypass the interceptor
and need `TouchWhereAsync` to be seen (`docs/sync-architecture.md`).

### The one console write without the licence filter

`RequireEntitledLicenceFilter` makes the console read-only when a trainer's licence
lapses. It is on the PUT and on the template send, and deliberately **not** on
`DELETE nutrition-targets`. The trainee app has no way for a client to end the
relationship themselves, so a lapsed trainer who couldn't clear the targets would
leave a client locked to them indefinitely, and `docs/trainer-licensing.md`'s rule
is that clients did nothing wrong. Taking something away from a client is never
what that filter exists to stop. `TrainerNutritionTargetTests.OnlyTheWritesThatGiveSomethingNeedALicence`
pins which action carries it.

## 7. The console's editor

`NutritionTargetsSheet` holds calories and the three macros for one day, a switch
for "Different targets on rest days" that reveals a second group (pre-filled from
the training day, since the common case is "the same, fewer carbs"), and a line
under each group giving the kcal the macros add up to (`DayTargets.macroCalories`),
with a warn `StatusBadge` beyond 10%. Nothing forces the four numbers a trainer
types to agree, and the client will see all of them. The warning makes a mismatch
visible before it's saved without refusing a deliberate one.

The write follows the console's rules for a write that carries the whole state
(the nutrient pins are the precedent):

- **One at a time.** `NutritionProvider.saveTargets` returns early while one is in
  flight, and the Save button waits on `savingTargets`.
- **Nothing optimistic.** The card keeps showing what the server confirmed until
  the server answers, so a failure has nothing to put back. The sheet stays open
  with what was typed and says why.
- **Applied only to the visit it was made in.** A client generation, bumped by a
  load for another client, as the Workout Builder's `_write` does. A write that
  answers after the trainer moved on finishes silently, and its error is not shown
  on the next client (`nutrition_targets_test.dart`, "a targets write answered
  after a switch…").
- **A lapsed licence is named.** A 402 becomes `ConsoleError.licenceLapsed`, not
  "could not save", because retrying can't help.

On success the summary is read again with `keepShown`, because the ring, the
day's macro targets and the trend bars all follow from the targets.

The plan said the write buttons would be disabled when the licence is read-only.
The Nutrition pane has no licence state (only the Dashboard does), and every other
console write relies on the server's 402. So this one does too, with a specific
message, rather than threading a second copy of the licence into one pane.

## 8. Sending a meal template

The first version of this feature listed the trainer's **own diary templates**
(`GET api/MealTemplate`, the table the trainee app syncs) and sent a copy of one.
That was wrong for a trainer who doesn't track food: they had nothing to send and
no way to make anything from the console. §10 is the story. What stands now:

**The console has its own library.** `TrainerMealTemplate` is one row per meal per
trainer (`TrainerId` with a cascade foreign key), served by
`api/TrainerConsole/meal-templates` (`TrainerMealTemplateController`): `GET`, `POST`,
`PUT {id}`, `DELETE {id}` and `POST {id}/send {clientId, id}`. Writes carry
`RequireEntitledLicenceFilter`, the read doesn't, and every row is loaded by id
**and** `TrainerId`, so another trainer's id answers 404. A meal is one document: the
request is the existing `MealTemplateRequestDto` (so the library can never hold a
value the client's copy would later be refused for) and the items are stored as one
JSON column (`ItemsJson`), because they are only ever read and replaced whole. Each
item's `ExtendedNutrientsJson` stays the opaque string it is everywhere else.

**The editor is the trainee app's own form.** `CreateMealTemplateScreen` and
`EditMealTemplateScreen` take an optional `onSave` that replaces the save into the
device's templates and answers an error message or null; the console passes one that
writes to the library. Foods are added through the same `FoodAddScreen` the trainee
uses (verified foods, OpenFoodFacts, custom foods). The console's sheet
(`SendMealTemplateSheet`) lists the library with New / Edit / Delete (behind a
confirmation) and Send per row, and still stays open after a send.

**A copy, never a reference.** The client's app can only use rows it owns
(`docs/trainer-workout-builder.md` makes the same rule for exercises).
`MealTemplateService.SendCopyAsync(MealTemplate source, …)` builds a new template for
the client with new items from whatever source it is given: the old id-based overload
loads a stored template and calls it, the library builds an unsaved one from its
document. The copy carries `SentByTrainerId` (no foreign key, like
`Workout.AssignedByTrainerId`), exposed as `bool SentByTrainer`. The client can edit
or delete it like any of their own, and editing or deleting the library meal later
reaches no copy. There's no 403 on delete, unlike a trainer-assigned workout,
because the device's template push counts a 403 on DELETE as done and would forget
the delete with the template still on the server.

**Idempotent by id, on both writes.** A create or a send whose answer is lost is
retried by a trainer who can't tell whether it worked
(`docs/trainer-console-duplicate-rows.md`). The editor mints the library meal's id
when the form opens, so a second tap on Save after a timeout names the same meal
(`ClientIds.CreateOrResolveAsync`; a library meal isn't a synced row, so nothing
tombstones it). The console mints a copy id per template for a send and keeps it
until a send succeeds, so a retry names the same copy — but only after a failure
that may have created it: no answer at all (a timeout, a dropped connection) or a
5xx. After any answer that says it never will — a 400, a 404, a 409, a 402, and above
all a **410**, which is what the server answers when the client has since deleted
that very copy — the id is dropped, so the next tap starts afresh. A second tap while
a send is in flight is its own outcome (`TemplateSendAlreadySending`), not a `null`
the caller reads as success. The server resolves a retried send with a callback that
returns the existing copy **unchanged**; re-applying the source would overwrite
whatever the client had edited since.

**The old endpoint stays.** `POST api/TrainerConsole/{clientId}/meal-templates
{templateId, id}` still sends a trainer's diary template, for builds that shipped
with the first version. The console no longer calls it.

On the device, `sent_by_trainer` is stored in the template blob, always written
true or false so `applyFromServer`'s merge can't keep a stale one, and preserved
by `updateTemplate` beside the sync bookkeeping, because the edit screens rebuild
the map from the template's fields and would drop it. Template cards show "From
your trainer". The free plan's template limit (three then, ten since 2026-12-17), which was written out twice
as `all.length >= 3`, is now `MealTemplateRepository.canCreateOnFreePlan`, which
counts only the user's own: a trainer's three templates shouldn't use up a free
client's room to make their own.

## 9. Why nothing would have caught these

None of the failure modes above is a type error, and none fails a test that
writes a value and reads it back:

- A trainer value in a user-owned, whole-row field is lost on the client's next
  unrelated edit. It needs a second writer, in the right order, to show up.
- A pull that skips a whole row because part of it is dirty loses only the part
  the device doesn't own, and only when the push that follows changes nothing on
  the server.
- An upgraded phone misses only the targets set while it was on the old version.
- A training-day rule that matches by name is right in English and for every
  workout not named "Rest Day".
- A relationship that ends without clearing the targets leaves nothing wrong on
  the trainer's side, which is the side anyone tests from.
- A provider that reloads only when there's something to load keeps the last
  account's values after sign-out, and every test signs in once.
- A helper written for a call site and then inlined at it (`targetForDay`) isn't
  caught by the compiler, only by someone noticing that nothing calls it — and the
  inlined copies had already stopped agreeing with it.
- A rule applied to some of the places it governs (the Progress goal line) is wrong
  only where someone looks at that screen with rest-day targets set.

The general lesson is about **ownership of fields, not rows**. Sync code in this
repo reasons about rows (dirty, clean, held back, re-read), and that is right as
long as one party owns the whole row. The moment a second party owns part of a
row, every row-level rule needs asking again for that part: who can write it, who
sends it, whether "held back" applies to it, and what happens to it when the
second party goes away. Here the answers are: only the server, nobody, never, and
it goes with them.

## 10. The meal library: a second kind of "the trainer's template"

The first send sheet read `GET api/MealTemplate`. It compiled, it passed a test that
created a template as the trainer and sent it, and it worked for every trainer who
had tracked food themselves. The request that undid it was one sentence: what if the
trainer doesn't have a normal training account and isn't tracking calories? Every
trainer is also a ForgeForm user, so nothing *failed* for them. The sheet simply
said "Create one in the ForgeForm app", pointing a trainer who never opens that side
of the app at a screen they have no reason to know. The compiler couldn't flag it,
and no test could, because the tests built the trainer's templates through the very
service the sheet read: the feature's input and its only source of test data were the
same table.

The tempting fix is to let the console create rows in that table too. It would work,
and it would be a second leak. `MealTemplate` is a synced root (changes feed,
tombstones, the `nutrition` area), so a meal the trainer built for a 60 kg client
would sync down to **their own phone**, sit in their food diary, and count towards
their free plan's template limit. A discriminator column on the same table would mean
filtering the feed, `GET api/MealTemplate` and the change interceptor: every existing
query learning about a second kind of row, which is exactly how
`GET api/WorkoutPlanTemplate` once listed every trainer's programmes to every user
(`docs/trainer-programme-library.md` §3). So the library is a table of its own,
unsynced, like the programme library, and a send copies from it into the client's
`MealTemplates` the way an assign copies a programme into a plan.

Two smaller decisions that aren't visible in the diff:

* **One JSON column for the items.** A child table would have needed its own
  replace-on-update logic (the personal template repository's comment explains the
  tracking trap that took), an ordering rule and a migration, for rows nothing ever
  queries. The cost is that the items are not relationally constrained, which is why
  they are validated by the shared request DTO on the way in.
* **The trainee form with a save callback, not a console copy of it.** A copied form
  is a second place that has to learn about batch weight, micronutrients and the
  meal categories; an injected `onSave` is ten lines. The callback answers an error
  *message* rather than throwing, so a raw exception can't reach a trainer.

The lesson is about **test data and its source**. When a feature reads a collection
that its own tests also populate through the same path, the tests prove the plumbing
and nothing about whether a user can ever fill the collection. Ask, for every list a
screen shows: where does a user of *this* screen put the first row?

## 11. "Workout done" beside "Rest day" on the dashboard

The founder pack's browser run (D7) saw the trainee dashboard say, at the same time,
that today's workout — *Full Body A* — was done, with a green check, and, under the
calorie ring, "Set by your trainer · Rest day". Both were read from the same device
database a few milliseconds apart. They disagreed because they were answering "what
is today?" with two different rules.

| | Today's workout card | Greeting's "Training day / Rest day" |
|---|---|---|
| Query | `getScheduledWithDetailsForDate(now).firstOrNull` | `ScheduledWorkoutDao.isTrainingDay(now)` (§4's rule) |
| A rest day is | a workout *named* "Rest Day", or no session | no session in the current programme whose workout has an exercise it hasn't retired |
| A session deleted here, not yet pushed | shown | ignored |
| A session from a plan the user left, nothing logged | shown | ignored |
| A workout with no live exercises on this device | shown under its name | rest day |
| Two sessions today (a Cycle's "Rest Day" plus one picked in Free choice) | whichever SQLite returns first | training day |
| Read | on every rebuild of the card | once per dashboard load |

The run's state fits the fourth row. Its plan had a rest day, so before
D1 was fixed (`36bc67e`) the plan's workouts reached the server with no exercises.
After the fresh sign-in the pack mentions, this device pulled back a completed
*Full Body A* session whose workout had no exercise rows. The card found a session
with a name and a completed flag. The training-day rule found a workout with nothing
in it, which is exactly how it recognises a Cycle's rest day. Switching the plan to
Free choice, which the pack names as the trigger, can produce the fifth row by itself:
`_toggleFreeChoice` deletes sessions from tomorrow on, so today's "Rest Day" session
stays, and a workout picked for today is added beside it.

### The fix: one answer, read once

`ScheduledWorkoutDao` now writes the rule in one private query, `_trainingSessions`,
which returns the qualifying sessions' ids and dates. `trainingDaysIn` maps them to
days, as before. `isTrainingDay` asks whether today has any. The new
`trainingSessionIdsOn(day)` returns the ids themselves. The dashboard's `_readToday`
reads today's sessions and those ids together. The card shows the first session
whose id is in the set, and today is a training day exactly when the set is not
empty. Both the card and the greeting read that one `Future` (`_today`), so they
cannot disagree, whatever the database holds. The name check (`== 'Rest Day'`) is
gone. It broke the "a name is not an identity" rule from §4, and since a rest day's
workout has no exercises, it never qualifies anyway.

This changes two things you might not expect:

* **A completed session can now show as "Rest day".** That happens when the
  session's workout has no exercises on this device. The other choice was to bend
  the rule so a completed session always counts. But the rule is mirrored by the
  server's `GetTrainingDaysAsync`, which the trainer's console uses for the same day.
  Changing it only here would move the disagreement to phone versus console. If the
  workout has nothing in it on this device, the card has nothing to open anyway.
  The weekly counts still include the session: they count sessions, not training
  days.
* **The card no longer re-reads on every rebuild.** The old `FutureBuilder` built a
  new future inside `build`, which is the only reason it ever looked fresher than
  the greeting. Now `_today` is set by `_loadDashboardData`. That runs on a tab
  visit, after a sync pull and after a quick-add. It now also runs when the active
  workout screen opened from the card is closed. That was the one path that used to
  depend on a stray rebuild.

### Why nothing caught it

Each read was tested and correct by its own rule. `training_day_test.dart` checks
the rule, and the card had no test at all. The bug was in putting the two side by
side. No type stops one screen from asking the same question two ways. The fourth
row also needs data the app can't create today, a workout emptied by an earlier
sync bug, so the problem was only visible on an account that had been through D1.
That account is the kind of data a browser run against a real account turns up and
a seeded fixture does not.

The lesson: **when a screen shows two facts that mean something together, read them
in one go, from one rule.** "Workout done" and "Rest day" are both answers to "what
is today?". If they come from two queries with two lifetimes, a later edit to either
one can make them disagree. The test is
`trainingSessionIdsOn names only the sessions that make the day a training day` in
`test/nutrition/training_day_test.dart`.
## 12. An app left open, with no push to wake it

The October feature check (founder pack, defect D6) set a client's targets in the
console while the client's app was open in another browser window. Five minutes
later the app still showed the old goal, and pressing **Sync now** in Settings
didn't change that. Signing out and in again did. Everything in the sections above
was working: the server stamped the settings row, the changes feed named it, and
`_pullUserSettings` wrote the targets the moment a pull asked. Nothing asked.

An open app pulls on three triggers, and in that test none of them fired:

| Trigger | Why it didn't fire |
|---|---|
| Launch | The app was already running. |
| Resume (`didChangeAppLifecycleState`) | The window never left the screen. A browser reports `resumed` only when a hidden tab comes back, and a window beside the focused one is merely `inactive`. |
| `sync_requested` push (`docs/sync-architecture.md` part four) | `PushService.init` returns at once on the web: web push needs a service worker and a VAPID key, and FCM in the browser would contact Google before consent (`docs/legal-compliance-eu-de.md`). So the web client never gets one. Nor does a dev build without `google-services.json`, which is what "not configured locally" meant. |

And **Sync now** was never a pull. It called `syncAll()`, which only pushes: the
pull moved out of it when the changes feed came in (`syncAll`'s own comment says
so). Its subtitle said "Push all pending local changes to the server", which is
accurate, and which nobody reads when they're waiting for their coach's change.

### What changed

**A poll where push can't reach.** `HomeScreen` starts a one-minute timer. On each
tick it asks `PushService.isAvailable` (asked every tick, because push is started
off the startup path and may come up after the screen does). If push is available,
it does nothing: the `sync_requested` will come. If not, and the app is `resumed`
or `inactive`, it calls the same `_pull()` a resume does. That pull keeps
`ForegroundPull`'s two-minute interval, so a client left open sees a trainer's
change within about three minutes, and a pull that finds nothing costs one small
`GET api/Sync/changes` against the cursor.

The tick is one minute, not two, on purpose. `ForegroundPull` stamps the last pull
when it *ends*, so a two-minute timer would land a second short of the interval
each time and skip every other tick, making four minutes the real period.

**Sync now goes both ways.** `_runSync` pushes, then calls `pullAll()` (the
incremental one, not Restore's `everything: true`), then shows what arrived through
`_showPulled`, which Restore from server now uses too. `_showPulled` awaits the
goals' reload before the Food tab reloads, because the Food tab asks the goals
whether today is a training day; Restore used to reload the Food tab first, which
could show yesterday's kind of target until the next reload. The subtitle now says
what the button does, in both languages.

### What was rejected

- **Web push.** It would mean Firebase in the web bundle, which the CSP and
  `app-boot.spec.ts` refuse by design, and a consent step before it.
- **A SignalR socket for the trainee.** The console gets `ClientDataChanged` on
  its chat socket, but the trainee app holds a socket only while a chat screen is
  open, so that chat doesn't cost a permanent connection. Holding one for this
  would undo that for every client.
- **Polling everywhere.** A phone with push needs no timer, and a timer there
  would spend mobile data on empty answers (`docs/mobile-data-usage.md`).

### Why nothing caught it

Every test of the targets started from a pull, and a pull does the right thing.
The bug was that no pull ran, and "nothing happened" can't fail an assertion. Each
trigger was tested on its own, and none of those tests asked whether, on a given
platform, at least one of them would fire. The push path was the one meant to
cover an open app, and it can't run on the web, which is where a test in a real
browser would run it.

The lesson: **for each platform, list what actually triggers a refresh.** If a
platform has no trigger, that refresh never happens there. A "Sync" button only
covers the gap if it does what the user expects it to.

## 13. A reload that pulled nothing

§12 gave an open browser a way to hear about a trainer's change: a poll every
minute, under `ForegroundPull`'s two-minute interval. It works. Left alone, a web
client sees a trainer's new plan, a renamed workout or a new calorie target within
two to three minutes, checked in a real browser against a local API. But a client
doesn't wait three minutes. They press F5. In December 2026 the owner reported that
a web client had to sign out and in again to see what their trainer had changed,
and that was the reason.

### What was wrong

`ForegroundPull` keeps the time of the last pull in `SharedPreferences`
(`lastPullPrefsKey`), and in a browser that is `localStorage`, which outlives the
page. A reload starts a new process, but the new process reads the old process's
timestamp. `HomeScreen.initState` calls `_runInitialSync`, which calls `_pull()`,
which asks `ForegroundPull.run`, which finds a pull "less than two minutes ago" and
returns without asking the server. The old screen comes back, drawn from the
browser's database, exactly as it was before the reload.

Signing out is the one thing that clears that key (`clearPerAccountPrefs`, so that
the next account's first start doesn't think it's up to date). So the next sign-in
pulled at once, and that looked like the only fix.

The sequence, as the browser recorded it before the fix:

| Time | What happened |
|---|---|
| 4 s | Sign-in. `GET api/Sync/changes` (the launch pull, no cursor). |
| 19 s | The trainer renames "Leg Day B" to "Leg Day C". |
| 34 s | F5. **No request.** The dashboard still says "Leg Day B". |

And after it: F5 at 34 s sends `GET api/Sync/changes?since=…` at 35 s, and the
dashboard shows the new name.

### What changed

A launch always pulls. `initState` calls `_runInitialSync(launch: true)`, which
passes `requested: true` to `ForegroundPull.run`, the same way a `sync_requested`
push skips the interval. A resume and the web poll still respect it.

The interval exists so that a burst of resumes (a permission dialog, a look at the
notification shade) doesn't pull once for each. A launch is not part of a burst:
nothing has been fetched in this process yet. On a phone this costs one small
`GET api/Sync/changes` against the cursor on a cold start that falls within two
minutes of the last pull, which is rare and cheap
(`docs/mobile-data-usage.md` is about full pulls, not cursor pulls).

### What was rejected

- **Keeping the interval in memory instead of in preferences.** That fixes the
  reload too, but it leaves the time of the last pull in a static that survives a
  sign-out inside one process. The next account's first `HomeScreen` would then
  skip its pull, which is the bug `clearPerAccountPrefs` exists to prevent, and
  the same reset would have to be added in more places. Passing `launch` changes
  one call.
- **A shorter interval or a faster poll on the web.** This makes the open-tab case
  quicker, but a reload still wouldn't pull. Two to three minutes for a tab left
  open is the trade §12 chose. A reload now gets the change straight away.

### Why nothing caught it

`foreground_pull_test.dart` checks the interval correctly: a resume inside it
doesn't pull. The mistake is in what counts as a resume. A stored timestamp lasts
longer than the process that wrote it, so a check meant for "this process, a moment
ago" also gave the answer to a new process. A unit test keeps one process alive
from start to finish, and Flutter's test runner gives every test a fresh mock of
`SharedPreferences`, so no test ever sees a launch that reads the previous run's
value. Only a real browser reload does.

The lesson: **a throttle has a scope, and storing it widens that scope.** When a
"not again so soon" value is kept on disk, decide whether a restart should respect
it. For a pull, the answer is no. A restart is often the user asking for fresh data
(F5, or killing and reopening the app), and a throttle that ignores the request
leaves them with no way to get it except the drastic one.
