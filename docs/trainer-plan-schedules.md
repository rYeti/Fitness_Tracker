# Plan schedules: Free choice, a Cycle, and who owns the calendar

> **Note (2026-11-16):** `trainer-plan-schedules.spec.ts` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

A trainer can now decide, every time a plan reaches a client, whether the client
picks a workout each day (**Free choice**) or follows a **Cycle** the trainer lays
out: a repeating list of days, rest days included, run for a number of weeks from a
start date. It works both when a programme from the library is assigned and when a
custom plan is built for one client in the Workout Builder, and a trainer can
change the schedule later. The words are fixed in `GLOSSARY.md`.

This document is about three parts of that work: the console and the API (§1–§8); the phone
learning which plans are a trainer's, so the client can't switch a trainer's Cycle to Free
choice (§9); and the "plan is running out" alerts with an Extend action on both sides (§10).

Line references are to the commit that introduces this document.

---

## 1. What was there, and what wasn't

Half of this existed already, which is why it was easy to get wrong.

**The custom plan existed.** The owner's complaint was that a plan for one
client could only be made through the programme library, so a trainer marked
the programme's *name* to say it was really for one person. But the Workout
Builder has always created a plan for the selected client (`_CreatePlanForm`,
`WorkoutBuilderProvider.createPlan`), and that plan never touches the library.
The problem was how it was presented. The card was titled "New plan", and the
top-bar "New plan" button only appears once a client already has a plan, so
nothing on the screen said the plan was made for this client and stays out of
the library. The card is now **Custom plan** — "Built for Marco Fenn only. It
isn't added to your programme library." — next to **Start from a programme**.
No new data model was needed. A client-owned programme was the alternative,
and it would have blurred the one line the library depends on: a programme
belongs to the trainer, a plan belongs to the client
(`docs/trainer-programme-library.md` §2).

**The cycle endpoint existed too.** `POST …/workout-plans/{planId}/schedule`
(`ScheduleClientPlanAsync`) laid a cycle of sessions across a plan, and nothing
called it. Every plan the console made was Free choice. The endpoint has been
removed rather than wired up, because three things about it were wrong in ways
no test could have noticed:

| What it did | Why that was wrong |
| --- | --- |
| Took a cycle of workout **names** | Names aren't unique. Assign one programme twice and the client has two workouts called "Push" (`docs/trainer-programme-library.md` §8). |
| Never set `IsFreeChoice = false`, `CyclePatternJson` or `DurationDays` on the plan | The plan still called itself Free choice while sessions were laid across it, and nothing recorded what the cycle was or how long it ran. |
| Was additive-only, "because the sync pull has no path for deleting a session the server stops reporting" | True when it was written. It stopped being true when session tombstones arrived (`docs/sync-architecture.md` part three): a server-side delete now reaches the phone through `_goneElsewhere` → `_sessionGone`. A comment that explains a constraint outlives the constraint unless someone deletes it. |

Every one of those compiled, returned 200 and stored valid rows. The tests passed
because they asked the endpoint what it was built to do.

## 2. The schedule belongs to the plan, never the programme

The same programme can go to one client as Free choice and to another on a Cycle,
so the choice is made when the plan reaches the client and is stored on the plan:

- **Assign.** `AssignProgrammeRequestDto.Schedule`, null meaning Free choice, which is
  what every assign was before. The assign sheet takes a schedule *per client*, every
  row starting at Free choice, and the editor's "Use for all selected" copies one
  schedule to the rest of the ticked clients. In the Workout Builder, tapping a
  programme now opens the same editor with Free choice already selected, so the usual
  case costs one more tap.
- **Custom plan.** The create form takes the mode, a start date and a length. A Cycle
  can't be laid out yet, because a custom plan has no days when it is created. It is
  stored as a Cycle with no slots (`CyclePatternJson = "[]"`), and its card says
  "Cycle · add days, then set the cycle" with a **Set cycle** button.
- **Later.** On any plan a trainer gave the client, the plan card shows the schedule
  ("Cycle · 7 days · 12 wk from Mon 26 Oct") and **Change schedule**.

A plan the client built shows "Started …" as before and offers nothing. Its schedule
is the client's. The server enforces this too: a `PUT` on a plan without
`AssignedByTrainerId` answers 409 `not_trainer_plan`.

## 3. How a Cycle is stored, and why a day's slot comes from the calendar

A Cycle is its slots, its start and its length:

```
WorkoutPlan
  IsFreeChoice     = false
  StartDate        = 2026-10-26T00:00:00Z        ← the anchor
  DurationDays     = 84                          ← 12 weeks
  CyclePatternJson = ["<push id>", null, "<pull id>", null, null, null, null]
```

On a trainer plan, each slot is **one of the plan's own workout ids**, or null for a
rest day. The trainee app's own plans store something else in that column (workout
*names*, with a real "Rest Day" workout that gets sessions), and installed builds
write it, so that format can't change. The two never meet: the console only
interprets the schedule of a trainer plan (`WorkoutPlanSummary._slotsOf` reads
anything that isn't a list of ids as "no slots"), and the phone does nothing with the
column except carry it.

A day's slot is computed from the calendar (`CycleCalendar.Days`):

```
slot(day) = (day − StartDate in days) mod (number of slots)
```

The alternative is "the slot after the last session". It sounds the same and isn't.
Suppose the client postpones Monday's Push to Tuesday. Counted from the calendar,
Thursday is still whatever Thursday was, and every week lines up with the one before.
Counted from the last session, the postponement shifts the rest of the plan by a day,
and each later postponement shifts it again. Extending a plan (§5) makes the
difference obvious, so it was settled here.

`StartDate` is the anchor. Changing a schedule therefore moves it: a Cycle laid from
tomorrow counts tomorrow as slot 0, which is why the editor turns the days round to
tomorrow's before it sends them (§13). A new `CycleStartDate` column would have kept the
plan's original start date intact, but the only thing that ever read that date was the
console's "Started …" line, which on a trainer plan now shows the schedule instead.
The extra column would have cost a migration, a DTO field and a null case for every
existing plan, all to keep one label honest.

## 4. The first save makes the whole copy, sessions included

`docs/trainer-programme-library.md` §6 explains why an assign is one `SaveChanges`.
"The plan id exists" has to mean "the copy is whole", because that is what lets a
retried assign return the existing copy instead of making a second one. A Cycle's
sessions are part of that copy, so they go into the same save
(`CreatePlanWithWorkoutsAsync(…, sessions)`). `TrainerProgrammeService.LayCycle`
builds them in memory from the workouts `BuildWorkouts` has just made, keyed by
programme day id, and maps each slot's day id to the id of the copied workout. An
assign retried under the same plan id returns the copy as it is and lays nothing a
second time (`ARetriedAssignWithACycleDoesNotScheduleTwice`).

Building the sessions in a second step after the plan was saved would have looked
the same in every test that doesn't fail halfway. A crash between the two saves
leaves a Cycle plan with no sessions. The retry then finds the plan, treats the copy
as whole, and never adds them.

A slot that names a day the programme doesn't have is refused (400
`invalid_schedule`) before anything is made. That check runs before the `ClientIds`
resolve rather than inside it. The cost is one rare case: a retry arrives after the
trainer has deleted that day from the programme and is refused, although the copy
already exists. Putting the check inside the resolve would only have moved the
refusal to a different place.

## 5. Changing a schedule sends the end state, not a list of edits

`PUT …/workout-plans/{planId}/schedule` takes the whole schedule, `{isFreeChoice,
startDate, slots, weeks}`, and makes the plan match it from `startDate` on
(`WorkoutPlanRepository.SetScheduleAsync`):

1. Work out the wanted sessions: a day → workout map. For Free choice that map is
   empty, because the client schedules their own.
2. Read the plan's sessions from that day on.
3. A session nobody has trained, skipped or logged a set against, and that isn't
   what the wanted map asks for on its day, is removed.
4. A wanted day that holds none of the plan's sessions gets one.
5. Set the plan's fields.

Sending the same schedule twice changes nothing: the same session ids, and no
tombstones (`SendingTheSameScheduleTwiceChangesNothing`). The simpler design was
"delete every untouched session from the start date, then lay the new ones". Retried,
it would delete the first attempt's sessions and lay new ones under new ids. Each
device would then receive a tombstone for sessions it had only just pulled, delete
them, and pull their replacements. The result is correct, but every retry repeats
all of that work.

Three rules come from `docs/sync-architecture.md`, and the last one is the easiest
to lose:

- **One transaction, begun before the first read.** The removal is an
  `ExecuteDelete`, which commits by itself. A failure after it would leave
  sessions gone with no tombstone to tell a device.
- **Tombstones by hand, and only for rows that went.** `ExecuteDelete` bypasses
  the change tracker the sync feed reads, so `Bury` writes them. A tombstone for
  a session that survived would make the phone delete it, and the sets with it.
- **The guard is repeated in the delete's own predicate.** "Nobody has logged a
  set in it" is decided by reading the sessions, and the phone can log a set
  between that read and the delete. If the delete trusted the read, the cascade
  would take the set with the session. So the delete asks again as it runs:
  `!IsCompleted && !IsSkipped && !Exercises.Any(e => e.Sets.Any())`.

`ChangingAScheduleKeepsASetLoggedAfterItsCheck` uses `InterleavedCommit` to commit a
set between that read and the first write. Without the predicate the test fails; this
was checked by removing it.

**Extend is a separate endpoint.** `POST …/schedule/extend` takes `{toDurationDays}`
and only adds. Two things are deliberate:

- **The length is an absolute target, not "add N weeks".** A retry after a lost
  answer finds the plan already that long and adds nothing.
- **It never removes anything.** Extending through the `PUT` with a later start
  would have removed an untouched session the client had postponed past the old
  end, because its new day doesn't match the cycle. Extending must leave that
  session where the client moved it.

The console's Extend button arrives with the running-out alerts. The endpoint is
here because it shares `CycleCalendar` and its tests belong with the rest.

## 6. The client's phone must not undo the trainer

This one would have shipped without the tests that pin it.

`plan_sync.dart`'s `_planBody` sends `startDate`, `cyclePatternJson`,
`isFreeChoice` and `durationDays` on every push of a plan, and
`WorkoutPlanRepository.UpdatePlanAsync` used to write all four. The phone pushes a
plan whenever the client renames it or makes it active, and it sends whatever copy it
last pulled. So:

1. The trainer changes the client's plan to a Cycle.
2. Before the phone pulls, the client makes the plan active.
3. The phone pushes its copy, which still says Free choice, and the server takes
   it. The plan now says Free choice, with a Cycle's sessions laid across it.

Nothing fails. The push answers 200 and the console's next read shows Free choice.
The tests didn't catch it because each side had been tested on its own.

`UpdatePlanAsync(…, actingAsTrainer)` now leaves a trainer plan's four schedule fields
alone unless the trainer is the one calling (`AClientsOwnPushLeavesATrainersScheduleAlone`).
The name and the active flag still come from the client, because those are the
client's. It mirrors the `actingAsTrainer` rule on deletes
(`docs/trainer-workout-builder.md` §8.2).

## 7. A trainer's Monday is Monday on the phone

The server knows no client's time zone, so it lays a Cycle on UTC midnights
(`ClientDayWindow.DayFor`). The phone stores a day as its own local midnight
converted to UTC, and when it pulled a new session it ran `toLocal()` on the date and
kept the day. For a phone west of UTC, Monday 00:00Z becomes Sunday evening, so every
session the trainer laid showed up a day early. `docs/trainer-console-session-dates.md`
§6 had already recorded this as the mirror image of that document's bug. It hadn't
mattered while the server never laid sessions.

`storedDayOf` (`lib/core/utils/stored_day.dart`) reads an instant that is exactly a
UTC midnight by its fields, and converts anything else to local time first. It can
tell the two apart because no phone stores a day as an exact UTC midnight unless the
phone is in UTC, where both readings give the same day. `stored_day_test.dart` passes
in UTC, `America/New_York` and `Asia/Tokyo`. It was run under all three, because a
test that only runs at offset zero can't see this bug.

## 8. What isn't here

- **The phone's own switch** is closed in §9. Phones that haven't updated still show
  it, and flipping it still deletes the plan's future sessions on that phone, and those
  deletes reach the server. The plan's own fields are safe (§6); the sessions are not.
- **A trainer is never told in the app's own chat or by push.** The console is a web page,
  which has no push (`docs/push-notifications.md`), so a plan running out is a badge and a
  banner that are there when the trainer looks (§10). A trainer who doesn't open the
  console finds out when they do.
- **A custom plan's create mints no id.** A create whose answer is lost and then
  retried makes two plans, as it always has. The assign flow mints an id; the custom
  create was out of scope.
- **The days' order in the default Cycle.** It is the order the builder lists the
  plan's workouts in. `WorkoutPlanWorkout` has no position column
  (`docs/trainer-programme-library.md` §9), so the pre-fill is a starting point,
  never a promise.
- **A trainer changing a schedule takes away the client's untouched future
  sessions**, including one the client had just postponed. That is what changing a
  schedule means (§5), and the confirmation says so.

## 9. The phone learns whose plan it is

Everything above stops the trainer's schedule being undone *by a push*. Nothing in
it stops the client pressing the switch. The trainee's plan editor shows a
Free-choice switch on every plan, and flipping it deletes the plan's future sessions on
the phone — which is the trainer's Cycle, laid with care and gone in one tap — before
the server gets a say. The server had the answer all along (`WorkoutPlan.AssignedByTrainerId`,
sent as `assignedByTrainer` on every plan the feed serves), but the device threw it
away: no column, so nothing on the phone could tell a coach's plan from the user's.

**The column is the server's.** `workout_plan_table.assigned_by_trainer` (schema 50) is
written by the pull and never sent. The rules are the ones the trainer's nutrition
targets already follow (`docs/trainer-nutrition-targets.md`), and each is a way to get
it quietly wrong:

| Rule | What breaks without it |
| --- | --- |
| Not in `sync_triggers.dart` | A trigger on the column makes every pull that writes it mark the plan for a push, and the push wakes another pull. A sync write that wakes a push is the loop that reset every new device's theme. |
| Written over a dirty row, alone | A user who renames a coach's plan holds the plan back from the pull until the rename is sent. Skipping the flag with the rest means the switch stays on a coach's plan for as long as that takes. It is not the user's to have changed, so it does not wait. |
| Written only when the answer names it | An older server's answer has no such key. `as bool? ?? false` on a clean update wrote *false* over a coach's plan; the test for "an answer that doesn't name it" is what found it. |
| Re-read once after the upgrade | A phone on schema 49 pulled its plans without the column and moved its cursor past them. Nothing would ever tell it, short of the plan changing on the server. `if (from < 50)` remembers every synced plan in `sync_refetch`, and the next pull reads each once. Clearing the cursor would have downloaded the whole account (`docs/mobile-data-usage.md`). |

**What the phone does with it.** On a trainer's plan the editor shows "From your trainer"
where the switch was, with "Your trainer sets this plan's schedule. You can still
postpone a session." (postponing was kept on purpose: it moves one session and does not
change the plan). `_toggleFreeChoice` returns early as well, so a stale widget cannot reach
it. The delete button goes too, in both the plan list's menu and the editor's list of plans.
The server has always refused that delete (403, `docs/trainer-workout-builder.md` §8.2), so
the button could only fail after the phone had already deleted its own copy. And the free
plan's single-plan check counts only plans the user made, so a free user whose trainer gave
them a plan can still make their own.

**What it does not do.** A coach's plan is still editable in its days and exercises on the
phone; only its schedule is locked. That is a separate decision with its own sync questions.
Phones that haven't updated keep the switch (§8).

The flag is also the only thing §10's "who gets told the plan is running out" needs: the
owner of the schedule is the trainer on a plan with the flag, and the user on one without.

## 10. A plan that runs out, and Extend

A Cycle has an end, and until now nothing said so. The trainee's create flow did arm one
reminder (`schedulePlanExpiryWarning`), and it is worth reading what it got wrong, because
every part was a valid thing to write and none of it was visible to a compiler or a test:

| What it did | Why that stopped being right |
| --- | --- |
| Fired 7 days before `start + weeks`, once, when the plan was created | A postponed session moves the plan's real end, and the reminder was never armed again. |
| Said "Tap to extend or create a new one" | There was no extend. The only way to carry on was to delete the plan and make another, which a free account's one-plan limit makes a deletion, and a deletion hides the plan's past sessions from the Gym tab. |
| Asked for the notification permission itself, in hard-coded English, with exact alarms | The permission is asked at sign-in (`docs/push-notifications.md`); exact alarms need a permission of their own on Android 14; and the text ignored the app's language. |

**"Ends" is the last session, not `start + duration`.** Every surface asks one function,
`planRunOut(lastDay, now)` (`lib/core/utils/plan_run_out.dart`): nothing until 7 days before
the plan's last scheduled session, then "ends in N days" (amber; 0 reads "today", 1
"tomorrow"), then "ended" (red) from the day after it. The last session is the thing that
moves — a postponement past the end, an Extend, a trainer's schedule change — and the
start and length are not (a trailing rest day has no session, and the server's own
Cycle can be shorter than its `DurationDays` says). The function compares calendar days
only: the server sends the day as a UTC midnight and the phone stores a local one, and in
both the year, month and day *are* the day. Converting either to local time moves a server
day to the evening before for anyone west of UTC (`docs/trainer-console-session-dates.md`).
Both sides are rebuilt as UTC midnights before subtracting, so a clock change can't make a
week 6.96 days. It is tested in UTC, Los Angeles and Tokyo.

**Whoever owns the schedule is told, and only them** (§9's flag decides):

| Plan | Told | Where |
| --- | --- | --- |
| A trainer's Cycle | the trainer | amber/red badge on the client's roster card and table row and on Client Detail's plan card; a banner on that plan in the Workout Builder, with **Extend** |
| The user's own Cycle | the user | a banner on the Gym tab with **Extend**, and one local reminder |
| Free choice, or a plan with a month left | nobody | — |

The roster stays one row per client and one query for all of them
(`docs/trainer-console-loading.md`). The query that already folded "the newest active plan
per client" now also carries whether it is a trainer's Cycle and the `MAX` of its sessions'
dates, so `GetActivePlansAsync` replaced `GetActivePlanNamesAsync` rather than adding a
second read; `RosterCostsTheSameNumberOfQueriesWhateverTheRosterSize` still passes. Client
Detail asks the same method for one client, so a client's row and their detail can't
disagree. The end is the plan's own, not the roster's four-week window
(`AFarAwayLastSessionIsFoundNotJustOneInTheRostersWindow`).

**Where the badge goes was decided by two failures.** The roster card is a fixed 132 px
grid cell with a header as tall as the avatar; a badge under the plan's name overflowed it by
7 px, so it sits on the "last session" row, which has room and whose text gives way first.
On a phone's table the cells are about 100 px wide, and a badge's label is never made to fit
by shrinking or cutting it (`docs/text-wrap-check.md`). A shorter wording ("Ends in 5 days")
was tried and rejected: German is a third wider, and the widget test's font (Ahem) exaggerates
every width so it can't tell. The badge goes under the row instead, at the row's full width,
and the wide table keeps it in the programme column.

**Extend adds weeks, and its end is an absolute target.** The console sends
`toDurationDays = max(current length, days since start) + 7 × weeks`, which the server
treats as "make the plan this long" (§5): a retry after a lost answer finds it already that
long. Starting from `max(…, days since start)` is for a plan that ran out some time ago —
extended from where it stopped it would fill the gap with sessions in the past, which read as
sessions the client missed. The server clamps to yesterday as well
(`ExtendingAPlanThatRanOutLaysNothingInThePast`), and the phone's window does the same
(`extensionWindow`). On a trainer's plan the console's **Extend** asks only for the weeks;
the days stay as they are.

**The phone extends its own plan with the same rule, by calendar position.**
`WorkoutPlanDao.extendCyclePlan` lays the sessions for the new dates from the plan's first
day, the slot of day *i* being *i* mod the cycle's length — so a four-day cycle that has run
14 days carries on with slot 2, not slot 0 (the test that first expected a restart at "Push"
was wrong, and its failure is the clearest statement of the rule). Two details are the kind a
green build never shows:

- **Days are `DateTime(y, m, d + i)`, not `anchor.add(Duration(days: i))`.** The second adds
  24-hour spans, so across a clock change every session after it lands an hour off midnight,
  and for part of the year on the wrong calendar day. `cycle_calendar_test.dart` is run under
  `TZ=Europe/Berlin`, where it fails if the arithmetic is reverted. The create flow had the
  same bug (`_startDate!.add(Duration(days: day))`, from a start that carried the time of day it
  was created at); it now starts at a local midnight and counts calendar days.
- **A day that already has one of the plan's sessions is left alone**, so an extension never
  doubles a day, and a session the user postponed keeps its new date because the pattern
  behind it is a function of the calendar.

The plan's length is written last, through the tracked path, so the plan and its new
sessions are marked for the next push by the database as for any other edit.

**Premium: Extend is free; the long lengths are the paid thing.** The chips are the create
flow's (`PlanDurationChips`, now shared): 4, 8 and 12 weeks are free, 26 and 52 show a lock
and open the paywall. The alternative was to make Extend itself Premium, and it was rejected
for two reasons found in the code and in how comparable apps behave. For a free account,
"create a new plan" is not available while the old one exists (one plan), so a paywalled
Extend leaves deleting the plan as the only way forward — and deleting hides its past
sessions from the Gym tab. And none of Hevy, Strong, Boostcamp, Caliber, JEFIT, Alpha
Progression or Freeletics charges to *continue a plan the user built*; they charge for how many
plans you can have, and for plans someone else wrote. The paywall line that sold the
long lengths ("Extended workout plan durations — up to 1 year") is reworded to say what is
now true: "Plans up to a year without re-extending".

**The reminder is derived, not scheduled.** `armPlanEndReminder` reads the plan from the
database and arms, moves or drops the one reminder to match: 18:00 local, 7 days before the
last session (`planEndReminderTime`, built from the calendar day so it keeps 18:00 across a
clock change, as the check-in reminders do — `docs/trainer-weekly-check-in.md` §8). It
runs after every foreground pull (launch and resume, which is also how a plan extended on
another phone moves it), after an Extend, and after a plan is created, and the reminder is
disarmed on sign-out and on account deletion because it belongs to the account that left.
Arming it once at creation was the old design's flaw; arming it from the state it describes
is what makes it safe to call as often as is useful. It is a one-off at an absolute instant
(an inexact alarm: a few minutes late is fine), asks for no permission, and its text is
passed in already translated because the code that arms it runs after awaits where the
`BuildContext` may be gone.

**What this does not do.** Nobody is told a *Free-choice* plan has no end; a client on a
trainer's plan gets no alert of their own (the trainer is told, and the client sees the sessions
stop); and the trainer's console does not get a push. The three side bugs found on the way
are separate issues, not part of this change: a deleted plan's kept sessions vanish from the
Gym calendar; the CSV import skips the one-plan limit; and `edit_view`'s create button has no
premium check.

## 11. How it was checked

- `dotnet test`: 758 passing, including nine new schedule tests in
  `TrainerProgrammeLibraryTests` and the interleaved-delete test in
  `SyncChangeTrackingTests`. The two tests of the removed endpoint were rewritten
  against the new one. (767 after part three.)
- `flutter test`: the console suite, with new tests for:
  - both create choices;
  - the programme tap opening the schedule step (and Cancel assigning nothing);
  - a Cycle's default slots;
  - the confirmation before a change;
  - the assign sheet's per-client schedule and "Use for all selected";
  - the schedule model;
  - `storedDayOf` in three time zones.
Part two added:

- `plan_assigned_by_trainer_test.dart`: the pull (new plan, clean update, a plan with an
  unsent change, an answer that doesn't name the flag, no push woken or carrying it, a
  local save that doesn't clear it) and the 49 → 50 upgrade (column added, the right plans
  remembered for a re-read). Taking out the dirty-row write fails the unsent-change test.
- `coach_plan_screens_test.dart`: the editor and the plan list on a trainer's plan and on
  the user's own, and the single-plan limit both ways. Taking out the `.where` fails the
  limit test.
- An API test that the plan list the phone pulls says which plans a trainer gave.

Part three added:

- API: the roster carries `PlanEndsOn` for a trainer's Cycle only (Free choice, a plan the
  client built and an inactive plan carry none, and a Cycle with no sessions has no end), the
  client's detail agrees with their row, a last session far outside the roster's window is
  found, and Extend on a plan that ran out lays nothing in the past. Removing the roster's
  trainer-Cycle guard, and removing the clamp to today, each fail their tests.
- `plan_run_out_test.dart` (the rule at 8, 7, 0 and −1 days, a server day read by its fields,
  a clock change; and the reminder time) in UTC, Los Angeles and Tokyo.
- Console: the badge on the roster card, the wide table and the phone table; Client Detail's
  plan card; the Workout Builder banner and Extend (the request's target for a running plan
  and for one that ended long ago, cancel, and a failed extend).
- Phone, against a real database: `extend_cycle_plan_test.dart` (calendar position after a
  postponement, nothing in the past, no day twice, local midnights, the plan and its sessions
  marked to be sent, a trainer's plan not extended here, the plan that can run out and its
  live stream), `cycle_calendar_test.dart` under `TZ=Europe/Berlin` (reverting to
  `Duration` arithmetic fails it), `plan_end_reminder_test.dart` and
  `own_plan_run_out_banner_test.dart` (the banner's states, Extend laying the weeks picked,
  the long lengths locked for a free user and open for a Premium one). Removing the
  `assigned_by_trainer = 0` condition from the phone's query fails both the DAO test and the
  banner's.

Not run: the e2e suite and a web build, and the new labels have not had the 360 px German
text-wrap check (`docs/text-wrap-check.md`) in a real browser — the widget tests use a font
in which every glyph is a full em wide, so they flag overflows that a real font would not,
and cannot flag ones it would.

## 12a. What a browser run found

`e2e/tests/trainer-plan-schedules.spec.ts` drives the console against a seeded API: the assign
sheet laying a default Cycle, Change schedule to Free choice with its confirmation, a plan two
days from its end (roster row, Client Detail, builder banner, then Extend by 12 weeks), a
custom plan with no day yet, and the editor, assign sheet, roster, banner and Extend dialog in
German at 360 px. Every claim about what the client *gets* is read from the API as the client,
because the console only shows what it was told.

Two things were wrong that 550 passing widget tests had not said:

- **The assign sheet's schedule button was not a button to a screen reader.** It sat in the
  `subtitle` of a `CheckboxListTile`, which merges its whole subtree into one checkbox node. The
  widget tests found it by text and tapped it; the accessibility tree, which is all a browser test
  (or VoiceOver) sees, contained only "RM Robert Meyer Free choice" as a checkbox. It now sits
  beside the tile. The shape of mistake: a `Finder` reads the widget tree, a person reads the
  semantics tree, and a merge only exists in the second.
- **"Freie Auswahl" wrapped in the mode selector at 360 px.** The dialog leaves 232 px for two
  segments, the default segment padding leaves the label 92 px, it needs 94. Ahem, the widget
  tests' font, is so wide that a widget test cannot see a 2 px miss in either direction. The
  padding is 8 px each side now.

What it does not cover: the phone's own screens (the Gym-tab banner, the Extend sheet, "From your
trainer" in the editor) are unit and widget tested but have not been driven in a browser, and
the roster's grid cards are not in the semantics tree, so their badge is witnessed by the wrap
probe's rendered texts rather than by a locator.

## 12. The general lesson

Part three added one more of the same shape, in the opposite direction: a *derived* date
(when the plan ends) had been stored as an input (start plus length) and a reminder had
been scheduled once from it. Anything that is true of the plan's current state — its end,
the day to remind someone on — is a function of that state, and the only safe way to
act on it is to read it again where it can change, not to remember what it was.

Three of the defects above share one shape. Each was a fact that had once been
true, written down as a rule:

- "The sync pull can't delete a session" (no longer true, but the comment
  still said it).
- "Only the client writes a plan's schedule" (no longer true once trainers
  could, but the update still assumed it).
- "The server never lays a day" (no longer true once Cycles existed, but the
  pull still assumed it).

None of them was a bug when it was written. Each became one when a feature added a
second writer, and the compiler had nothing to say because the code didn't change.
Before adding a writer to a field, find every place that assumed it had only one.
Grep for the field. Read the comments that explain why something can't happen, and
check that the reason still holds.

---

## 13. Saving a Cycle unchanged moved every workout by a day

A trainer reported that a client's workout days had "shifted by one day". Trying to put
them back by switching the plan to Free choice and back to a Cycle made it worse: the
Cycle that came back was not the one the plan was made with.

### What happened

Both halves came from the same sentence in §3: changing a schedule moves `StartDate`, and
the server counts slot 0 from it.

The console opens the editor with `PlanSchedule.of(plan, firstDay)`, where `firstDay` is
tomorrow once sessions are laid, so today's session is never taken away. For a Cycle that
started earlier, it moved the start to `firstDay` and kept the slots as stored. That is a
different calendar:

```
Stored:  start Mon 26 Oct, slots [A, –, B, –, C, –, –]
         Mon A · Tue – · Wed B · Thu – · Fri C · Sat – · Sun –

Opened on Tue 27 Oct → start Wed 28 Oct, same slots
         Wed A · Thu – · Fri B · Sat – · Sun C · Mon – · Tue –
```

Pressing Save without touching anything replaced every untouched session from Wednesday on
(§5 does exactly what it is told) and the rhythm restarted. Open the editor the day after a
plan starts and the shift is one day; open it later and it is however many days have passed,
counted around the cycle.

Free choice then lost the rest. `SetScheduleAsync` cleared `CyclePatternJson` when a plan
went to Free choice, so the next "Cycle" opened from nothing: the editor's default (the
plan's workouts in order, padded with rest to a week), started tomorrow. The trainer's own
arrangement was gone, so there was nothing to switch back to.

### The fix

**The editor turns the days round.** When `PlanSchedule.of` moves a Cycle's start forward,
it rotates the slots by the days between the two starts, modulo the cycle's length, so the
slot that comes first is the one `firstDay` already had:

```
offset = calendarDaysBetween(Mon 26, Wed 28) % 7 = 2
slots  = [B, –, C, –, –, A, –]       Wed B · Thu – · Fri C · … · Mon A
```

The server then lays exactly the sessions that were already there, and §5's "keep what
matches" keeps every one of them under its id: saving unchanged changes nothing, which is
what it should have done all along. The editor's rows still read "Day 1, Day 2, …" from the
start date it shows, so what the trainer sees and what is sent stay one thing. If the trainer
picks a different start date in the dialog, that is a deliberate "Day 1 is this day", and
the days are laid from it as shown.

**Free choice keeps the days.** `SetScheduleAsync` now leaves `CyclePatternJson` (and, as
before, `StartDate`) alone when a plan goes to Free choice, and clears only the sessions and
the length. `PlanSchedule.of` reads a Free-choice plan's slots like a Cycle's, turned round
from its original start, so switching back offers the Cycle the plan was made with, in the
same weekday rhythm. Nothing else reads the pattern of a Free-choice plan: Extend refuses one
(`IsFreeChoice` is checked first), the phone's own run-out query filters on
`is_free_choice = 0 AND assigned_by_trainer = 0`, and the console checks `isFreeChoice`
before it reads `slots` everywhere it summarises a schedule.

### Rejected

- **A separate anchor on the server** (send `firstDay` as "replace from" and keep the old
  `StartDate` as the anchor). It is the more literal model, but it changes the endpoint's
  contract, the validation of `StartDate` and the meaning of §5's "from `startDate` on", all
  to say what a rotation already says with the existing fields.
- **Keeping the Cycle only inside the dialog.** Toggling Free choice and back without saving
  already kept the slots (`copyWith` only flips the mode). The trainer's case was a saved
  Free choice, opened again later, so the pattern had to survive on the server.

### Why nothing caught it

Every test of `PlanSchedule.of` used a plan whose start was *after* `firstDay`, or checked
only the start date it returned, and every server test of `SetScheduleAsync` sent slots
already meant for the start it sent. Each half was right on its own terms: the server lays
the Cycle it is given from the day it is given, and the editor showed the slots the plan
had. The bug was in the join, where "the same slots" stopped meaning "the same days" the
moment the start moved. New tests pin both halves: `a Cycle moved to a later start keeps
every workout on its day` and `a Cycle switched to Free choice offers its days in its
rhythm again` (`plan_schedule_test.dart`), and
`SwitchingToFreeChoiceClearsTheSessionsKeepsTheDaysAndReachesTheFeed`.

### The lesson

A list whose meaning is "position *i* is day *i* from the anchor" is only half a value; the
anchor is the other half. Changing one without the other is not an edit to the schedule
the trainer can't see, it is a different schedule. Wherever a stored list is indexed from a
date, a change to that date has to carry the list with it, and a save of an unchanged form
should be checked to change nothing.

Plans already shifted by this are not repaired: the trainer can put a Cycle back on its days
by setting Day 1 to the weekday it should be on.

## 14. Switching your own plan back from Free choice laid nothing

§13 fixed a trainer's plan going Free choice and back. The trainee's own plan has a switch
of its own, on the phone (`_toggleFreeChoice` in `workouts/edit_view.dart`), and it had the
same trap in a simpler form. A user switched their plan to Free choice, then back to the
Cycle, and the Gym tab showed no cycle at all: no next workout, an empty calendar from
tomorrow on, and soon after a banner saying the plan was running out.

### What happened

The two directions of the switch were not mirror images:

| Direction | What it did |
| --- | --- |
| Cycle → Free choice | `removeUntrainedSessions(planId, from: tomorrow)`, then `is_free_choice = 1`. The pattern, the start date and the length stayed. |
| Free choice → Cycle | `is_free_choice = 0`. Nothing else. |

The second row is the whole bug. Its confirmation dialog said so in as many words ("No
scheduled workouts will be created automatically"), so it was a decision, not a slip. It
looks reasonable from inside the switch: the mode is a column, and the column was set. But
nothing on the Gym tab reads the mode to decide what to show. It reads *sessions*, and the
only code that lays a Cycle's sessions ran when the plan was created (`create_view.dart`) or
extended (`extendCyclePlan`). So "Cycle mode with no sessions" was a state the app could
reach but had no picture for. The run-out banner made it worse. It counts from the plan's
last session (`ownCyclePlanEnd`), which was now today, so it reported a plan that had just
been switched *on* as one about to end.

### The fix

Switching back now opens a sheet (`ResumeCycleSheet`) that shows the workout the cycle will
continue with ("Starts with Pull on Fri, 18 Dec") and asks how many weeks to run, with the
same 4 / 8 / 12 (free) and 26 / 52 (Premium) choices as Extend (`PlanDurationChips`).
Cancelling leaves the plan on Free choice. Confirming calls
`WorkoutPlanDao.resumeCyclePlan`, which does all of this in one transaction:

1. **Find where the cycle continues** (`_resumePoint`). The last workout is the most recent
   session of the plan, up to today, that was completed. Today's session also counts even if
   it isn't finished, because it is the workout of the day. Skipped sessions, rest days and
   workouts the pattern doesn't name are passed over. The pure rule is `resumeSlot` in
   `cycle_calendar.dart`: take the slot after that workout's *first* appearance in the
   pattern, then pass over one leading rest slot for each day off already taken since it.
   Push three days ago, in `[Push, Rest, Pull, Rest]`, means today is Pull, not a fourth day
   of rest. No workout yet means slot 0.
2. **Move the plan's start date** so the existing calendar rule (§3: a day's slot is
   (day − start) mod length) puts that slot on the first free day. The first free day is
   today, or the first day after it with no session of the plan. If the slot is 2, the new
   start is that day minus 2.
3. **Lay the sessions** with `cycleDays` from that slot for the chosen weeks, skipping any
   day that already holds a session of the plan. This loop is now `_lay`, shared with
   `extendCyclePlan`, which had it inline.
4. **Write** `is_free_choice = 0`, the new `start_date`, and `duration_days` = slot + weeks × 7.
   All three are pushed columns (`sync_triggers.dart`), so the plan goes to the server on the
   next push, and the API takes them for a user's own plan.

The plan-end reminder is armed again after either switch (`armPlanEndReminder`, which also
drops it when no Cycle can run out). Before, switching to Free choice left the old reminder
in place until the next app resume.

A plan *made* as Free choice is saved with the pattern `[]`, so there is no cycle to go
back to. `cycleResumePreview` returns null for it, and the switch said "This plan has no
cycle yet" and changed nothing. Since §15 it opens the cycle editor instead.

### Why the start date moves

The user asked for the cycle to continue after the last workout they did. Calendar position
alone would have put whatever slot the original start date gave, as if the cycle had kept
running unseen during Free choice. "After the last workout" is a different slot, and
something has to remember the difference. Two places could:

- **A new offset column** next to `start_date`. That means a schema bump, a pushed column,
  a server column with a migration, and every reader of `start_date` (Extend, the run-out
  banner, the server's `CycleCalendar`, the console) learning to add it.
- **The start date itself.** Every reader already turns `start_date` into slots the same
  way, so moving it is enough to keep Extend in the same rhythm. The test
  `the cycle carries on after the last workout…` checks this by extending afterwards.

The start date was chosen. Its one visible cost: a trainer who looks at a client's own plan
in Client Detail sees the new start date. For a plan the client runs themselves, that is
accurate. The cycle did start again that day.

### Why nothing caught it

The switch compiled and saved a valid row. No test covered the switch at all, and nothing
defines "a Cycle plan has sessions from today until its length runs out". The rule existed
only in the create flow and in Extend, each laying sessions for its own reason. The run-out
banner was the one place that noticed, and it read the empty calendar as "about to end",
which is accurate for an empty calendar and wrong for this plan.

### The lesson

A mode flag that other screens don't read is not the state. The state is the rows those
screens *do* read. Switching from A to B and back has to rebuild what A depended on, not
just flip the flag that names A. When the two directions of a toggle do different amounts of
work, check that the smaller one really needs less, or whether the other half was left out.
This is §13's lesson again, on the phone: anything indexed from a date (the pattern, from
`start_date`) has to move when its anchor moves.

## 15. Building or changing the cycle of a plan you already have

The create flow was the only place a trainee's plan got a pattern. A plan made as Free
choice was stuck there (§14's switch had nothing to go back to), and a Cycle whose rotation
no longer suited the user could only be deleted and made again, which on a free account's
one plan means losing the Gym tab's view of its past sessions (§10). Issue #238.

The plan screen of the user's own plan (`edit_view.dart`) now has a **Cycle Pattern** card,
and §14's switch opens the same screen when there is no pattern to resume. The screen,
`CycleEditorView`, shows the days in order, how long the plan runs, and the day the edited
cycle starts on. A trainer's plan gets neither the card nor the editor: `cycleDraft` and
`setOwnCycle` both return without doing anything when `assigned_by_trainer` is set (§9).

### One pattern editor, not two

The list of days with its drag handles and delete buttons was a private part of
`create_view.dart`. It now lives in `widgets/cycle_day_list.dart` as `CycleDayList` and
`WorkoutDayCard`, and both screens use it. The parts that differ stay with their
screen. In the create flow, adding a workout *makes* one and a tap opens its exercises.
In the editor, the plan's workouts already exist, so adding one picks from them, and
their exercises and colours are edited where they always were, on the plan screen. A
second copy of the list would have looked the same until someone fixed a bug in one.

### What a save does

A saved cycle is the plan's end state from Day 1 on, the same contract as a trainer's
schedule change (§5): `WorkoutPlanDao.setOwnCycle` takes the days and a length, and, in
one transaction:

1. **Finds Day 1** (`_cycleFirstDay`). This is today, unless today already holds a
   session of the plan, in which case it is tomorrow: the workout of the day stays,
   whatever the edit. A Cycle that hasn't started yet keeps its own first day.
2. **Works out the wanted calendar**, `cycleDays(anchor: Day 1, …)`, for the chosen
   length.
3. **Removes the untrained sessions from Day 1 on that the new calendar doesn't want on
   their day.** This is `_removeUntrainedSessions`, the rule the Free-choice switch and
   plan deletion already use: a completed session or one with a logged set stays. It now
   takes a `keep` predicate, and a session already on the day the new cycle puts the same
   workout on is kept under its id.
4. **Lays the missing days** with `_lay` (shared with Extend and §14). A day that still
   holds a session gets no second one, so a trained session the new cycle doesn't want
   stays where it is, alone on its day.
5. **Writes** `is_free_choice = 0`, the pattern, `start_date = Day 1` and `duration_days`.
   All four are pushed columns (`sync_triggers.dart`), so the plan is marked for the next
   push by the database, as for any other edit (`docs/workout-exercise-order.md`).

The past is never read for anything but "is this day taken". Before Day 1 nothing is
touched at all, and from Day 1 on the only rows removed are ones nobody trained.

### Why the anchor is Day 1, and why the editor turns the days round

§13 and §14 say the same thing from two sides: the pattern is indexed from `start_date`,
so the two change together or the calendar is a different one. A new pattern is laid from
Day 1, so Day 1 becomes the anchor. Extend, the run-out banner, its reminder and the
server's `CycleCalendar` then all count from the day the new rhythm really started, with
nothing new for any of them to learn. §14 weighed a separate offset column against moving
the date and chose the date, and nothing here changes that reasoning.

The other half is §13's lesson about saving an unchanged form. If the editor showed a
running Cycle's slots as stored, Day 1 would be slot 0 while the calendar has the plan
partway through, and Save would shift every workout. So `cycleDraft` turns the days round
by `(Day 1 − start_date) mod length`, which makes the editor's Day 1 the slot the calendar
already has there:

```
Stored:  start Mon 19 Oct, [Push, Rest, Pull, Rest]
Opened on Sat 24 Oct (today has a session) → Day 1 is Sun 25 Oct, offset 6 % 4 = 2
Editor:  [Pull, Rest, Push, Rest]     Sun Pull · Mon Rest · Tue Push · …  (what is already there)
```

For the same reason the length the editor starts with is what is left of the plan from Day 1
(`duration_days − offset`), not a chip. A running plan's remainder is rarely a whole number of
the 4/8/12/26/52 weeks, so no chip is selected and the line under them reads "Runs until …".
Picking a chip replaces it. Saving an opened, untouched Cycle therefore keeps every session
under its id (`saving a running cycle as the editor opens it changes no session`), and the
Save button stays disabled until something changes anyway. A Free-choice plan has no
rhythm on the calendar to keep, so its stored pattern is shown as it is (Day 1 is its first
slot) with the create flow's 12 weeks, and Save is enabled because leaving Free choice is
itself a change.

### Rejected

- **Re-laying everything from Day 1** (delete every untrained session, then lay). It is
  shorter and leaves the same calendar, but every unchanged day would get a new row, so the
  device would record a server DELETE for each old one and a create for each new one. The
  result is right and the work is repeated every time the user saves. It is §5's argument
  again, on the phone.
- **Resuming "after the last workout" here, as §14 does.** §14 answers "carry on where I
  left off" when leaving Free choice with a pattern already there. An edit answers "from
  now on, this". The user sees the day it starts on and which workout is Day 1 before
  saving, so nothing is inferred for them.
- **The speed-dial button from the create flow.** The editor's Save is pinned at the bottom
  of the body (`docs/food-details-ui.md`), where a floating button would cover it. Two
  plain buttons under the list, "Add workout" and "Add rest day", do the same job and are
  always visible.

### What it costs, and what it does not do

- **Untrained future sessions that don't fit the new cycle go**, including one the user had
  postponed onto a later day and their own picks on a Free-choice plan. That is what
  changing a schedule means (§8), so a save is always confirmed first, with the day the
  change applies from.
- **An old plan with no `duration_days`** (from before the length was kept) opens with 12
  weeks rather than its remainder. Saving it unchanged lays sessions up to 12 weeks from Day 1.
- **The trainer's console** shows a client's own plan with its new start date. It is the day
  the new rhythm began, as in §14.

### Why nothing caught it

Nothing was broken, so there was nothing for a test to catch: the feature didn't exist. But
the trap it had to avoid is the one that caught §13 and §14: a pattern saved without its
anchor still compiles and saves a valid row. The two tests in `extend_cycle_plan_test.dart`
pin the two halves. `a new cycle replaces the untrained days from Day 1, and Extend carries
on its rhythm` checks the end state, the kept rows and the moved anchor (an Extend afterwards
must continue the *new* pattern). `saving a running cycle as the editor opens it changes no
session` checks the rotation. Without the `keep` predicate the first fails, because a kept
day comes back under a new id. Without the rotation the second fails.

### The lesson

An editor for something that is already running opens on what is running, not on what was
first stored. The pattern as saved, the pattern from today and the pattern a save would
lay are three lists that agree only on the day the plan started. Turning the stored one
round to today's is what lets "Save" mean "this, from now on" rather than "start again".
Checking that an untouched save changes nothing is the cheapest test that the editor and
the calendar agree on what "now" is.
