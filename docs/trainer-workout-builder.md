# The Workout Builder: how a prescription reaches a client, and why it isn't a reference

A walkthrough of what it took to let a trainer actually build a client's
workouts — not just name and assign a plan — written to be read on its own.
It covers the trap that isn't visible from either side of the diff, the
sync gap that would have made "edit" a console-only illusion, and the
decisions that don't show up just from reading the code.

Line references are to the commit that introduces this document.

---

## 1. What was actually wrong

The Trainer Console's Workout Builder could create a `WorkoutPlan` — a name,
a description, a start date — and assign it to a client. That was the whole
feature. The screen said so plainly, in a card headed "Exercise editing isn't
available yet": `WorkoutPlanRequestDto` carried plan metadata only, and there
was no trainer-facing endpoint for a client's actual workouts. A trainer could
hand a client a folder with a label on it and nothing inside.

The gap wasn't a missing screen. `IWorkoutService`, `IWorkoutPlanService` and
their repositories already had every operation a workout editor needs —
create, update, add an exercise, replace its set templates, retire an
exercise that has logged history against it — because the trainee's own
workout builder (`gym_tracking/presentation/view/workouts/`) already uses all
of it. What didn't exist was a way for a *trainer* to call any of it on
someone else's account. Every one of those methods takes a `userId` and
trusts the caller is that user. `TrainerConsoleService` is the one place in
this codebase that is allowed to act as a client on the client's behalf, and
only after checking `IsActiveTrainerOfAsync` — see the class doc comment on
`ITrainerConsoleService`. The actual work in this change is almost entirely
in that service: passing `clientId` through to services that already do the
right thing, and handling the two places where "trainer" and "client" are
different accounts stops being free.

## 2. The exercise-visibility trap

`ExerciseRepository.GetAllExercisesAsync(userId)` returns system exercises
plus that user's own. That's correct and long-standing: a user's custom
exercise is private to them. It is also, on its own, enough to make a
trainer-authored prescription silently unusable.

Say the trainer types up a movement of their own — "Cable Iso Row," say —
and prescribes it to a client. The naive version of `CreateClientWorkoutAsync`
just writes `new WorkoutExercise { ExerciseId = dto.ExerciseId, ... }` with
`UserId = clientId` on the *workout*, same as the trainee's own create flow
does. That compiles. The API returns 200. And the client's app will never
show it.

Not because anything crashes — because `WorkoutExercise.ExerciseId` carries
no foreign key (see the comment on it in `AppDbContext.cs`; exercises can be
seeded client-side, so the column is deliberately unconstrained), and the
client's own sync pull resolves it by asking *its own* `Exercise` table for a
row with that server id. The trainer's exercise was never given to the
client, so that table has nothing. `SyncService._pullWorkouts` already has a
comment for exactly this shape of failure, written for a different exercise
(a retired one) but true here too: skip the reference and you've merely
declined to say what actually happened. Per
`docs/sync-dangling-references.md`, the client's pull logs a warning and
moves on — the exercise doesn't appear, the set templates under it don't
either, and nothing about the response the trainer got back suggested any of
that.

This is the failure mode the rest of this document keeps returning to: a
value that is perfectly valid on the writing side and silently unusable on
the reading side, in a schema that has nothing enforcing the relationship
between them. The compiler has nothing to say about it. Neither does a
passing `dotnet test`, unless a test specifically constructs the
cross-account case — which is exactly what
`FitTracker.Api.Tests/TrainerWorkoutBuilderTests.cs` now does.

### 2a. Two ways to fix it, and why only one survives the relationship ending

The obvious-looking fix is to widen visibility: let a client's exercise
picker also see their trainer's exercises, so the reference resolves. Rejected,
for a reason that only shows up later — when the relationship ends. A
`TrainerClient` going inactive doesn't rewrite history: the client keeps
every workout they were prescribed, and keeps training it. If prescribing a
trainer's exercise had meant *referencing* the trainer's row rather than
owning a copy, every workout built on it would start silently failing to
resolve the moment the relationship lapsed — the exact same "compiles, 200s,
resolves to nothing" failure, just deferred to a later and less obvious
trigger. A client shouldn't lose access to a lift they've been doing for six
months because they switched trainers.

So prescribing a trainer-owned exercise **copies it**:
`TrainerConsoleService.ResolvePrescribedExerciseIdsAsync`
(`FitTracker.Api/Services/TrainerConsoleService.cs`) checks, for every
exercise id in the prescription, whether the client can already see it; if
not, whether it's the *trainer's* own (an ownership check done **before**
copying anything, precisely so a stranger's private exercise can't be
smuggled through the same path); and only then calls
`IExerciseService.CopyExerciseAsync`, which creates a new `Exercise` row
owned by the client. The client's `api/Exercise/UserExercise` endpoint and
`SyncService._pullCustomExercises` already serve and pull exactly this shape
of row — a user's own custom exercise — so the copy reaches the device with
**zero client-side changes**. It even pulls in the right order already:
`pullAll()` runs custom exercises before workouts, which is exactly the
order a workout referencing a freshly-copied exercise needs.

Copying needed one new column to be idempotent:
`Exercise.SourceExerciseId` (nullable, no foreign key — same reasoning as
`WorkoutExercise.ExerciseId`: the copy must stay resolvable even after the
trainer edits or deletes their original). Without it, prescribing the same
trainer exercise to the same client twice would grow their library by one
exercise every time the trainer hit Save. `ExerciseRepository.GetCopyAsync`
checks for an existing copy by `(sourceExerciseId, ownerId)` before creating
a new one.

One consequence worth being explicit about: the copy is a snapshot, not a
link. If the trainer later renames their master exercise, clients who
already have a copy don't see the rename. That's the right default, not a
shortcut — a trainer maintaining a shared "Cable Iso Row" for their whole
roster shouldn't have a wording tweak for one client change what every other
client sees mid-plan.

## 3. Editing without disowning logged history

A workout the trainer edited a week ago may already have sets logged against
it. The identity of a `WorkoutExercise` row matters for exactly the same
reason it matters on the trainee's own side (see
`docs/sync-dangling-references.md` again): a `WorkoutSet` is stamped against
a *`ScheduledWorkoutExercise`*, which in turn points at a `WorkoutExercise`
row, not at an exercise definition. Delete the row and reinsert an
equivalent one, and the history under it has nothing left to point at.

`ClientWorkoutRequestDto` sends the whole prescription as one document, not
a stream of add/update/delete calls — a Save button and half-applied writes
don't mix. Each incoming exercise entry optionally carries the `id` of the
`WorkoutExercise` row it's meant to keep. The diff in
`TrainerConsoleService.ApplyExercisePrescriptionAsync` treats an entry as
"kept" only when **both** the id and the exercise id match an existing live
row:

- Same id, same exercise → `UpdateWorkoutExerciseAsync`: order, notes and
  superset grouping change; the row and its history don't move.
- Same id, *different* exercise → not a match. This is a substitution, and
  it's handled as remove-then-add: the old row goes through
  `DeleteWorkoutExerciseAsync` — which already retires rather than deletes
  when the client has logged sets against it — and a new row is created for
  the new exercise. Reusing the row for a different lift would silently
  reattribute the client's squat history to whatever now occupies that slot.
- No id, or an id that no longer matches anything live → a new row.
- A previously-live row absent from the payload entirely → removed the same
  way a swap's old half is: retired if it has history, gone if it doesn't.

Set templates are simpler because there's no history to protect at that
level — a `WorkoutSetTemplate` is a *prescription*, not a log — so each kept
or newly-created exercise gets `IWorkoutService.ReplaceSetTemplatesAsync`,
a small addition next to the existing `AddSetTemplatesBatchAsync`. That
method couldn't be reused directly: it early-returns on an empty list on
purpose, because it serves the trainee's own sync push, where an empty batch
means "nothing new to send." The Workout Builder needs to be able to say
the opposite thing — "this exercise now has zero prescribed sets" — so it
gets its own method rather than that early return being changed out from
under the push.

## 4. The sync gap that would have made "edit" console-only

None of the above reaches a client's phone without one more fix, and it's
the one that's easiest to miss because nothing about the API is wrong.
`SyncService._pullWorkouts` (`fittnes_tracker/lib/core/network/services/`)
opened with:

```dart
if (await _db.workoutDao.getWorkoutByServerId(workoutServerId) != null)
  continue;
```

Every other pull in this file has the same shape, and until now it was
correct everywhere it appeared: the trainee is the only writer of their own
workouts, food items, weight logs. Once you've pulled something, there's
nothing else that changes it, so re-pulling is just wasted work to skip.
That assumption is exactly what a trainer editing a client's workout from
the console breaks. The API call succeeds. The server's row changes. And a
device that already holds the workout — which, for an existing client, is
every device — never asks about it again, because the pull's first line
told it not to. The feature would have worked in the console and nowhere
else, which is a worse failure than not shipping it at all: the trainer sees
their edit saved and has no way to know the client never received it.

The fix (`_reconcileWorkoutFromServer`, added next to `_pullWorkouts`)
mirrors the identity-preserving logic from section 3, one layer down and
in the other direction — reading the server's copy back onto the device
instead of writing the device's copy up to the server. It runs only when
the local workout is `SyncStatus.synced`:

```dart
if (SyncStatus.values[existingWorkout.syncStatus] == SyncStatus.synced) {
  await _reconcileWorkoutFromServer(existingWorkout, w);
}
```

A dirty local copy — `pending`, `pendingUpdate` or `pendingDelete` — is the
device's own change that hasn't reached the server yet. Reconciling over it
would silently discard that change in favor of a server copy that doesn't
know about it. This is the same lesson
`docs/sync-account-switch-duplication.md` already drew from the opposite
direction (a `syncStatus` that's never flipped is an edit that never leaves
the device); here the risk runs the other way — a `syncStatus` read
carelessly would let the *server* clobber a device's own unsent edit. The
check is applied twice more, at finer grain, for the same reason: once per
exercise (a workout can be clean while one of its exercises is mid-edit
locally) and once per exercise's set templates (an exercise can be clean
while its own sets aren't). Skipping at the wrong granularity would either
under-protect a dirty child row or over-protect siblings that are actually
safe to refresh.

An exercise the server no longer lists at all — not flagged `removedAt`,
just absent — is treated exactly like one that is: retired
(`syncStatus = 4`), never deleted outright. The reasoning is identical to
the reasoning already documented for `removedAt`: a `ScheduledWorkoutExercise`
on this device may still point at that row, and dropping it out from under
that reference reproduces the exact bug `docs/sync-dangling-references.md`
exists to describe, just triggered by an edit instead of a delete.

Plan membership gets the lighter version of the same treatment
(`_addMissingPlanWorkoutLinks`): a trainer adding a day to a plan that
already exists on the device needs that link to arrive too. It's additive
only — links are added, never removed — because neither this method nor
`_pullScheduledWorkouts` has a path for deleting a scheduled session the
server stops reporting. A server-side removal here would either leave a
stale link behind or, worse, strand a session on the device with nothing
account for it. The same reasoning is why the optional cycle-schedule
endpoint (`ScheduleClientPlanAsync`, `docs/…` below) only ever adds
sessions for dates that don't already have one.

*Later:* that constraint no longer holds — a session the server deletes now
reaches the phone as a tombstone — and the endpoint has been replaced. See
`docs/trainer-plan-schedules.md` §1.

## 5. What's deliberately not here yet

- **Prescribed weight and RPE.** The design's SET / REPS / WEIGHT / RPE table
  only has a home for reps: `WorkoutSetTemplate` (server) and
  `WorkoutSetTemplateTable` (client) store `TargetReps` alone. Adding the
  other two means a migration and a client schema bump on both sides, plus
  the sync fields to carry them — real scope, not a UI gap. In the meantime,
  weight and RPE guidance goes in the per-exercise coach note (`Notes` on
  `WorkoutExercise`), which this change also makes visible to the trainee for
  the first time — it round-tripped through sync already, but nothing on the
  trainee side ever rendered it. It now shows, read-only, in both the
  workout overview and the set-focused view, visually distinct from the
  client's own editable note beneath it.
- **A UI for the cycle-schedule endpoint.** *(Done, differently: the endpoint
  was replaced by a schedule a trainer picks at create, at assign and later —
  `docs/trainer-plan-schedules.md`. What follows is the original note.)*
  `ScheduleClientPlanAsync` exists
  and is tested — a trainer can lay a weekly cycle of named days across a
  plan's duration, additive-only for the reasons in section 4 — but nothing
  in the Workout Builder screen calls it yet. Plans built through the console
  today are free-choice: the trainer builds the days, the client picks which
  one to train, the same way a client's own free-choice plan already works.
  Wiring a calendar/cycle picker into the screen is a follow-up, not a gap in
  the backend.
- **Starting a plan from a template** is no longer a name pre-fill. The create form's
  card now lists the trainer's own programme library, and a tap assigns the client a copy
  as their current plan and opens it. A programme is built once in the Programmes section
  and assigned to as many clients as the trainer likes; see
  `docs/trainer-programme-library.md`. (The built-in `WorkoutPlanTemplate` rows the card
  used to list were never seeded, so it had always been empty.)
- **Swapping which exercise a picked entry prescribes, from the UI.** The
  backend distinguishes a swap from a remove-and-add (section 3) and is
  tested for it; the screen itself only exposes remove-and-re-add, which
  produces the same end state. A dedicated "replace this exercise" action is
  a smaller follow-up than either of the above.

## 6. The general lesson

Every failure this change had to guard against has the same shape: a value
that is completely valid where it's written and silently unusable where it's
read, in a boundary nothing but application code enforces. `ExerciseId` on a
`WorkoutExercise`, `ScheduledDate` on a workout the pull can't delete,
`SourceExerciseId` with no foreign key — none of these are typed as "might
not resolve." They're `Guid`, not `Guid?`, and the schema has no constraint
saying so. The type system will wave through a reference to data the reader
can never see, every time, because from where the write happens that data is
real. The only place that fact becomes visible is downstream, after the
values have already crossed an account boundary or a device boundary the
writer wasn't thinking about — which is exactly why `dotnet build` and a
green `flutter test` run had nothing to say about any of the three bugs this
document walks through, and why each of them needed a test that specifically
constructs the cross-boundary case to catch.

## 7. The read path nobody had folded, and a phone screen with no room for the thing it's for

Two reports came in together — a client's workout showing duplicate and
"deleted" exercises and sets in the console, and the exercise editor on
mobile being too cramped to use. Neither needed a migration; both were fixed
by looking at code that already worked correctly *somewhere else* in this
codebase and asking why the Workout Builder wasn't doing the same thing.

### 7.1 A fold that three other readers already had, and the builder didn't

`docs/trainer-console-duplicate-rows.md` had already named the shape of this
bug once, for `WorkoutExercises`: rows written before adding an exercise
became idempotent per `(WorkoutId, ExerciseId, OrderPosition)` slot are still
in the database, will never be deleted (this is a training log), and every
reader has to fold them on the way out. Three readers already did — the sync
client (`_collapseDuplicateServerExercises`, `_collapseDuplicateSetTemplates`
in `sync_service.dart`) and Session Review (`CollapseDuplicateEntries`,
`TrainerConsoleService.cs:564`). `TrainerConsoleService.ToClientWorkoutDto`,
the mapper behind the Workout Builder's read and every save response, still
only filtered `RemovedAt == null`. A duplicate slot rendered as two
exercises; a prescription re-saved under the old append-not-replace bug
rendered as three times its actual set count; an exercise the client deleted
on their device — which only ever unlinks the *one* row their local pull had
already collapsed onto — left its untouched twin sitting server-side with
nothing to delete it, for the builder to be the first screen ever to show.

None of this tripped a test, because none of the tests for this endpoint
constructed the dirty-data case — the only assertion against
`GetClientWorkoutsAsync` before this change was `Assert.Empty` on a workout
with nothing in it at all. A green `dotnet test` run says the *clean* path
works; it says nothing about rows a bug five releases ago already wrote and
this table will hold onto forever.

The fix (`ToClientWorkoutDto`, `TrainerConsoleService.cs:1128-1213`) folds on
the same two keys the other three readers already use — `(ExerciseId,
OrderPosition)` for exercises, `SetNumber` for set templates — specifically
*because* they're the same keys, not out of convenience. Reusing the write
path's own idempotency key (`WorkoutRepository.AddExerciseToWorkoutAsync`,
the slot check at line 158) means the read fold and the write path can never
quietly disagree about what counts as a duplicate; a fold with its own
separate notion of identity is a second place for that definition to drift
from the first, which is exactly what `trainer-console-duplicate-rows.md`
warned about the second time this shape of bug showed up.

**The one way this fold couldn't just copy Session Review's.** Session
Review reports a session's history; if two twins in one slot both carry
logged sets, it keeps both, because there's no way to merge two sets of real
training history and showing both is the honest answer. The Workout Builder
is an editor. It has to return exactly one `Id` per slot, because that `Id`
is what the trainer's next save echoes back — and `UpdateClientWorkoutAsync`
treats an omitted `Id` as "gone," retiring or deleting whatever the payload
doesn't mention. Handing back two ids on a slot the fold ostensibly
collapsed to one exercise would mean the *next* save silently drops one
of them. So the survivor has to be chosen, not merely narrowed down: the
twin with logged sets, via a new one-query-per-request lookup
(`WorkoutRepository.GetWorkoutExerciseIdsWithLoggedSetsAsync`, line 309),
tie-broken by the lowest `Id` for a result that's stable between requests.
That, in turn, is what makes the self-healing property safe: because
`UpdateClientWorkoutAsync` diffs against the *unfolded* live rows
(`existingLive`, line ~916 — unchanged by this fix), a twin the read-side
fold hid from the trainer is simply an entry that day's next save doesn't
mention, and the existing cleanup pass removes it exactly the way it removes
anything else the trainer took off the day. **Saving a day heals its
duplicates** — confirmed against production data (34 duplicated slots across
six workouts, one holding the same exercise six times over) rather than
assumed, and pinned by a test (`SavingADayRemovesTheDuplicateTheFoldHid`,
`TrainerWorkoutBuilderTests.cs`) precisely because it's a consequence of the
survivor rule, not a separate mechanism — get the survivor wrong and a save
would retire the row the client actually trained against instead of its
empty twin.

An entry whose `ExerciseId` no longer resolves to a live `Exercise` row (the
client deleted their own custom exercise) is dropped for a second, harder
reason than tidiness: `ResolvePrescribedExerciseIdsAsync` rejects an unknown
exercise id with `unknown_exercise` and fails the *entire* save if the
builder ever echoed one back. Showing it and then refusing to save it would
have been a worse failure than not showing it.

### 7.2 A screen where every block fit and the one that mattered didn't

The mobile complaint wasn't about width — it was that at 390×844, the plan
summary, the day's own name/description/difficulty/duration fields, and the
day-selector chips together ran to roughly 700px before a single exercise
was drawn, leaving under 150px for the list the screen exists to show, with
Save scrolled out of reach below it. Every individual block was reasonably
sized. None of them, individually, looked wrong in isolation — which is
exactly why this kind of bug survives: nothing crashes, nothing mis-renders,
a screenshot of any one card looks fine. The defect is only visible as a sum
across the whole column, and nothing short of laying the actual screen out
at phone width and asking "how far down is the first exercise" would catch
it — which is why the regression test for this
(`the first exercise of an existing day is visible without scrolling`,
`workout_builder_screen_test.dart`) measured that number, in pixels,
rather than anything about an individual widget. (Correction, §10: it
measured only that the exercise's name *began* above the bottom edge of a
viewport without the console's app bar and bottom bar in it — presence, not
room — and so went on passing while a real phone had 30 dp left.)

Three changes bought the space back, all gated to `!Breakpoints.isDesktop`
so the desktop layout is untouched: the plan card collapses to one line
(name, active pill, start date — no description) on mobile; the day's own
metadata fields move behind a collapsible section
(`_detailsExpanded`, `workout_builder_screen.dart:860`) that starts closed
for a day the trainer is opening to edit its exercises and open for a new
one that has nothing else yet; and Save/Delete move out of the scrollable
column into a pinned sibling below it, so only the exercise list itself ever
needs scrolling. The collapsible section's one subtlety: collapsing it means
its `TextFormField`s aren't in the widget tree, which also means
`Form.validate()` can't see them — a day saved with an empty name while
collapsed would previously have skipped local validation entirely and relied
on the provider's own empty-name guard alone. `_save()` (line ~900) now
expands the section whenever either the local `validate()` or the provider's
`saveDraft()` fails, so the trainer always ends up looking at the field an
error is actually about, rather than a message with nothing near it to fix.

Fixing the space also surfaced a second, independent bug in the set list
that widening the space wouldn't have caught on its own: `_SetChip`
(`workout_builder_screen.dart:1355`) is stateful, and its
`TextEditingController` was seeded once from `sets[setIndex]` in `initState`
and never re-seeded — built, like everything else in that `Wrap`/`Column`,
by position with no `Key`. Remove the middle set of three and Flutter
reuses each surviving `State` object by its position, not by which set it
used to represent, so the two remaining rows keep showing the *old* values
at their old positions while the underlying data has already shifted. Worse,
because `updateSetReps` writes by index, the next keystroke on either
surviving row would have written that stale on-screen value straight back
into whichever set was really at that index — a set the trainer never
touched. The fix is `key: ObjectKey(entry.sets[setIndex])` at both call
sites (lines 1234 and 1253): `ExerciseSetDraft` is a plain mutable object
with no id of its own, but `removeSet` removes the object itself from the
list, so the *surviving objects' identity* is exactly what Flutter's element
reconciliation needs to reattach the right `State` to the right data
regardless of where it now sits in the list — not a synthetic id manufactured
for the purpose, the same instance the draft has held all along.

### 7.3 The general lesson

Both halves of this have the same shape as `trainer-console-duplicate-rows.md`'s
own closing lesson, applied one level further out: **a fix that lives in one
reader doesn't reach the readers that never got it, and a screen built one
card at a time doesn't add up to a screen that works, even when every card
was reviewed on its own.** The compiler has nothing to say about a mapper
missing a fold three siblings already have, and a passing widget test that
only ever pumps at 1400×1200 has nothing to say about a viewport where the
same widgets, laid out the same way, leave nothing for the one thing the
screen is for. Both needed the actual dirty state — a duplicated database
row, a 390px-tall viewport — constructed on purpose to see at all.

## 8. Deleting a plan, and three things "delete" turned out not to mean

A trainer could delete a single day from the Workout Builder, but not the
plan grouping it belonged to — a permanent "Exercise editing isn't available
yet"-shaped gap, just one level up. Closing it surfaced three more bugs, none
of them in the new code: they were already there, on both sides of the
account boundary, and nothing about adding a plan-delete button would have
made them visible on its own.

### 8.1 What "delete a plan" needed, and why it was small

`DeleteClientWorkoutPlanAsync` (`TrainerConsoleService.cs`) is a short
method: check `IsActiveTrainerOfAsync`, call
`IWorkoutPlanService.DeletePlanAsync(planId, clientId, actingAsTrainer: true)`.
`WorkoutPlanRepository.DeletePlanAsync` already only ever removed the
`WorkoutPlan` row and its `WorkoutPlanWorkout` links — the server's own
cascade (`AppDbContext.cs`) sets `ScheduledWorkout.WorkoutPlanId` to null
rather than deleting anything under it. A plan was already pure grouping
metadata; deleting one was never going to touch a day's exercises, sets, or
logged history, which is exactly why this needed no history check the way
`DeleteClientWorkoutAsync` does one level down — the thing a workout delete
has to protect (a session with logged sets) simply doesn't exist at the plan
level. The Flutter side is the same shape as the existing day-delete: a
`deletePlan()` on `WorkoutBuilderProvider`, a confirm dialog copying
`_delete()`'s, and a `planError` field kept separate from the existing
`error` field on purpose — `_Body` swaps the whole screen for a full-page
`ErrorStateView` whenever `error != null`, and a failed delete on a plan
that's still there is exactly the case that must not blank the screen out.

### 8.2 The permission the schema never recorded

Wiring up the delete button surfaced the harder question first: could a
*client* delete a workout their trainer had built for them? Nothing stopped
it. `Workout` and `WorkoutPlan` carry no record of who authored them —
`TrainerConsoleService.CreateClientWorkoutAsync` writes a `Workout` row with
`UserId = clientId`, identical in every column to one the client built
themselves through their own app's create flow. `WorkoutController.DeleteWorkout`
and `WorkoutPlanController.DeletePlan` only ever checked ownership, because
ownership was the only fact in the row. A green `dotnet test` run says
nothing about this — every existing test for those endpoints constructs a
workout the test-caller made, because until now that was the only kind there
was.

The fix is a nullable `AssignedByTrainerId` on both `Workout` and
`WorkoutPlan` — no foreign key, the same reasoning `Exercise.SourceExerciseId`
already established in §2a: the row has to stay readable after the
trainer-client relationship ends, or after the trainer's own account changes,
so nothing can constrain it to a row that's guaranteed to still exist.
`WorkoutRepository.DeleteWorkoutAsync` and `WorkoutPlanRepository.DeletePlanAsync`
each gained an `actingAsTrainer` parameter rather than trying to infer intent
from the caller's id — and inference wasn't available anyway: `TrainerConsoleService`
already calls `_workoutService.DeleteWorkoutAsync(workoutId, clientId)` with
the *client's* id, the same id the client's own self-service call uses,
because every trainer-authored write in this codebase acts on the client's
account, not the trainer's (see the class doc on `ITrainerConsoleService`).
There is no id-based signal anywhere in that call that distinguishes "the
client, deleting their own row" from "the trainer, deleting a row they
authored on the client's behalf" — both pass the identical `userId`. Only the
call site knows which one it is, so the call site says so explicitly: the
Trainer Console's own delete calls pass `actingAsTrainer: true`, every
self-service controller passes the default `false`, and
`WorkoutDeleteResult.AssignedByTrainer` / `PlanDeleteResult.AssignedByTrainer`
(distinct from `HasLoggedHistory` — this is a permission the owner never had,
not a row being protected on their behalf) map to a 403 the client's own app
now has to expect.

**Scoped down, on purpose:** the same gap exists one level further in — a
client can still pull an exercise out of an assigned workout, or clear its
set templates, edits which land in `ApplyExercisePrescriptionAsync`'s own
calls to `IWorkoutService.DeleteWorkoutExerciseAsync` and friends, using the
exact same "no id-based signal" problem the workout/plan level had. Guarding
that would mean threading `actingAsTrainer` through every exercise- and
set-level method those two paths share — a wider, riskier change than
stripping the day of exercises one at a time already lets a client
functionally gut a prescription without formally deleting it. Left as a
follow-up rather than folded in here, because it's a materially bigger
surface for the same shape of fix, not because the gap is any less real.

### 8.3 Deleting a row is a fact that has to travel — and one direction of it already did, silently, for a different row

The database-level fix above is necessary but not sufficient on its own,
because of what a trainer's delete does to a client device that already
holds the row. `SyncService._reconcileAll` treats "the server no longer
lists a row this device has a `serverId` for" as *proof* the row was deleted
outside the app's own knowledge — and resets it to `pending`, which the next
push re-creates under a new id. That was correct reasoning for every table it
was written against, because every one of them had exactly one writer: the
device itself. A `WorkoutPlan` the device doesn't recognize as deleted was,
by construction, deleted some other way — an admin console, a support
script — and the safest assumption was "resurrect it, the user probably
still wants it." A trainer's own delete from the Trainer Console is the
first time that assumption stops holding: the row is gone because someone
with a legitimate, ongoing right to remove it did so on purpose, and
resurrecting it is now the bug, not the safety net. This is the same trap
`docs/trainer-workout-builder.md` §4 already named for *edits* — a pull that
assumes it's the only reader has nothing to say about a second writer — just
recurring one layer over, for deletes instead of updates.

`_reconcileTable` gained an `onServerDeleted` hook that runs before the
resurrect path, and only for the two tables a second writer can now delete
from. It still refuses to touch a `pending`/`pendingUpdate`/`pendingDelete`
row — that's this device's own unsent change, and resurrecting *that* would
be the account-switch bug (`docs/sync-account-switch-duplication.md`) in
another costume. For a plan it always deletes locally once satisfied of that
(nulling any `ScheduledWorkout.WorkoutPlanId` reference first, mirroring the
server's own `ON DELETE SET NULL`); for a workout it conservatively falls
back to the old resurrect behaviour the moment *any* scheduled session
exists against it, logged or not, because this device has no cheap local way
to ask "does that session have logged sets" the way the server's own
`WorkoutDeleteResult.HasLoggedHistory` check does — so it declines to guess,
the same way `WorkoutRepository.DeleteWorkoutAsync` declines rather than
guessing server-side.

### 8.4 The direction nobody had wired up at all

Looking for the reconcile bug surfaced a third one, in the opposite
direction, that had nothing to do with trainers: a **client's own** "delete
workout" and "delete plan" never reached the server either.
`WorkoutDao.markWorkoutPendingDelete` and `WorkoutPlanDao.markPlanPendingDelete`
— the exact mechanism `SyncService._syncDeleteWorkout` /
`_syncDeletePlan` are written to pick up and push — had no callers anywhere
outside the DAOs that defined them. Every trainee-facing delete screen
(`workouts_list_view.dart`, `edit_view.dart`, the plan-level
`WorkoutRepository.deleteWorkoutById`) instead deleted the local Drift row
directly, immediately, with nothing marking it for the push sweep to find.
The delete looked instant and correct on the device that made it — the row
was gone — and stayed permanently wrong everywhere else: the server kept its
copy forever, and the next full pull on *that same device*, the moment its
local cache was ever rebuilt, put it right back.

This is `docs/sync-account-switch-duplication.md`'s rule, read in the
direction that document didn't need at the time: *a `syncStatus` left
unchanged is an edit that never leaves the device* — deletion included, and
in this case the row wasn't merely left unchanged, it was removed before
sync ever got a chance to see it needed pushing at all. The one place this
already worked was one level down: removing a single exercise from a workout
(`WorkoutDao.saveCompleteWorkout`) already stamped a dropped exercise
`pendingDelete` rather than deleting it outright, precisely so
`_syncDeleteWorkoutExercise` could issue the server call first. Nothing
about the plan and workout levels was harder — the marking methods already
existed — they had simply never been wired to a caller. The fix routes all
three trainee-facing delete paths through the existing `markPendingDelete`
methods instead of a raw `delete(...)`, and adds a `syncStatus != pendingDelete`
filter to every workout/plan/scheduled-workout listing query, so a delete
still looks instant in the UI even though the row physically survives until
the next successful push.

### 8.5 What a `dotnet test`/`flutter test` run had nothing to say about, three times over

None of §8.2–8.4 is a type error, a null-reference, or a query that returns
the wrong rows. Every one of them compiles, every one of them 200s (or, now,
correctly 403s), and the *first* call in each case does exactly what its
caller expects. The failure only exists across two calls, sometimes on two
different devices, sometimes days apart: create a workout as a trainer, then
try to delete it as the client; delete a plan from the console, then run a
sync on the client's phone; delete a workout as the client, then force a
full resync. A single-request test — the only kind the existing suites for
these endpoints had — has no way to construct the second half of any of
these, which is exactly why `TrainerWorkoutBuilderTests.cs` now does:
`AClientCannotDeleteAWorkoutTheirTrainerAssigned` and its plan-level sibling
construct both halves in one test, on purpose, the same way §2's
cross-account exercise-visibility tests already had to.

*Closed for plans by schema 50: the device now has the flag and hides the button (`docs/trainer-plan-schedules.md` §9). What follows is why it was a gap, and why it was left.*

**Known gap, and why it's left one:** the client's local database has no
`assignedByTrainer` flag of its own, so the trainee app's delete affordance
isn't hidden for a trainer-assigned row — the client can still tap delete,
and now gets a 403 back instead of silently succeeding. That's correct, not
cosmetic: the enforcement lives where it has to (the server can't trust a
client-side hide to be the only thing standing between a user and a
prescription that isn't theirs to remove — the same "UX guard, not a
security boundary" rule CLAUDE.md states for the Trainer Console gate
itself). Adding the flag needs a Drift schema bump, which regenerates a
build-time `.g.dart` file this change didn't have the tooling available to
regenerate safely — hand-editing thousands of lines of generated
serialization code with no compiler to check it against is a worse risk than
shipping the enforcement without the client-side hide for now.

### 8.6 The general lesson

Three different bugs, one shape: **a delete is a fact that has to travel —
to the other account it affects, to every device already holding a copy, and
in both directions between client and server — and nothing about "the
request succeeded" or "the row is gone locally" says that it did.** A
permission check that only has ownership to test against can't tell a
client's own row from one their trainer built for them, because the schema
never recorded the difference. A sync pass built for one writer treats a
second writer's legitimate delete exactly like the corruption it was written
to repair, because both look identical from the one signal it has: a
`serverId` the server no longer lists. And a delete that only touches the
local database is not a delete at all from the server's point of view — it's
silence, and the next full pull is the server correcting for a bug the app
introduced. None of the three needed new infrastructure to fix; each one
needed the same question asked of an existing mechanism: *who else, running
when, is going to look at this row and disagree about what happened to it?*

## 9. More than one plan, and an "active" flag only the device knew

A trainer reported that a client with two plans could only ever see one of
them in the Workout Builder, and could only ever edit that one. The read
behind the screen made that sound like it should be impossible to get
wrong — `TrainerConsoleService.GetClientWorkoutSummaryAsync` already loaded
every plan the client had, to compute attendance and strength progression
from their scheduled sessions. It just never sent more than one of them
back. `CurrentPlan = currentClientPlan.FirstOrDefault(p => p.IsActive ==
true)` picked one row out of a list already in memory and discarded the
rest, and `GetUserPlansAsync` had no `OrderBy`, so which plan survived that
`FirstOrDefault` wasn't even guaranteed to be the same one twice. The
Flutter side matched it exactly: `ClientWorkoutSummary.currentPlan` was a
single nullable field, and `WorkoutBuilderProvider._currentPlan` held it
the same way. Nothing anywhere on either side of the API had a place to put
a second plan, so a second plan simply had nowhere to go.

### 9.1 A flag that meant two different things depending which side of the API you asked

Widening the read to a list surfaced a second bug underneath the first one,
and this one wasn't a missing feature — it was a flag that had quietly
stopped meaning what its name said. `WorkoutPlan.IsActive` is set `true` on
every create (`WorkoutPlanService.CreatePlanAsync`) and — this is the
bug — never set `false` by anything on the server. Comments already in this
codebase, in `TrainerConsoleService.cs` and `ScheduledWorkoutRepository.cs`,
describe "moving a client onto a new plan clears `IsActive` on the old
one" as though it happens. It doesn't, and never did: the trainee app's
own "set active plan" screens (`workouts_list_view.dart`,
`edit_view.dart`, `WorkoutDao.saveCompleteWorkout`) flip the flag only in
the local Drift database, and `plan_sync.dart`'s push body left it out on
purpose, with a comment calling it "this device's own choice and never
sent." So a client can hold several plans on the server, every one of them
permanently `IsActive = true`, while their phone quietly tracks which one
is *actually* active entirely on its own, never telling the server, and
the server never asking.

Neither `dotnet build` nor `flutter test` had anything to say about this,
for the reason this document keeps returning to: `IsActive` is a `bool`,
not a `bool` that's typed as "meaningless outside this device." A green
suite proves the flag round-trips correctly through whichever single
meaning the test gave it; it can't notice that the client and the trainer
console were reading the same column as two different facts — "does this
device currently show this as active" on one side, "is this the row the
`FirstOrDefault` should keep" on the other — because nothing forced them to
agree, and until a trainer had two plans to look at, nothing exposed that
they didn't.

This mattered for more than the pill on the card. `InCurrentProgramme`
(`ScheduledWorkoutRepository.cs`) and its in-memory twin
`FilterToCurrentProgramme` both branch on `sw.WorkoutPlan!.IsActive` to
decide whether an old plan's untouched, unlogged sessions should count
against a client's adherence. With every plan eternally active, that
branch never excluded anything — a client who'd switched plans months ago
was still being scored against the empty slots the abandoned plan left
behind. `docs/trainer-console-loading.md` already names this predicate as
the one place that decision is supposed to live; it just never noticed the
input feeding it had gone stale.

### 9.2 Why the fix puts the invariant on the server, not in the read

The tempting small fix is to leave `IsActive` device-local and just make
the trainer console's read deterministic — order by `CreatedAt` and always
show the newest. That fixes which plan a trainer sees first. It does
nothing for `InCurrentProgramme`, which has no concept of "newest" and
genuinely needs to know which plan the client is training, and it does
nothing for the trainer's own "set active" action the feature needed
anyway: a trainer assigning a new block to a client should be able to make
it the one being trained, the same way the client can for themselves.

So the fix makes `IsActive` mean the same thing on both sides: at most one
active plan per user, enforced where it changes. `WorkoutPlanRepository`
gained `DeactivateOthersAsync`, called from inside the same
`SaveChanges`/`SaveNewAsync` as every write that sets a plan active —
`CreatePlanAsync`, `UpdatePlanAsync` (when the request says so), and the
new `SetActivePlanAsync` the console's activate endpoint calls. All of it
goes through the ordinary EF change tracker — loading the other rows
tracked and flipping a field on them — rather than an `ExecuteUpdate`,
for the reason CLAUDE.md already states for the sync change tracker: a
bulk update the `SaveChanges` interceptor never sees is a root that never
gets `TouchAsync`'d, and a plan that silently stopped being active without
its `UpdatedAt` moving is a plan the sync changes feed would never tell a
device about.

`WorkoutPlanRequestDto.IsActive` is a `bool?`, not a `bool`, and null means
"leave it alone" — the same rule `docs/logged-set-sync.md` already states
for a request field an older client doesn't know to send: an app built
before this change PUTs a plan with no opinion on activation, and that
must not silently deactivate it.

### 9.3 The device: a column that starts meaning something to the server

Once the server enforces the invariant, the device's own copy needs to
travel both ways, which meant undoing the "never sent" decision in three
places: `sync_triggers.dart` adds `is_active` to `workout_plan_table`'s
pushed columns, so editing it now dirties the row the way every other
prescribed field does; `plan_sync.dart`'s `_planBody` sends it on create
and update; and the pull writes it back for a *clean* plan, the same
"server wins over a row with no unsent edit" rule every other pushed
column already follows — a plan with a local, unsent activation change
stays exactly as `_holdBack` already left it, dirty rows untouched.

That still leaves every plan a pre-this-change server has ever created
sitting at `IsActive = true` forever, and every device that has an opinion
about which one is *actually* active holding a local `false` on some of
them that it never told the server about. Schema 44's migration
(`if (from < 44)`) re-queues exactly the rows where the two sides now
provably disagree: `sync_status = 1 AND is_active = 0` — a plan this
device already shows as inactive, still marked `synced`, meaning it was
last agreed with a server that, at the time, thought every plan was
active. Re-flagging it `pendingUpdate` lets the ordinary push correct the
server's copy on the next sync run, the same shape as the schema-40 RPE
backfill this one is modelled on. A plan the device already shows active
needs nothing — the server's default already agrees with it. This is a
one-shot nudge, not a distributed transaction: if two of a client's
devices disagree about which plan is active, both push their own opinion
and the server keeps whichever write lands last, exactly as it already
does for every other field this database calls last-writer-wins.

### 9.4 The Workout Builder: from one plan to a plan among several

`WorkoutBuilderProvider` traded a single `WorkoutPlanSummary? _currentPlan`
for a `List<WorkoutPlanSummary> _plans` plus a `String? _selectedPlanId`,
with `currentPlan` staying as a getter so almost nothing downstream — the
screen, `planWorkouts`, `saveDraft` — had to change at all. The interesting
part is what `_takeRefresh` had to keep doing once "the plan" stopped being
a single value: a refresh that lands while the trainer has switched to a
plan other than the client's active one must not silently switch them
back. `selectPlan` and every plan-scoped write (`createPlan`, `deletePlan`,
`activatePlan`) update `_selectedPlanId` directly; `_takeRefresh` only ever
moves it on the trainer's behalf when the plan they had open is the one
that's gone.

One more place needed the same "old API, new field" caution as the server
DTO: `ClientWorkoutSummary.plans` can arrive empty from a hand-built test
fixture, or in principle from a server that hasn't deployed this change,
even when `currentPlan` is set. `effectivePlans` — `plans`, falling back
to `[currentPlan]` when that list is empty — is the one place that
fallback lives, so the provider and every existing single-plan test
fixture keep meaning what they always meant without each of dozens of call
sites re-deriving the same fallback slightly differently.

### 9.4.1 A menu that opened under the wrong thing

The first build of the plan switcher opened its list at the far end of the
card, under the "Aktiv" pill and the delete button, not under the plan
name. Nothing was wrong with the menu. The problem was the box it was
anchored to.

`_PlanNameButton` sits inside an `Expanded` in the card's title row,
between nothing on the left and the status pill on the right. `Expanded`
gives its child a *tight* width, so the `PopupMenuButton` was not the width
of "UK OK ▾". It was the whole row up to the pill, about 1,150 px on a
desktop window. Its `Row(mainAxisSize: MainAxisSize.min)` shrank what it
*drew*, but not the button's own box, and the whole invisible stretch was
clickable too.

`showMenu` positions the menu from that box. Flutter's popup layout grows
the menu from whichever edge of the button is nearer the matching edge of
the screen. A button starting 295 px from the left and ending 150 px from
the right is "nearer the right", so the menu lined up with the button's
right edge, and that edge was just left of the pill.

The fix is one `Align(alignment: AlignmentDirectional.centerStart)` between
the `Expanded` and the button. `Align` passes its child *loose*
constraints, so the button becomes the width of the name plus its chevron,
and a long name still ellipsises, because the `Flexible` inside it still
has the `Expanded`'s width as its limit. `position: PopupMenuPosition.under`
then drops the list below the name instead of over it, the way a dropdown
reads. The same widget serves the phone card, so both layouts get the fix.

Neither the analyzer nor the existing tests could see this. Every test
found the button by type and tapped its centre, and the centre of a
1,150 px button is still on the button. The menu opened, its items were
found and the switch worked. Only its *position* was wrong, and no test
measured a position. The regression test added with this fix
(*the picker opens under the plan name, not the status pill*) checks what a
trainer actually sees: the button is narrow, and the first plan in the list
starts below the button and within a few pixels of its left edge. Without
the `Align`, it fails with a button width of 1,150.5.

The lesson is about anchors. Any widget that places something relative to
itself (`PopupMenuButton`, `MenuAnchor`, `Tooltip`, a `CompositedTransform`
overlay) is placed relative to its layout box, not to what it paints. Put
one in an `Expanded`, a stretched `Column`, or a `SizedBox.expand` and the
box is no longer the thing the user sees. Loosen the constraints right
above an anchor, or make sure the stretched box really is the target.

### 9.5 The general lesson

The feature gap (one plan shown, ever) and the correctness bug underneath
it (a flag silently local on one side of an API and load-bearing on the
other) look like different kinds of mistake, but they share a root: a
value that is completely valid wherever it's read — `true` is a perfectly
good `bool` — and wrong only in light of a promise nothing in the schema
or the type system records. `IsActive` looked like ordinary boolean state
for exactly as long as nobody built the two features that needed it to be
single-valued and shared: a trainer choosing among several plans, and an
adherence query trusting it to say which plan is dead. Both this document
and `docs/trainer-console-duplicate-rows.md` keep landing on the same
shape of bug for the same reason — a database has no way to express "this
column's meaning depends on which caller you ask," so it doesn't try, and
the disagreement waits for whoever reads it next to notice.

## 9.6 An invariant enforced on write is not yet true of the data

A trainer with a client old enough to predate §9 saw both of that client's
plans marked "Aktiv" — and no way to change either, because the one control
that fixes this ("Set active") only ever appeared on a plan that wasn't
already showing the pill.

`WorkoutPlanRepository.DeactivateOthersAsync` (§9.2) keeps `IsActive`
single-valued from the moment it starts running — but only for a row a
write touches. It runs inside `CreatePlanAsync`, `UpdatePlanAsync`, and
`SetActivePlanAsync`. A plan nobody has created, updated, or activated
since that code shipped has never been touched by it, and every plan on
the server predates it by definition — the migration that added the
column set every existing row to `true` and stopped there, because there
was no way to know, retroactively, which one a given client was actually
training. So "at most one active plan per client" is a fact about writes
from now on, not a fact about the sixteen months of plans already on the
server. A client who happened to have two or more of those untouched rows
still does, and will keep having them until a write finally reaches one.

The Workout Builder's screen code read `plan.isActive` as if the server's
invariant already held for every plan, everywhere, because nothing in the
type of `WorkoutPlanSummary.isActive` — a plain `bool` — says otherwise.
`planStatus = plan.isActive ? activePill : activateButton` is correct for
exactly the clients where the invariant has already been established by a
write, and silently wrong for every other one: two plans both read `true`,
so both show the pill, and the button that would let the trainer settle
which one is active — the only write that *would* establish the invariant
for that client — never renders, because rendering it was conditioned on
the very state it exists to fix.

Neither `dotnet build` nor `flutter analyze` had anything to say, for the
reason this document keeps returning to: a `bool` that's `true` on two
rows is not a type error, and a test written against a fixture with one
active plan — the only shape anyone had reason to construct before a real
trainer hit this — never exercises the branch where the flag lies about
being single-valued.

### The fix: derive "the active plan" from the list, not from any one row

`WorkoutBuilderProvider` gained `activePlanId`: the id of the one plan in
`plans` with `isActive == true`, or `null` if none does *or if more than
one does*. The screen's pill/button decision, and the "Aktiv" marker in
the plan-switcher menu, both now compare a plan's id against
`activePlanId` instead of reading that plan's own `isActive` in isolation.
The effect: a client stuck with two active rows sees neither marked
active, and "Set active" on either one calls the same
`SetActivePlanAsync` endpoint that already, correctly, clears every other
plan of theirs in the same save (§9.2) — one tap is enough to leave that
client with exactly one active plan from then on, self-healing the exact
data §9's migration deliberately didn't try to guess at.

A server-side migration that picked one row per client — newest
`CreatedAt`, say — and deactivated the rest was the obvious alternative,
and was rejected for the same reason the §9.3 device backfill only
*re-queues* rows instead of overwriting them: the server has no way to
know which plan a client is actually training, and a device that already
holds a different opinion locally would either fight the migration's
guess on the next sync or, worse, have its own correct answer overwritten
by it. Leaving the ambiguity visible and handing the trainer one button
that resolves it is slower than a one-shot fix but never wrong.

### The general lesson

`DeactivateOthersAsync` establishes "at most one active plan" as an
invariant of *future* writes. It is tempting to then write every reader as
though the invariant were an invariant of the *data* — true everywhere,
because the code that would violate it no longer exists. Those are
different claims, and only a backfill (real or, as here, one driven by the
trainer's own next click) closes the gap between them. Any write path
added after this one that starts enforcing a new single-valued rule — a
default payment method, a primary address, a currently-selected anything —
inherits the same gap on day one: every row created before the rule
shipped is grandfathered into whatever shape it already had, and a reader
that assumes the rule already holds needs to say what it does when it
doesn't, not just what it does when it's true.

## 10. A screen that only had room for its chrome

§7.2 made the phone layout fit by trimming blocks: a one-line plan card, a
collapsible day-details card, Save pinned below the scroll view. A trainer's
screenshot from a real phone, a few releases later, showed what was left
for the exercise list after all of that: about 30 dp — the top edge of the
"Exercises" card and nothing in it. The fix this time changes the shape of
the screen instead of the size of its blocks: below the desktop breakpoint
a day is edited on a screen of its own.

### 10.1 What was wrong: one scroll region under a stack of fixed things

Measured off the screenshot, in logical pixels, at 390 dp wide:

| Block | Height | Scrolls? |
|---|---|---|
| Console app bar ("Trainer-Konsole") | ~60 | no |
| Page title and subtitle, with gaps | ~80 | no |
| Client switcher and "Neuer Plan" | ~105 | no |
| Plan card and gap | ~115 | no |
| Day chips and gaps | ~80 | no |
| **Day details card + exercises** | **~115** | yes |
| Save/Delete row and gaps | ~70 | no |
| Bottom navigation | ~85 | no |

The builder was a `Column` of fixed children with one `Expanded` at the
bottom, nested three deep (`WorkoutBuilderScreen` → `_PlanWithDaysView` →
`_DaysEditor` → `_DayEditorForm`), and only the innermost
`SingleChildScrollView` scrolled. Every block above it cost the exercise
list its full height, permanently — scrolling the list could never move the
plan card out of the way, because the plan card wasn't in the thing that
scrolled. And the collapsed day-details card, which §7.2 introduced to save
space, sat *inside* that last 115 dp and took about 84 of them to repeat
the name already written on the selected chip.

This is the shape of mistake worth remembering: **a layout of fixed blocks
over one flexible region spends the flexible region's budget on every
block it adds.** Each block is reasonable. The phone's height is not
negotiable. The flexible region is whatever is left, and nothing in the
code says how small it is allowed to get.

### 10.2 Why the test had nothing to say

The regression test §7.2 left behind asked one question:

```dart
final position = tester.getTopLeft(find.text('Bench Press'));
expect(position.dy, lessThan(844));
```

Two things made it pass on a layout a trainer couldn't use.

**It rendered a different screen from the one on the phone.** `_pump`
puts `WorkoutBuilderScreen` straight into a `MaterialApp`. On the phone it
sits inside `TrainerConsoleShell`, whose `Scaffold` adds a `ForgeAppBar`
above and a `ForgeNavBar` below — about 145 dp the test viewport never had
to give up. The test's 844 dp was the whole window; the phone's was the
window less two bars, less the status bar and the system navigation.

**It asked about presence, not room.** `dy < 844` is true of a text whose
first pixel is on screen. A list with one visible pixel passes it. The test
was written to catch "the exercise is scrolled off the bottom", and that is
exactly the failure it catches; it was never able to see "the exercise is
on screen in a slot too small to use", which is the failure that happened.

The new version of this check came close to repeating the second mistake.
Once days became cards on the phone, each card previews its first
exercises — so `find.text('Bench Press')` found the *card's* preview on the
day list and the old test passed again without ever opening the editor. A
finder that matches text anywhere on screen is evidence that the text is
somewhere, not that it is where you meant. The replacement opens the day
first and then measures what matters: the exercise's name starts in the
top half, its last control ("Add set") ends above Save, and Save ends on
screen. And because the editor is now a full-screen route that covers the
shell, a test without the shell's bars is finally measuring the same
screen the phone shows.

### 10.3 The fix, and why a route

Below `Breakpoints.desktop` the builder now shows the plan's days as a list
of cards (`_MobileDayList`, `_DayCard`), and tapping one pushes
`_DayEditorPage` (`_openDayEditor` in `workout_builder_screen.dart`). The
page has its own `ForgeAppBar` — the day's name, and Delete as an icon
action — then one scroll view holding a line naming the client and plan,
the day-details card and the exercises, and a single full-width
"Save day" pinned under it. Desktop is unchanged: the chips beside the
inline editor.

Three alternatives were weighed.

- **Make the whole builder one scroll view** (header, plan card and chips
  as slivers that scroll away). Cheaper, and it fixes the arithmetic. But
  the exercise list would still share its screen with the console's two
  bars and a pinned Save row, and a trainer editing reps would scroll the
  plan card back into view every time they went up.
- **Messages' drill-in** (`messages_screen.dart`, `_threadOpenOnMobile`):
  swap the pane's content in place and keep the shell around it. That is
  the design handoff's pattern for chat — but it keeps both bars, which is
  the problem being fixed.
- **A pushed route**, as `ClientDetailScreen` and `MealDetailScreen`
  already are. It covers the console's app bar and bottom navigation, so
  the editor's budget is the whole window less one app bar and one button.
  This is what shipped.

The card list replaced the chips because trainers name days in shorthand —
"UK A", "OK B" in the screenshot that started this — and a chip carries
only the name. A card has room for "6 exercises · 60 min · Intermediate"
and the first three exercise names, which is usually enough to tell two
days apart without opening either. The editor names the client because it
hides the console's client switcher, and editing the wrong client's plan is
the one mistake here that costs more than a tap to undo.

On tablets (600–1024) the list and the editor are capped at 720 dp
(`_compactMaxWidth`), so a wide window gets a readable column rather than a
phone layout stretched across it.

### 10.4 A route outlives the state it was opened on

This is the part the diff doesn't make obvious. The draft the page edits
does not belong to the page. It lives in `WorkoutBuilderProvider`, which
the console keeps live (`docs/sync-architecture.md`, part four): a refresh
can arrive at any moment, from any device. An inline editor never had to
think about that — it is rebuilt from whatever the provider says, every
frame. A pushed route is different: it was opened *on* a particular day,
and the provider can stop being on that day while the route is still on
screen.

`_DayEditorPage._onBuilderChanged` lists every way that happens and what
the page does about it:

| The provider… | Because | The page |
|---|---|---|
| gives the clean day the server's copy | a refresh (`_openServerDay`) | stays; the form rebuilds from the new copy (its key carries `draftRevision`) |
| has no draft any more | the trainer's own delete | closes; the delete's own snackbar confirms it |
| has no draft any more | a refresh found the day gone | closes, with "*UK B* is no longer in this plan." |
| is on another day | a refresh landed on a new plan | closes, with the same notice |
| is on another client | the active client changed | closes |
| gives a new day an id | its own first save | stays, and adopts the id |

The last row is the only id change that isn't a reason to leave, and it is
safe to recognise without any flag: a new day is always dirty
(`isDraftDirty` returns true while there is no saved snapshot), and a
refresh never touches a dirty draft, so the only thing that can give a new
day an id is its own save.

Closing is done in a post-frame callback, and it pops whatever is above the
page first (`popUntil` the page's own route, then `pop`), guarded by
`route.isActive`. A refresh can land while the exercise picker or a
confirmation dialog is open; a bare `Navigator.pop` would have closed the
dialog and left the trainer on an editor for a day that no longer exists.

Two smaller decisions follow from the same fact.

- **The snackbars are taken before the await.** `_save` and the delete
  capture `ScaffoldMessenger.of(context)` before calling the provider. The
  delete's answer arrives after its page has closed, and a `mounted` check
  — the usual pattern — would have silently dropped the confirmation.
- **Widening the window hands the draft back instead of discarding it.**
  If the window crosses the desktop breakpoint with the page open, the
  page closes without asking: the desktop layout shows the same draft
  inline, unsaved edits included. Leaving the page is not leaving the
  edit.

Leaving on purpose is the remaining case. The back arrow, Android's back
gesture and iOS's swipe all go through `PopScope`, which lets the page go
when nothing is unsaved and otherwise asks the existing "Discard changes?"
question — except while a save is in flight, when back simply waits (§10.6).
A discard calls the new `WorkoutBuilderProvider.discardDraftEdits`, which
puts the day back to its last saved copy rather than closing it, so a window
widened afterwards opens on the day the trainer was just looking at.

### 10.5 The general lesson

Two lessons, one about layout and one about tests.

A screen's primary content should be the thing that gets *whatever is
left over* only if something guarantees how much is left over. When the
budget is a phone's height, nothing does; every block added above the
flexible region is paid for by it, and no individual block ever looks like
the problem. Before adding a fixed block to a screen like this, the
question is not "does this fit" but "what does the thing this screen is
for have left".

A test is only as good as the screen it renders and the question it asks.
This one rendered a screen without the chrome that caused the bug, and
asked whether text existed rather than whether there was room to use it —
then, after the redesign, was a finder away from passing on the wrong
screen entirely. When a test guards a layout complaint, render what the
user sees, find the element by where it should be rather than by text that
can appear anywhere, and assert the property the complaint was about.

### 10.6 What review found

A review of the first version of this change, by another session reading
the diff cold, found three bugs and a handful of rule breaks. The bugs are
worth recording, because each is a general shape and none of them was
visible to the tests that shipped with the change.

**A write's answer applied to whatever draft is open.** `saveDraft` sends the
draft, and its `applied` callback, when the answer arrives, makes the saved
day the open one — `_selectedWorkoutId`, `_draft`, `_savedSnapshot`, all
replaced. `_write` already refuses to apply an answer once the trainer has
switched *client* (the generation check, written after a delete of one
client's plan landed on another's). It never asked whether the trainer was
still on the same *draft*. On the phone: tap Save on a new day, press back
before the answer, choose Discard — and a moment later the "discarded" day
is saved and open again. On desktop the same thing happened by tapping
another day's chip mid-save. The fix is one check, one level below the
generation one: `applied` always puts the saved day in the list (it *was*
saved — pretending otherwise would hide a row the server holds), but moves
the editor onto it only if `identical(_draft, draft)`. And the page no
longer offers to discard while `isSavingDay`: back waits, because "discard"
is a promise the app can't keep for an edit already on the wire.

The tests didn't see it because every test that saved let the save finish
before doing anything else. The fake repository has had a `writeGate` for
exactly this — a completer that holds writes open — and the new tests use
it: one on the phone (back during a held save shows no prompt) and one on
desktop (switch day during a held save, release it, the editor stays where
the trainer went). The desktop test fails against the old `applied`.

**A route opened twice.** `_openDayEditor` pushed on every tap. With a clean
draft nothing awaits for long, so two quick taps pushed two editors on the
same draft: back had to be pressed twice, and a self-close ran twice. The
guard needs no flag: once the page — or the discard prompt — is pushed, the
list's route is no longer `ModalRoute.isCurrent`, so the second tap returns.
It is checked again after the discard prompt's await, since that is the one
gap where a second tap could slip in.

**Two states folded into one.** Desktop's editor area showed
`_NoDaySelected` — "No days yet, add the first day" — whenever there was no
open draft. That conflated *no day open* with *no days*. Deleting one of two
days on desktop (before this change, too), a refresh that removed the open
day, and a discarded new day all reached "no day open" with days still in
the list beside it, which the empty state then contradicted. Rather than
make every path that ends a draft land on some other day — three paths
today, and nothing stops a fourth — the view now tells the two apart: no
draft with days in the plan says "Choose a day". A state the screen can be
in should have its own picture, not borrow the nearest one.

The rule breaks were smaller and are simply fixed: the page covered the
builder's header, which is where `RefreshFailedNotice` lives, so a failed
refresh was invisible while editing — the page now shows its own; a
hand-made "Unsaved changes" pill is now `StatusBadge(compact: true)`; the
day card is one semantics node (`excludeSemantics`, with its details in the
node's value) instead of reading the day's name twice; the form's page
layout is an explicit `onPage` flag rather than inferred from whether a
client name was passed; the close-on-widen moved out of `build` into
`didChangeDependencies`; and a 14 px inset became a 48 px slot.

One finding was left: the page rebuilds on every provider notification,
which is every keystroke. So does the desktop editor, through the same
`Consumer2` — the page adds one small subtree to work the screen already
did, and a selector layer to save it would be machinery without a measured
cost behind it.
