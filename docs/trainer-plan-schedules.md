# Plan schedules: Free choice, a Cycle, and who owns the calendar

A trainer can now decide, every time a plan reaches a client, whether the client
picks a workout each day (**Free choice**) or follows a **Cycle** the trainer lays
out: a repeating list of days, rest days included, run for a number of weeks from a
start date. It works both when a programme from the library is assigned and when a
custom plan is built for one client in the Workout Builder, and a trainer can
change the schedule later. The words are fixed in `GLOSSARY.md`.

This document is about the first two parts of that work: the console and the API (§1–§8),
and the phone learning which plans are a trainer's, so the client can't switch a trainer's
Cycle to Free choice (§9). A third part follows: the "plan is running out" alerts with an
Extend action on both sides. Its sections will be added here as it lands.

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
tomorrow counts tomorrow as slot 0. A new `CycleStartDate` column would have kept the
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
- **Running out, and Extend in the console.** The endpoint is here (§5); the alerts
  and buttons come with the third part.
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

The flag is also the only thing PR3's "who gets told the plan is running out" needs: the
owner of the schedule is the trainer on a plan with the flag, and the user on one without.

## 10. How it was checked

- `dotnet test`: 758 passing, including nine new schedule tests in
  `TrainerProgrammeLibraryTests` and the interleaved-delete test in
  `SyncChangeTrackingTests`. The two tests of the removed endpoint were rewritten
  against the new one.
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

## 11. The general lesson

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
