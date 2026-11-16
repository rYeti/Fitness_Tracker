# The trainer's programme library

> **Note (2026-11-16):** `EverySyncedRootHasAnArea` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

A trainer can now build a programme once, keep it in their own library, and hand
a copy of it to as many clients as they like. Until now every plan was built
per client: the Workout Builder created an empty plan for one client and the
trainer filled in its days by hand, however many clients needed the same block.
This document is about how the library was built and why. Very little of it is
a new screen. Most of it is about what "give a client a programme" has to mean
when the client's app can only read rows it owns, why saving a programme and
assigning one are different kinds of write, and the four places where a
correct-looking version would have passed every test and been wrong.

---

## 1. What existed, and what didn't

The idea was already half-present, which is its own trap. `WorkoutPlanTemplate`
was a table with a name, a one-line description, an icon and a days-per-week
number. `GET api/WorkoutPlanTemplate` listed it, and the Workout Builder's
create form showed the list under "Start from a template". Tapping a row **only
filled in the plan's name** — the form's own comment said so: "the plan
endpoint has no template field, so this is a shortcut for the trainer, not a
server-side link". The entity carried a TODO that is worth quoting because it is
the whole design question in one sentence: *how the template's actual
days/exercises are represented … needs a decision before the "start from
template" flow can create a real WorkoutPlan from this row.*

It was never answered, and nothing forced it to be: no code seeded the table, so
the list was always empty, and an empty list renders as a form with no template
card on it. A feature that has never had a row cannot fail.

| Need | Where it lives now |
| --- | --- |
| A trainer's own programmes, owned by them | `WorkoutPlanTemplate.TrainerId`; `WorkoutPlanTemplateDay` and `WorkoutPlanTemplateExercise` beneath it |
| Building one, with no client involved | `api/TrainerConsole/programmes` (`TrainerProgrammeController` → `TrainerProgrammeService`) |
| Giving a client a copy | `POST api/TrainerConsole/programmes/{id}/assign` → `WorkoutPlanRepository.CreatePlanWithWorkoutsAsync` |
| The editor | The Programmes section (`programmes_screen.dart`), built from the Workout Builder's own day editor (`widgets/day_editor.dart`) |
| Choosing which clients | `assign_programme_sheet.dart`, through `ProgrammeAssigner` |

## 2. A client gets a copy, never a reference

The first decision is the one every later one hangs from, and it is the same
decision the codebase has made twice before. A trainer's own exercise is *given*
to a client by copying it (`docs/trainer-workout-builder.md` §2a), and a trainer's
meal template is *sent* as a copy (`docs/trainer-nutrition-targets.md` §8). The
reason is the same each time: the client's app can only resolve rows it owns, and
a reference to the trainer's row stops working the day the relationship ends.

A programme has a second reason of its own, and it is the stronger one. A
programme is edited. A trainer who spots a better squat progression in week
three fixes the programme — and if the client's plan *were* the programme, that
fix would rewrite the block a client is halfway through, under their feet, with
their logged sessions pointing at days that have just changed shape. The whole of
`docs/trainer-session-review.md` is about what happens when a row that records a
point in time is read as the present. A copy makes the question disappear: the
client's plan is theirs, edited only by the trainer's per-client Workout Builder,
exactly as every other plan already is.

What the copy costs is that **fixing a programme does not fix the plans already
made from it.** That is intended, and it is the first item in §9 because someone
will ask for the other behaviour. It is a different feature — push an update to
everyone who holds this — and it needs a story for the clients who have already
trained against the old days.

The copy is shaped like a plan the builder would have made: a `WorkoutPlan` with
`IsFreeChoice` set and `AssignedByTrainerId` marking it as the trainer's, its
`Workout` days with the same marker, `WorkoutExercise` rows and one
`WorkoutSetTemplate` per prescribed set. That sameness is deliberate. The device
already pulls and renders those rows, the live-update interceptor already stamps
them, and so an assigned programme reached the client's phone with **no change to
the app's sync code at all** — which is the only reason a feature this size has no
new drift schema.

## 3. Where the library lives, and the one that leaked

There were three places a programme could be stored, and the choice among them is
worth the paragraph because two of the three work.

**A trainer-owned `WorkoutPlan`.** The trainer is also a ForgeForm user. A plan
with `UserId = trainer` would sync into the trainer's own trainee app, appear on
their Gym tab and count against their free plan's single plan. Nothing would say
so at the time; it would be a trainee-app bug reported months later by a trainer
who found their library in their own workouts.

**A JSON column.** Cheapest to write. But the server has to read the content
anyway — to check that each exercise exists, and to copy the days into a client's
plan — and the repository's rule is that a blob the server never parses is the
only kind it may store opaquely (`ExtendedNutrientsJson`, chat bodies). This one
is parsed on every assign.

**Normalised tables under the stub (chosen).** `WorkoutPlanTemplate` gains a
nullable `TrainerId`, with `WorkoutPlanTemplateDay` and
`WorkoutPlanTemplateExercise` beneath it, and the stub's TODO is answered rather
than orphaned. A row with no trainer is a built-in template, which is what the
table always claimed to be. `TargetReps` is a `List<string>` primitive collection
(`text[]` on Postgres, JSON on the SQLite the tests use), which is new to this
codebase and is supported by the EF 8 provider it runs on. Nothing here is an
`ISyncRoot`: the library never reaches a device, so it has no `UpdatedAt` stamp
from the interceptor and no row in `DataAreas`, and
`EverySyncedRootHasAnArea` correctly has nothing to say about it.

### The leak the empty table was hiding

`WorkoutPlanTemplateRepository.GetAllAsync` was `ToListAsync()` over the whole
table, behind `[Authorize]` and nothing else. While every row was a built-in
that was correct. The moment the table also held trainers' libraries it became an
endpoint that listed **every trainer's programmes to every signed-in user**, and
shipped Android builds still call it. It now filters `TrainerId == null`, and the
test that pins it adds a built-in row *and* a trainer's, because a test that only
checked "the library is private to its trainer" would pass against the old query.

Nothing flagged this. The compiler had no opinion, the existing tests had never
put a trainer row in the table, and a review of the diff would have read a repository
file the change had no reason to touch. A table that gains a second kind of row has
changed what every existing query over it means, and the queries are exactly the
code a change like this does not edit.

## 4. A programme is a document; a day is a screen

The Workout Builder saves one day at a time because a client's workouts are
separate rows with separate histories: a day has logged sessions hanging off it,
so a save has to match entries by *both* the `WorkoutExercise` id and the exercise
id, or a swap would silently reattribute a client's squat history to a bench press.
All of §3 of `docs/trainer-workout-builder.md` exists for that.

A library day has no history. Nothing refers to it — a client's plan is a copy made
at a moment — so none of that machinery is needed, and a programme is saved the
simple way: `PUT api/TrainerConsole/programmes/{id}` takes the whole document and
makes the stored programme equal it. A day whose id is one of this programme's keeps
its row; any other day is new; a day left out is removed; each day's exercises are
replaced wholesale. Two details earn a comment in the repository:

- **A day id that belongs to another programme is never adopted.** It is treated as
  a new day. Otherwise a request could claim a row a different programme holds, and
  the row would move.
- **Replaced exercises come back under fresh ids**, because re-using the old ones
  makes EF track a delete and an insert of the same key in one save and throw.

The editor, though, is a screen of one day at a time, because that is what fits and
what the builder trained trainers to expect. So a *day* save in the console sends the
*whole programme*, and that has consequences the builder never had to think about.
They are the three rules in `ProgrammeLibraryProvider`'s header, and each is a mistake
that compiles:

1. **The body is built inside the write, from the programme the server last
   confirmed** — never from what was on screen when the button was pressed. A body built
   at press time and sent after an earlier save settled would carry the older copy of
   every other day.
2. **Writes go one at a time.** Two saves in flight would both be built from the same
   confirmed programme, and the second would take the first's day back out. This is the
   same reason the nutrient pins refuse a second write while one is in flight.
3. **A day the trainer did not edit is sent exactly as the server holds it** — not
   trimmed, not tidied. The edited draft drops blank reps; `_dayDraftOf` does not, so
   saving Tuesday never alters Monday. The test seeds Monday with a blank rep, a
   superset group and a padded note for exactly this.

None of the three can fail a type check or a test that saves one day and reads it back.
Each one needs two saves, or two days, or an overlap in time, to show.

## 5. A reference is checked when it is introduced, not each time it is carried

A programme names exercises by id, with no foreign key — the same decision, for the
same reason, as `WorkoutExercise.ExerciseId`. A trainer may delete an exercise of
their own, and that must not be blocked, and must not silently delete the entry from
the programme. But then a stored programme can name an exercise that no longer exists,
and three code paths have to decide what that means.

| Path | Rule | Why |
| --- | --- | --- |
| `GET` a programme | The entry is returned, `exerciseMissing: true`, with no name | The editor shows "Deleted exercise — swap it before assigning" in words and a badge, not colour alone |
| `PUT` a programme | An id must be a system exercise, one of the trainer's own, **or one the programme already stores** | The editor saves one day over the whole document. Refusing every stored stale id would fail the save of *every other day* in the programme the moment one exercise was deleted |
| `assign` | A stale id refuses the whole assign with `400 {unknownExerciseIds}` and **creates nothing** | The alternative is a client plan with a hole in a day, or one that quietly dropped the entry |

The middle row is the interesting one, and it generalises: **validate a reference where
it enters, not on every pass through.** The check that would have been "obviously
correct" — every id in every PUT must exist — turns one deleted exercise into a
programme the trainer cannot edit at all.

"Creates nothing" is stronger than it looks. Assigning copies the trainer's own
exercises into the client's library (`ExerciseService.CopyExerciseAsync`, idempotent on
`SourceExerciseId`). The old resolver copied as it went, so a prescription that failed
on its third exercise had already copied the first two to the client. The resolver moved
into `ExerciseService.ResolvePrescriptionAsync` and now **classifies every id first and
copies only if none is unknown**, which fixes the Workout Builder's save path too. The
test asserts the client has no plan, no workouts *and no exercise copy* afterwards; the
last assertion is the one the old order would have failed.

Classifying first only covered an unknown id. A plan that then **failed to save** (a database
error, a lost primary-key race) still left the copies, because each had been saved on its own
before the plan was tried, and the client's phone would sync two custom exercises from an assign
that reported failure. The assign now passes `ResolvePrescriptionAsync` a list
(`unsavedCopies`): the copies are built, not saved, and `CreatePlanWithWorkoutsAsync` adds them
to the plan's own `SaveChanges` (§6). `FindOrBuildCopyAsync` is the one place a copy is made, so
the Workout Builder's path, which passes no list, still saves as it did.

## 6. Assigning is one write, and "idempotent" has to survive a whole plan

A client's copy is a plan, its days, their exercises and their sets: dozens of rows. The
console's request can time out after the server has committed all of them, and the
trainer's retry must not make a second plan.

The meal-template send already solved this for one row. The console mints the copy's id
and keeps it for the retry; the server resolves it through
`ClientIds.CreateOrResolveAsync`, and a request naming an id that already exists
returns the existing copy **unchanged** — re-applying the programme would overwrite
whatever the client or a later edit had done to it since. For a single row that is
the whole story. For a plan it raises a question the meal template never had: if the
plan id exists, does every day exist?

It does, because the copy is built in memory and stored with **one `SaveChanges`**
(`CreatePlanWithWorkoutsAsync`). One save is one transaction, so a plan is either there
with every day it was created with or not there at all. "The plan id exists" can be
trusted to mean "the copy is whole", and that is why the workouts need no console-minted
ids of their own — only the plan is the retry's identity. The exercise copies the days
need are in that same save, so they are as whole as the rest: all or nothing.

A plan id the client has **deleted** is refused with `410` (the `WorkoutPlan` tombstone,
checked the way the meal-template send checks its copy's). Without it, a retry that arrives
after the client deleted the copy would insert it again under the tombstoned id, deactivate
the client's current plan if `makeActive`, and give a phone whose cursor predates the
tombstone both the row and its deletion. The `ClientIdGoneFilter` makes it a 410 from the
action, as everywhere else.

### Why there is no outer transaction

The tempting design wraps the existing services — create plan, create workout, add
exercises, add sets — in a `BeginTransaction`, which would also be atomic. It would be
wrong on Postgres and right on SQLite, and the tests run on SQLite.

`ClientIds` handles two concurrent requests with the same new id by letting the loser
fail on the primary key, catching the `DbUpdateException` and **resolving the id again**,
which now finds the winner's row. On Postgres a failed statement inside a transaction
aborts the *whole* transaction; the re-read that resolves the id would then throw, and
the concurrent case would become a 500 instead of the second request returning the first's
plan. SQLite does not abort a transaction on a failed statement, so the suite cannot show
this. It is the clearest example in the repo of a rule that cannot be tested where it
is cheapest to test it.

So the concurrent case was tested where it can fail. Against a real Postgres 16 with the
migration applied, three simultaneous assigns naming one new plan id all answered `200`
with that plan, and the client had exactly one plan with exactly two workouts under it.

The same was run again for the copies: a second request commits the plan id between the
loser's lookup and its insert, so the loser's one save fails and Postgres aborts it. The
loser resolves the id again without throwing, answers the winner's plan, and the client has
**no** orphan exercise copy; with the copies saved ahead of the plan, as they were, there is one.

## 7. The console

**One assigner for the console.** `ProgrammeAssigner` is the meal-template send's rules
lifted out of `NutritionProvider` — the in-flight guard before the first `await`, the
copy id kept only after an answer that may not have arrived — and owned by
`TrainerConsoleHome`. Both places that assign share it: the Programmes section, and the
Workout Builder's "Start from a programme" card. A failed assign in one that is retried
from the other names the same copy.

**The card's list is the trainer's, not the client's.** The builder's programme list used to
be read once per client and then only while the first load had not landed, and any failure
was turned into an empty list, so the card said "No programmes yet" for a read that failed
and never saw one built in the Programmes section. The read now returns null on failure
(`programmesFailed`: the card says so and offers Retry, and keeps what it had), and the list
is read again whenever the create flow is what is shown, on every refresh, when the builder
is shown again after another section (`Visibility`), and on Retry. Nothing about the client
moves the list, so no live event would ever have refreshed it for the right reason.

The two helpers it needs — `mayHaveReachedServer` and `isLicenceLapsed` — moved out of
`NutritionProvider` into `request_failure.dart` rather than being copied, and the meal
template send now uses them too.

**The repository must not hide what the retry rule needs.** The builder's
`_asWorkoutSaveException` turns every failure other than 400 and 409 into
`WorkoutSaveFailure.other`. For a programme create or assign that is wrong: "a timeout"
and "a 503" are exactly the failures after which the id must be *kept*, and `other`
erases which one it was. So the programme calls convert only a 400 **whose body carries
`unknownExerciseIds`** (a stale exercise) and rethrow everything else as the `DioException` it
was. A bare status was not enough: the DTO's `[MaxLength]` and `[Range]` answer 400 too, and a
trainer who typed a 201-character day name was told to look for a deleted exercise.

**One day editor.** The Workout Builder's day form, exercise cards, set chips and picker
were private widgets over `WorkoutBuilderProvider`. They are now
`widgets/day_editor.dart`, over a small `DayDraftEditor` interface that both providers
implement, with saving, deleting and creating an exercise passed in as callbacks and the
"which client's plan is this" line passed in as a `header`. The edit operations moved onto
`WorkoutDraft`, so the builder's provider and the library's differ only in the
`notifyListeners` around them. This was done as its own commit, with the builder's
existing screen and provider tests unchanged and green, before any feature code was built
on it.

**The builder's template card now lists the trainer's programmes.** One tap assigns a
copy as the client's current plan and opens it, which is what the design handoff
describes ("template-list rows switch into edit mode"). The programme list is a side read:
if it fails the builder shows no programmes rather than an error, because a library that
cannot be read must not take the whole builder down with it.

## 8. Two bugs this found that were already there

**The builder dropped supersets on every save.** `WorkoutExerciseDraft` had no
`supersetGroupId`. A day was loaded with each entry's group, edited, and sent back
without one — and the server treats the request as the whole document, so each save
took every entry out of its superset. Nothing flagged it because no part of the console
sets a group, so a day built in the console has none to lose; a day the *client* grouped
on their phone loses it the first time the trainer edits that day. A save-and-read-back
test of a day with no supersets is identical before and after. The field is now carried
through, and the draft test pins a group surviving the trip.

**Scheduling a plan threw on two workouts with the same name.**
`ScheduleClientPlanAsync` built `ToDictionary(w => w.Name)` over all of the client's
workouts. Names are not unique, and assigning one programme to a client twice — which is
now a routine thing to do — produces two workouts called "Push". The lookup now prefers
the plan's own workout of that name. A test assigns the same programme twice and schedules
the first plan.

## 9. What is deliberately not here

- **Updating plans already assigned.** See §2. A library edit reaches no client.
- **A limit on the number of programmes.** `docs/trainer-licensing.md` limits seats, not
  templates, and this change defines no quota. Writes need an entitled licence like every
  other console write; deleting one does too, because deleting a library programme gives
  no client anything back.
- ~~**A free client's one-plan limit still counts an assigned plan.**~~ It no longer does:
  schema 50 gave the device the flag, and the check counts only the user's own plans
  (`docs/trainer-plan-schedules.md` §9).
- **No "already assigned" hint** in the sheet. The trainer can assign the same programme to
  the same client twice, and gets two plans.
- **A programme's days have no guaranteed order on the client's side.** `WorkoutPlanWorkout`
  has no position column; the library keeps its own order, the copy does not.
- **Two consoles of one trainer are last write wins.** Nobody else writes to a trainer's
  library, so nothing pushes it live and nothing refreshes it. A second tab's stale save
  replaces the first's.
- **No superset editing.** The group survives a save now, but nothing in the editor sets one.
- ~~**Free choice only.**~~ An assign now takes a schedule, Free choice or a Cycle, chosen
  per client; see `docs/trainer-plan-schedules.md`.

## 10. How it was checked

| What | Where |
| --- | --- |
| Ownership, the built-in list not leaking, document replace, stale-exercise rules, copy shape, independence, idempotent retry, one copy of an exercise, nothing created on refusal, `makeActive`, account deletion, every write needing a licence | `FitTracker.Api.Tests/TrainerProgrammeLibraryTests.cs` |
| Migration and snapshot | `dotnet ef migrations has-pending-model-changes`; the migration's SQL generated and read; applied to a real Postgres |
| The race, the stale exercise and the copy against a real database | A scripted run against the API on Postgres 16 (§6) |
| The drafts | `test/trainer_console/workout_draft_test.dart` |
| The assigner's id rules | `programme_assigner_test.dart` |
| Whole-document writes, one at a time, built from the confirmed copy | `programme_library_provider_test.dart` |
| The four states, the editor, the assign sheet, the phone's pages | `programmes_screen_test.dart` |
| The builder's card | `workout_builder_screen_test.dart` |
| That the section does not fetch until it is opened | `shell_test.dart` |

The migration and snapshot were written by hand — see the note at the top of
`20261007120000_AddTrainerProgrammeLibrary.cs` — and checked by the tooling rather than
trusted.

## 11. The general lesson

Three things here were fine in isolation and wrong in combination, and each is the shape of
a mistake the compiler cannot see:

- **A table that gains a second kind of row changes the meaning of every query that was
  already over it.** The built-in list was correct for a table of built-ins and a data leak
  for a table of everyone's libraries, and it was in a file the change had no reason to open.
- **A guarantee that holds on the cheap test database may be the opposite on the real one.**
  An outer transaction around `ClientIds` is atomic on SQLite and a 500 on Postgres. The rule
  was written down, and then the case it protects was run where it can fail.
- **A save that sends a whole document makes every field a field the editor owns.** The
  superset group was never edited, so it was never noticed to be missing from the request —
  until the request was the document. The same shape recurs whenever a screen edits part of
  something the server stores whole.
