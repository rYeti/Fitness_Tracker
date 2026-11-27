# Sync: how it works, why it kept breaking, and the rules it leaves behind

> **Note (2026-11-16):** `contrast_test`, `refresh_failed_notice_test`, `sync_tracking_migration_test`, `EverySyncedRootHasAnArea`, `EveryTombstoneTypeHasAnArea` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A walkthrough of the device ↔ server sync, written to be read on its own. It
starts with why the same kinds of bug kept coming back after seven separate
post-mortems had each fixed one, then goes through what changed, the decisions
behind it that aren't obvious from the diff, and the rules to keep.

The rework is staged. Part one (§1–§13) changes only the app. Part two
(§14–§25) changes the API as well: the device mints every row's id, and a
create can tell a repeat from a new request. Part three (§26–§44) makes the
pull fetch only what changed, and tells a device about deletes instead of
leaving it to infer them. Part four (§45 onwards) tells each side when the
other changes something, so neither has to wait for its next sync to see it.

Line references are to the commit that introduces each part.

---

## 1. Four symptoms, four causes

Users reported four things, "every now and then":

| Symptom | What was actually happening |
|---|---|
| **Duplicates** — workouts, exercises, sets or meals shown twice | A create is a POST, and the device learns the new row's id only from the response. A lost response, a retry or two sync runs at once makes a second row. The code compensated by *guessing* identity — by workout name, by `(exercise, position)`, by `(workout, day)` — and eleven "dedup" passes ran on every sync, some of them deleting data. |
| **Edits revert** | "This row needs pushing" was a flag every writer had to remember to set, and "the server has this" was stamped without checking. Forgetting the first loses the edit. Doing the second while the user edits mid-request loses it too. Then the pull, which trusts a clean row to match the server, puts the old value back. |
| **Data missing or late** | One crash (§2) stopped every pull after the workouts step, for good, on any device where an exercise with history had been removed. Separately, the whole launch/resume sync — the push included — was throttled to once every six hours, so a finished session reached the trainer hours later. |
| **Deleted things come back** | The device inferred "deleted elsewhere" from a row's absence in a full list, and handled it by *pushing the row again*. Seven screens also hard-deleted synced rows without leaving any record the push could act on, so the server kept them and the next pull restored them. |

The seven existing post-mortems (`docs/sync-*.md`, `docs/workout-exercise-order.md`,
`docs/trainer-exercise-notes.md`, `docs/logged-set-sync.md`) each fixed one
instance of these, and each was right. What none of them could change is that
the *structure* made the next instance likely: a rule that every call site must
follow, enforced by nothing, is a rule that the next call site breaks. Part one
moves those rules to places that can't forget them — the database, the enum,
the type of a thrown exception — and removes the code that guessed.

---

## 2. The crash that stopped the pull

### What happened

`WorkoutExerciseTable` rows use a fifth status, `4` ("retired"), for an
exercise that has left a workout but that logged sets still point at
(`docs/sync-dangling-references.md`). It was deliberately kept *outside* the
`SyncStatus` enum. `_reconcileWorkoutFromServer` then read every local
exercise's status like this:

```dart
if (SyncStatus.values[local.syncStatus] != SyncStatus.synced) continue;
```

`SyncStatus.values` has four entries. `values[4]` throws `RangeError`.

The sequence that reached it is ordinary:

| Step | Device | Server |
|---|---|---|
| Trainee removes an exercise they have history for | row → `pendingDelete` | live |
| Push | DELETE sent, then the local row is **hard-deleted** | kept, `RemovedAt` set |
| Pull 1 | server lists the exercise as retired; no local row has its id, so a new one is inserted with status `4` | — |
| Pull 2 | `_reconcileWorkoutFromServer` reaches the `4` → `RangeError` | — |

Nothing caught it. `_pullWorkouts` had no try/catch, and neither did `_pullAll`.
So every step after workouts — plans, sessions, food, meals, weights, meal
templates — stopped running on that device. `main.dart` stamps the pull
timestamp only after `pullAll` returns, so it was never stamped. That meant
every launch and every resume ran a full push and a full pull, downloaded the
account's whole history, and crashed at the same line.

### Why nothing caught it

- **The compiler couldn't.** `syncStatus` is an `int` column. `values[i]` is a
  legal expression for any `int`. The enum's doc comment explained that `4`
  existed and was not a member, but nothing checks a comment.
- **The tests couldn't.** Every test that involved a retired exercise pulled
  once. The crash needs two pulls, because the first one is what creates the
  row the second one trips on.
- **The users couldn't tell.** The app works fine from local data. Nothing
  says "your plans haven't synced for three weeks"; things just quietly stop
  arriving.

### What changed

- `retired` is now the fifth member of `SyncStatus` (`workout_tables.dart`).
  Every stored status is read with `SyncStatus.fromDb(int)`, which never throws.
  A value only a newer build could write reads as `synced`: it is neither pushed
  nor deleted, and the next pull reconciles it. Being a member means every
  exhaustive `switch` must now say what it does with a retired row. The
  compiler enforces what the comment only asked for.
- The four identical enums (`SyncStatus`, `FoodItemSyncStatus`,
  `MealSyncStatus`, `WeightSyncStatus`) are now one.
- `pullAll` runs every step even when an earlier one fails, and each server
  record is applied in its own savepoint (`_applyEach`), so one bad record costs
  that record, not the step. If any step failed, `pullAll` throws
  `SyncIncompleteException` *after* all of them have run. The caller (`main.dart`)
  doesn't stamp the pull, so the failed steps are retried next launch rather
  than in six hours.
- The push no longer hard-deletes an exercise that sessions point at; it
  retires it (§6). The pull reattaches sessions that an older build had already
  orphaned (`_relinkOrphanedScheduledExercise`).

`sync_rework_test.dart` › *a workout holding a retired exercise* reproduces the
original `RangeError` against the old code.

---

## 3. The database records every change the sync engine needs

### The bug class

Every one of these was found by reading the code; the tables are from that
survey.

| Where | What it wrote | What it forgot |
|---|---|---|
| `workouts_list_view.dart` | plan rename | to mark the plan dirty |
| `edit_view.dart` | workout colour, plan `isFreeChoice` | the same |
| `create_view.dart` | colour on an existing "Rest Day" | the same |
| `FoodItemDao.hideFromRecent` | `hidden_from_recent` | the same |
| `MealDao.addFoodToMeal` | a food added to an already-synced meal | to mark the *meal* dirty — entries were only pushed from the meal's own push |
| `edit_view.dart` | a new plan link | to mark the *plan* dirty |
| `removeScheduled`, `removeWorkoutFromPlan`, `deleteExercise`, `deleteFoodFromMeal`, … (seven in all) | a hard delete of a row the server has | to leave any record the push could act on |
| `ExerciseDao.saveExercise` | `INSERT OR REPLACE` of an edited custom exercise | that REPLACE deletes the row — its server id went, and the next push created it on the server again |

`docs/sync-account-switch-duplication.md`, `docs/workout-exercise-order.md`,
`docs/trainer-exercise-notes.md` and `docs/logged-set-sync.md` each fixed one
of these by hand, at one call site. They all end on the same rule: *a write
that changes a synced row's pushed columns must dirty that row*. That rule was
correct, but a rule like that is only as good as the next person's memory.

### Why nothing caught it

A drift companion makes every column optional. Leaving `syncStatus` out of a
write is not an error; it is the normal way to say "don't touch this column".
So a write that forgets to dirty a row looks, to the type system, exactly like
one that deliberately doesn't. The tests couldn't catch it either, because each
half is correct alone. The DAO test sees the new value read back, and the
reconcile test sees a clean row overwritten from the server, which is what
reconcile is for. The failure is in the contract *between* them.

### The design

`lib/core/sync/sync_triggers.dart` lists every synced table once, with the
columns the push sends. From that list, SQLite gets three kinds of trigger:

| Trigger | Fires when | Does |
|---|---|---|
| `sync_<t>_update` | a column the push sends **actually changes** (`NEW.c IS NOT OLD.c`) | `local_rev + 1`; `synced → pendingUpdate` |
| `sync_<t>_owner_*` | a row of an *owned list* is added, changed or deleted — a workout exercise's set templates, a session exercise's logged sets, a meal's foods, a plan's workouts | the same, to the owner |
| `sync_<t>_delete` | a row with a server id is deleted | a row in `sync_deletion_table` (kind, server id, and the route ids the DELETE needs) |

The push reads the dirty rows as before. It also drains `sync_deletion_table`
first, before any create or update, so a food removed from a meal and then
added back reaches the server as a delete followed by an add. A 404 means the
row is already gone, and a 409 means the server refused. Either way retrying
won't change the answer, so the entry is dropped.

Some details that matter:

- **"Actually changes".** `saveCompleteWorkout` rewrites every exercise row on
  every save. A trigger that fired on *any* write would PUT every exercise of a
  workout because the user renamed it. `workout-exercise-order.md` rejected
  exactly that, since it races a trainer's edit. The `WHEN NEW.c IS NOT OLD.c`
  clause keeps the push proportional to the edit.
- **Only `synced` is promoted.** `pending` (never pushed), `pendingDelete` and
  `retired` are each a stronger statement than "edited". Several DAO methods
  used to write `pendingUpdate` outright. On a row being deleted, that un-deleted
  it.
- **Owned lists dirty their owner.** The server replaces a set-template list or
  a session exercise's log as a whole. So the question the push needs answered
  is "did this *list* change", and a deleted set leaves no row behind to ask.
  The owner is where that answer lives.
- **Built-in exercises don't count.** The exercise table's trigger only fires
  for `is_custom = 1`; the built-in ones are the server's, not the user's.

### How the sync engine writes without triggering itself

The pull writes server data into synced tables, the push marks rows synced, and
dedup folds duplicates. None of that is a local edit.
`AppDatabase.untracked(body)` runs `body` inside a transaction that sets a
single flag, `sync_apply_guard_table.active`. Every trigger checks that flag
and does nothing while it's set.

Three properties make that safe, and they are worth knowing before touching it:

1. **Nothing else runs while the flag is up.** Drift blocks every statement
   outside a transaction until it finishes (`engines.dart`,
   `_StatementBasedTransactionExecutor`: "blocks the main database for the
   duration of the transaction"). The WorkManager isolate has its own
   connection, but SQLite allows one writer at a time, and the flag is only
   visible to other connections once committed. The flag is cleared before
   commit, so another connection never sees it set. So no user edit can land
   while the flag is up and be missed.
2. **It can't be left set.** It is cleared before the transaction commits, and
   a transaction that throws rolls the flag back with everything else. As a
   belt-and-braces measure, `beforeOpen` clears it again on every open. If it
   were ever stuck on, every trigger would go silent forever, so it is not
   trusted.
3. **It holds the write lock.** Nothing inside `untracked` may await the
   network, or every save in the app waits for the request. That is why the
   pull fetches a list first and then applies it in chunks of 40 records per
   transaction (`_applyEach`). One transaction for the whole pull would freeze
   the app's writes for its duration. One per record would pay for a disk sync
   per record on a first pull of years of history.

It is a table rather than a Dart flag because the triggers live in SQLite and
can only read SQLite. It is not a `TEMP` table because a trigger in the main
schema cannot see one.

### Installed from code, not migrated

`installSyncTriggers` runs in `beforeOpen`. It reads the existing trigger SQL
from `sqlite_master` and rewrites only the triggers that differ. So **adding a
column the push sends is one line in the map**. No migration, no schema bump,
nothing to remember elsewhere. An unchanged launch costs a single read of
`sqlite_master` (`sync_tracking_migration_test.dart` › *opening again leaves the
triggers as they are*).

### What was rejected

- **Keep fixing call sites.** That is what had been happening, and it's how
  this list grew.
- **A helper every write must go through** (`markDirty(companion)`). This is
  the same discipline in a new place, and it doesn't cover a raw `update()` or
  `replace()` in a screen, which is where most of the bugs above were.
- **A revision counter the DAOs increment.** Same problem.

### Consequences in the DAOs

The hand-written promotions in `saveCompleteWorkout`, the scheduled-workout
skip, unskip and postpone, the session notes, `updateFoodItem` and the active
workout are gone; the triggers do it. `saveCompleteWorkout` now rebuilds an
exercise's set templates only when the prescription actually differs. Under the
owned-list rule, rewriting an unchanged list would mark the exercise dirty on
every save. `saveExercise` and `saveWorkoutPlan` update in place instead of
`INSERT OR REPLACE`.

---

## 4. "Clean" is a claim, now checked: `local_rev`

Every synced entity table has `local_rev`, which the triggers increment on
every local change. Before a request, the push reads a row. After it, the row
is marked with `_markSent`:

```sql
UPDATE t SET server_id = ?, sync_status = CASE
  WHEN sync_status IN (0, 2) AND local_rev = ? THEN 1   -- nothing changed meanwhile
  WHEN sync_status = 0 THEN 2                           -- a create edited in flight
  ELSE sync_status END                                  -- e.g. deleted in flight
WHERE id = ?
```

This is what it guards against:

| Time | Device | Server |
|---|---|---|
| t0 | weight 81 (`pendingUpdate`, rev 1); push sends 81 | — |
| t1 | user corrects it to 82 (rev 2) | receives 81 |
| t2 | *before:* marked `synced` — 82 is never sent | 81 |
| t3 | *before:* next pull sees a clean row and writes the server's 81 back | 81 |

Now at t2 the revs differ (2 ≠ 1), so the row stays `pendingUpdate` and 82 goes
out on the next push. A create edited while its POST was in flight becomes
`pendingUpdate` with its new server id, rather than staying `pending` and being
POSTed a second time.

Meal templates live in SharedPreferences, where no trigger can reach.
`MealTemplateDao` keeps the same two facts by hand: `dirty` and `rev`. An edit
used to drop the template's server id, so the push created a copy and the pull
brought the original back beside it. It also records deletions, and the push
now sends the template PUT and DELETE calls it never made before.

---

## 5. Deleted elsewhere means deleted here

The old `_reconcileAll` fetched seven full lists on every push. Any synced local
row missing from its list was reset to `pending` with its server id cleared, and
pushed again. That was written for one situation: rows removed from the server
by hand, when the device was the only writer. Once a second device or a trainer
could delete things, it put back everything they deleted. It also reset a
workout's `retired` and `pendingDelete` exercises, which then re-created
exercises the user had removed.

`_removeDeletedElsewhere` now runs at the end of each pull step, on the list
that step already fetched:

| A local row the server no longer lists that… | Is |
|---|---|
| is clean | deleted here, with its dependents |
| holds an unsent change | left for the push |
| is a workout a session logged sets against | kept, the same way the server keeps (409s) one |
| is a custom exercise a workout uses, or a food a meal logged | kept |
| is in a list that came back **empty** while this device holds synced rows for it | not touched this run |

The last row is a guard, not a rule. An empty answer is far likelier to be a
server fault than a user who deleted everything, and this is not an operation
to get wrong on a guess. It is also the admission that "absent from a list" is
still an inference; part three replaces it with explicit tombstones.

The reverse race is also closed. A row deleted here but not yet reported to the
server is skipped by the pull (`_deletedHere`), rather than being restored until
the DELETE goes out.

---

## 6. Foreign keys are not enforced, and the code was written as if they were

Nothing in the app runs `PRAGMA foreign_keys = ON`, and SQLite's default is off.
Every `onDelete: KeyAction.cascade` in `workout_tables.dart` is declarative
only. A delete never cascades; it orphans. Several pieces of code, and
`docs/sync-dangling-references.md` §3, assumed otherwise:

- **`WorkoutDao.deleteWorkout`** deleted logged sets `where
  scheduledWorkoutExerciseId == <workout exercise id>`. That compares an id from
  one table with the id column of another. Both tables count from 1, so it
  removed the sets of whichever *unrelated* sessions happened to hold those
  numbers, and left the deleted workout's own templates and sessions behind. It
  now deletes the workout's templates, exercise entries, plan links and
  unlogged placeholder sessions, and refuses (returns `false`) when a session
  of it holds logged sets.

  The push checks for logged sessions *before* it sends the DELETE, and keeps
  the workout when there are any. It shows the workout again: `pendingUpdate`
  if the server has it, `pending` if the server never did. Checking only
  afterwards, as an early version did, left the workout stuck. Sessions push
  after workouts, so the server often doesn't know about the sets yet and
  accepts the DELETE, but the local delete then refuses. The row stayed hidden
  and `pendingDelete` for good, re-sending the DELETE on every push and keeping
  the sign-out warning up. That is the rule from
  `docs/sync-account-switch-duplication.md` — a status left unchanged is an
  edit that never leaves the device — in its delete form. Caught in review.
- **`_syncDeleteWorkoutExercise`** hard-deleted the exercise entry after the
  server's DELETE. The session entries pointing at it survived as orphans, and
  `watchForScheduledWorkout` (an inner join) stopped showing them. So the
  history for that lift vanished from the very device that logged it. It now
  retires the row when anything references it.
- **Session and meal deletes** removed the parent row only. They now remove
  exercises and sets, or a meal's foods, explicitly.
- **Every dedup fold** now *moves* what hangs on a duplicate to the row it keeps
  — sessions, logged sets, exercise entries, a meal's foods — before removing
  it (`_deduplicateAll`, `_merge*`).

**Why not turn foreign keys on?** Because existing installs already hold
orphans. Enforcement would also turn every remaining hard delete of a parent
into a *cascade*, silently deleting history instead of orphaning it. A missing
cascade shows up as rows that vanish from one screen; an unexpected one
destroys them. Deleting dependents explicitly keeps each deletion visible at
its call site.

---

## 7. Guessing identity

Two guesses caused real damage, and both are gone:

- **`_deduplicateWorkoutsByContent`** treated any two workouts with the same
  name as duplicates. A trainer assigning "Upper A" to a client who already had
  an "Upper A" produced two same-named workouts. One was deleted on the device
  (never on the server), the next pull restored it, and the next dedup deleted
  it again. The deleted one's exercise entries went with it, orphaning the
  sessions that pointed at them. **A name is not an identity.** The pull's
  matching step, which linked a never-synced local workout to a server workout
  of the same name, went too.
- **The session-exercises batch** (`POST api/ScheduledWorkout/{id}/exercises/batch`)
  returns *every* entry the session has, in no promised order. The client
  paired the response to its request by index, so an entry could be linked to
  the wrong exercise, and its sets then pushed under it. It now matches on the
  workout exercise each entry performs.

Part two removes the reason these guesses existed: once the device mints the
id, there is nothing to match.

---

## 8. Runs that overlapped: the lease

`SyncService` joins a caller to a run already in flight
(`docs/sync-concurrent-runs.md`), but through static fields, which exist once
per isolate. The WorkManager task runs in another isolate, with its own
`SyncService` and its own connection to the same file. Two pushes at once POST
the same pending rows, and most creates on the server can't tell a retry from
a new row.

`SyncLease` (`lib/core/sync/sync_lease.dart`) is a single row in the database,
which every isolate sees. It is taken with a conditional `UPDATE`:

- the holder is a token per *run*, not per isolate, so a push and a pull in the
  same isolate don't overlap either;
- it expires after five minutes unless renewed. A heartbeat renews it every 30
  seconds while the run is alive, however long any one step takes. So it only
  runs out when the process can't run at all — killed, or suspended in the
  background mid-sync — and a dead run stops blocking the next one within
  minutes;
- a run whose lease was taken while it was suspended finds out the next time it
  checks and stops, with `SyncLeaseLostException`. The checks are between steps,
  every 40 records within a pull step, and per workout or session in the push's
  long loops. What it hadn't finished is still pending and goes on the next
  run;
- a run that can't get the lease within 30 seconds doesn't run, and says so:
  `syncAll` and `pullAll` throw `SyncBusyException`. A sync that didn't run is
  retried on the next trigger. A sync that ran alongside another is how
  duplicates got onto the server.

An early version of this returned quietly when it couldn't get the lease, and
`pullAll` then completed as if it had run. `main.dart` recorded the pull time
and skipped pulling for six hours, and Settings reported "Restore complete".
The realistic trigger was a slow background push still holding the lease when
the app resumed. It was caught in review, and it is the general shape of every
"skipped" path: **a caller acts on "it finished", so "it didn't run" has to be
something it can't mistake for that.**

Sign-out waits for it before clearing the database. The background isolate now
closes its connection when it's done. The native connection sets
`PRAGMA busy_timeout = 5000`: SQLite's default is to fail a write that finds the
file locked rather than wait, so a save made while the background sync held a
transaction threw "database is locked".

---

## 9. Pushing when something changes

The six-hour throttle in `_runInitialSync` returned before the push as well as
the pull. A session finished at the gym reached the server — and the trainer —
on the next launch after six hours, or from the daily background task.

`SyncScheduler` (`lib/core/sync/sync_scheduler.dart`) now pushes:

- ten seconds after the synced tables go quiet, so a set logged mid-workout is
  on the server within seconds of the last keystroke;
- immediately when the app goes to the background, which is when a trainee
  finishes and locks the phone;
- on launch and resume;
- again after a failure, backing off from 30 seconds to 10 minutes, while in
  the foreground.

Frequent pushes are affordable because a push now only does work proportional
to what changed:

- reconcile moved into the pull;
- the two sweeps that walked every workout and session each push now find
  their candidates with one query (`_syncWorkoutExercises`,
  `_syncMissingScheduledExerciseSets`);
- the legacy dedup folds run at most every ten minutes;
- settings are only PUT when their row is dirty (schema 46; until then, when
  they differed from what this process last sent);
- a push with nothing pending is one `COUNT`.

The pull keeps its six-hour throttle until part three makes it cheap.

The logged-set push changed shape along the way. Any change to an exercise's
log sends the **whole log** to the replace endpoint. The per-set PUT is gone,
because a deleted set leaves nothing to PUT, and the owner being dirty is how
it is now noticed.

---

## 10. What the tests pin

In `test/sync/sync_rework_test.dart` unless noted. Each was run against the old
code first, or against the old code restored for that one behaviour, and failed
there.

| Test | Pins |
|---|---|
| *a workout holding a retired exercise* | §2: the `RangeError`, and that the pull goes on |
| *a pull step that fails* | §2: later steps run; `SyncIncompleteException` names the failed one |
| *two workouts with the same name* (2 tests) | §7: both survive a sync; no link by name |
| *deleting a workout* (2 tests) | §6: other sessions' sets survive; refused while logged |
| *removing an exercise that has logged history* (2 tests) | §6: retired, still shown, pulled twice without duplicating; orphans reattached |
| *a row deleted elsewhere* (4 tests) | §5: deleted, not re-pushed; unsent change kept; empty list trusted for nothing; a session goes with its sets |
| *a synced row deleted on this device* (6 tests) | §3: one DELETE; not restored by a pull first; 404 dropped; 500 kept; a meal's food; sign-out is not a deletion |
| *the database marks a synced row changed* (9 tests) | §3: a real change dirties; an unchanged write, an engine write and a pending delete don't; plan rename, `hideFromRecent`, custom vs built-in exercise; a meal's new food and a plan's new workout dirty the owner, and are pushed |
| *an edit made while its push is in flight* | §4 |
| *a meal template the server has* | §4: an edit is a PUT, not a copy; a delete is sent and not undone by a pull first |
| *deleting a plan* | §12: trained sessions and their sets stay, placeholders go, nothing trained is deleted on the server, kept sessions end up detached |
| *a deleted workout that sessions logged sets against* (2 tests) | §6: kept and shown again, never left pending; one never pushed is created instead |
| *a session's exercises created on the server* | §7: linked by exercise, not position |
| *the sync lease* (4 tests) | §8: excludes a second run; a run that lost it stops; a push or pull that couldn't get it throws `SyncBusyException`; an expired one is taken over |
| *the push scheduler* (2 tests) | §9: pushes after an edit; a no-op when nothing's pending |
| `sync_tracking_migration_test.dart` (2 tests) | §3: a v40 install upgrades, its existing rows are tracked; reopening rewrites nothing |

Existing tests changed in two ways. The ones that seed "already synced" data now
seed it through `db.untracked` — the way the sync engine would have written it.
And the two RPE tests expect an edited set to go out in the whole-log batch
rather than as a single PUT. One `FoodItemDao` test asserted that editing a
never-pushed food made it `pendingUpdate`. It now stays `pending` so it is still
created, and both cases are pinned.

---

## 11. The rules this leaves behind

- **A new column the push sends goes in `sync_triggers.dart`.** Nothing else.
  If it isn't in the map, the database won't notice an edit to it — and the
  push won't send it, because the push map is the other half
  (`docs/logged-set-sync.md` §7).
- **The sync engine writes inside `db.untracked`, and nothing else does.** A
  pull, a mark-synced, a dedup fold, a wipe. A screen that wraps its own write
  in it has just made an edit that will never leave the device.
- **Nothing inside `untracked` awaits the network.** It holds the write lock.
- **Don't set `syncStatus` in a DAO to mean "edited".** The database does it,
  and does it correctly for `pending` and `pendingDelete`. Setting `pending` on
  a new row (the column default) and `pendingDelete` on a row being deleted are
  still yours to do.
- **Deleting a synced row locally is enough to delete it on the server.** Any
  delete outside `untracked` is recorded. The flip side: a local-only cleanup
  of synced rows must run inside `untracked`, or it becomes a server DELETE.
- **Foreign keys are off.** Delete dependents explicitly, and never delete a
  row that history references; retire it or move what hangs on it.
- **Read a status with `SyncStatus.fromDb`.** Never index `values`.
- **Absence from a list is not proof of deletion,** and resetting a row to
  `pending` to "recover" it creates a duplicate. Until part three, only a clean
  row with nothing hanging on it is deleted on absence.
- **A name, a position or a response index is not an identity.**

---

## 12. Deleting a plan keeps what was trained

The workouts list deleted a plan by marking *every* session it had scheduled
`pendingDelete` — trained ones included. The push then sent each DELETE, and
the server removed the sessions and their logged sets for good. The plan
editor had the opposite problem: it marked only the plan and left every
session behind, including future ones nobody would ever train, on the
calendar under a plan that no longer existed. The Trainer Console's plan
delete was a third rule, keeping all of a plan's days.

Asked which one is right, the owner's answer was that deleting a plan keeps
the history of the workouts trained under it. Both screens now call
`WorkoutPlanDao.deletePlanKeepingHistory`:

| A session of the plan that… | Is |
|---|---|
| has any logged set, or was marked complete | kept |
| was never trained (a future or missed placeholder) | deleted — off the calendar at once; the database records its server DELETE |

The plan is marked `pendingDelete`, and once the server has deleted it,
`deleteWorkoutPlan` detaches the kept sessions (`workout_plan_id = NULL`) — the
local half of the server's `ON DELETE SET NULL`, which nothing else would do
here with foreign keys off. A session's workout is untouched, so its history
still shows under Progress and Session Review.

This is the first place the deletion outbox (§3) paid for itself outside a
bug fix: deleting the placeholders is a plain delete, and reaching the server
takes no code of its own.

---

## 13. Where the code lives

`SyncService` was one 3,500-line file. It is now one library in `lib/core/sync/`,
split by what it syncs. The split was a separate commit that moves code and
changes nothing else.

| File | Holds |
|---|---|
| `sync_service.dart` | the class: entry points (`syncAll`, `pullAll`), the lease and step isolation, `_markSent`, the deletion outbox drain, `_applyEach`, and since part three the changes cursor, `_applyTombstones` and `_goneElsewhere` (which replaced `_removeDeletedElsewhere`) |
| `exercise_sync.dart` | custom exercises; linking built-in exercises to their server ids |
| `workout_sync.dart` | workouts, their exercise entries, set templates |
| `plan_sync.dart` | plans and the workouts in them |
| `session_sync.dart` | scheduled workouts, their exercises, logged sets |
| `nutrition_sync.dart` | food items, meals and their foods, meal templates |
| `body_sync.dart` | settings and weight records |
| `sync_dedup.dart` | the folds that heal legacy duplicates |
| `sync_triggers.dart` | the pushed-column map and the triggers made from it |
| `sync_lease.dart` | `SyncLease` |
| `sync_scheduler.dart` | `SyncScheduler` |

The domain files are `part`s of `sync_service.dart`, each an extension on
`SyncService`, so they share its private members. A *static* member of the
class has to be written `SyncService._name` inside an extension, because an
extension doesn't see its target type's statics unqualified.

---

# Part two: the phone mints every id

Part one made the device honest about what it had changed. It left one thing
exactly as it was: who decides what a new row is called. The server did, and
the device found out from the response to its POST. Part two moves that
decision to the device, where the row is created, and changes the API so a
create can be told apart from a repeat of one.

It is the one part of the rework that changes both sides at once, so it is
built to be deployed in the order CI deploys it: the API goes out on merge,
ahead of any app release, and every change to it keeps shipped apps working.

---

## 14. Why a retry made a second row

### The shape of the problem

A push that creates a row is a POST. Under server-minted ids, the row's
identity is born on the server, travels back in the response, and only then
reaches the device, which writes it into `server_id`. Until that last step the
device has no way to refer to the row, and no way to ask about it.

Now lose the response. Nothing exotic is needed: the client gives up after 15
seconds (`receiveTimeout` in `api_client.dart`), and a Cloud Run instance
starting cold can take longer than that while it still finishes the request.
Or the phone goes into a tunnel. Either way:

| What actually happened | What the device observes |
|---|---|
| The server never got the POST | the call throws; `server_id` stays null |
| The server stored the row; the answer was lost | the call throws; `server_id` stays null |

This is `docs/chat-architecture.md` §2 in a different costume: the two cases
look identical from the device, and guessing is wrong in both directions.
Chat solved it by generating the message id on the client, so a retry carries
the same identity as the original. Sync never did. Its retry was a brand-new
POST with no identity at all, and the server, which had no way to tell a
repeat from a new request, stored a second row. Two sync runs at once (part
one §8) did the same thing without any network fault.

### Why nothing caught it

- **The compiler couldn't.** `serverId` was a `String?`, and "null means the
  server doesn't have it" was a convention written in doc comments
  ("UUID assigned by the remote API after first successful sync"). Nothing
  ties a nullable column to the state of another machine. The one fact the
  code needed — did the server store it? — was not representable in the
  device's types at all, because the device genuinely didn't know.
- **The tests couldn't.** The fake API answered every POST. No test ever lost
  a response, because a lost response is not a return value you stub; it is
  the absence of one. On the server, every create test called the create once.
  A duplicate needs two requests carrying one intention, and each test carried
  one request.
- **The users mostly couldn't see it.** The trainee app folds on read: one
  meal per category, one session per workout per day. It rendered a server
  holding three copies of a lunch as one lunch. The Trainer Console did not
  fold, and listed every copy. `docs/trainer-console-duplicate-rows.md` and
  `docs/trainer-nutrition-duplicate-meals.md` are the reports that followed.

### What grew around it

Because the device could not name the row it had just created, it guessed.
Each guess was reasonable in isolation, and each was eventually wrong somewhere:

| Compensation | What it guessed |
|---|---|
| `_stampWorkoutExercisesFromServer` | before creating a workout's exercises, GET the workout and link any local row to a server row with the same exercise at the same position |
| `_stampMealFoodEntriesFromServer` | after a meal create, link local foods to server foods by food item |
| `_syncMissingScheduledExerciseSets` | GET every session whose exercises had no id, and link them by workout exercise |
| `_relinkMissingScheduledExercises` | the same, again, in the pull |
| the pull's "unlinked row" fallbacks | a local meal with no id for the same day and category *is* the server's meal; the same for a session on the same day |
| the batch answers | the *n*th row of the response is the *n*th row of the request |
| server-side content checks | a create for an occupied slot returns the row in it (4 of the 14 creates had one) |
| eleven dedup folds | whatever the guesses above got wrong, fold it afterwards |

Part one removed the two guesses that did real damage. Part two removes the
ones that stood in for an id. The content checks stay, on both sides, for a
reason §17 gives, and the folds stay until the data they heal is gone (§22).

---

## 15. The id is minted where the row is made

Every synced table's `server_id` now has a client default
(`clientDefault(newSyncId)`, `lib/core/database/tables/sync_tables.dart`): a
random version-4 UUID, generated in Dart when the row is inserted. A row has
its global identity before its first push. Every create sends it, every retry
sends the same one, and a row pulled from the server still takes the server's.

Two tables are deliberate exceptions:

- **Built-in exercises.** They are the server's rows, not the device's. The
  seeder inserts them with `server_id` explicitly null, and
  `_syncSystemExerciseIds` links each one to the server's id by its exact name
  (§20). A seeded exercise with a random id would be a reference to nothing.
- **Plan links.** The server never names a link; a link is one plan and one
  workout. Older builds stored the *plan's* server id in the column, which is
  the clearest sign it was never an identity.

### "Not pushed yet" is a status now

The id stopped meaning "the server has this". That fact moved to
`sync_status = 0` (`pending`), which it had always half-duplicated. The change
is one sentence, and it touched every place that had asked the question the
old way: the push sweeps, the pull's fallbacks for unpushed local rows, the
delete trigger, the dedup folds' preference for "the row the server knows",
three DAO call sites and the meal-template store. Two of those — the delete
trigger and the meal-template store's delete — turned out not to want the
status either, and now ask nothing but whether the row has an id. The
subsection after next explains why. The rest now ask it one way,
`SyncStatus.isOnServer`, and §19 is about when a row stops being `pending`.

It is worth being precise about why this was the risky part of the change.
Every one of those checks read `serverId == null`, and after this change every
one of them still compiles — it is simply false for every row, forever.
Nothing fails. A fallback that adopted an unpushed local meal quietly stops
adopting it, and the pull inserts a second meal beside it. The pull's
"session links" step, which GETs a session whenever one of its exercises has
no id, becomes a step that never GETs anything; that one was harmless only
because nothing needed it any more (§22), so it was deleted rather than
converted. The list above came from searching for every null test of a server
id, not from the compiler, and the rules whose failure would be silent are
pinned by tests that were run with the old null test put back (§24).

### The delete trigger

Part one's delete trigger recorded a server DELETE for any deleted row with a
`server_id`. Under server-minted ids that meant "any row the server has", and
the condition read naturally. Once every row had an id from birth, the first
version of part two moved the question to the status, the way the rest of
this section did: the condition became `OLD.sync_status != 0`, on the theory
that a row still `pending` never reached the server and deleting it here was
the end of it. That theory is wrong, and it is wrong in exactly the way §14 is
about.

`pending` records what this device has *heard*: no answer to a create yet. It
does not record what the server *holds*. §14's table has two rows that look
identical from the device — the POST never arrived, or it arrived and the answer
was lost — and a status can't tell them apart any better than a null id could.
Here is the second row, followed by a delete:

| Time | Device | Server |
|---|---|---|
| t0 | weight logged, `pending`, id X; the push POSTs X | stores X; the answer is lost |
| t1 | the user deletes it; status 0, so the trigger records nothing | X |
| t2 | the next push has nothing to send | X |
| t3 | the pull finds X listed and not held here, and inserts it | X |

The user deleted a weigh-in and it came back. Nothing exotic is needed for t0:
it is the lost answer §14 opens with. Nor for t1: a delete made while the POST
is still in flight lands the same way, because the row is still `pending`
when it goes. The first version of this section called the window ten seconds
wide. It is really "any time before the device hears back", which on a phone
that has just lost signal is as long as the phone stays offline.

The pull request that made the change named part three's tombstones as the
eventual cure. They can't be. A tombstone is the server's record of a delete
it carried out, so that a device that missed the delete can be told about it.
Here the server was never told: from where it stands, X is a live row, and an
incremental pull would deliver it as faithfully as the full one does. No fix on
the receiving side can make up for a message that was never sent.

So the condition is now just `OLD.server_id IS NOT NULL`, with each kind's own
extra condition as before (`_deletionCondition`, `sync_triggers.dart`). What
made the status test look necessary was the belief that a DELETE for a row the
server never had would be harmful. It isn't, and the reason is the same one
that made a client-minted id work in the first place: the id is known before
the POST, so the device can name the row whether or not it heard back, and a
DELETE by id is safe to send when there is nothing there. The server answers
404; `_pushDeletions` treats 404 and 410 as "already gone", 403 as "never this
account's" and 409 as a refusal a retry won't change, and drops the entry for
all four. (Every DELETE endpoint looks the row up by id *and* owner, so an id
that names someone else's row deletes nothing and answers 404.) A null id still
means the server can't have it — a built-in exercise, until
`_syncSystemExerciseIds` links it by name — and so records nothing. (Built-in
exercises are also excluded by their kind's own `is_custom = 1` condition,
which stays.)

The cost is one request for each row that is created and deleted inside one
push window, answered 404. Most owned lists don't pay it: a plan's workouts, a
workout exercise's set templates and a session's logged sets never reach the
outbox, because they go as a whole list from their owner. A meal's foods do —
each one removed is its own DELETE (§18) — so a food logged and taken out
again before the push costs one 404. The largest case is deleting a plan whose placeholder sessions haven't been
pushed yet — offline, say — which sends one DELETE per session, once. That was
the price the status test was avoiding. It is small, bounded, and paid once;
a lost delete is none of those.

Meal templates keep the same facts by hand, in SharedPreferences, and had the
same test in `MealTemplateDao.deleteTemplate`. They get the same fix: a
template with an id is remembered as deleted whether or not it was marked
pushed.

**What the fix makes dangerous.** Before it, a sync-engine delete of a
`pending` row that forgot `untracked` was harmless by accident: the status test
skipped it. Now every delete outside `untracked` of a row with an id becomes a
DELETE on the server. For most engine deletes that would be a wasted 404, but
not for all. `_deduplicateByServerId` folds rows that *share* a server id, and
the one it drops can be `pending`. Recorded, that DELETE would name the id the
kept row still holds — the live row on the server. So every engine-side delete
was checked, not assumed:

| Engine delete | Runs inside `untracked` |
|---|---|
| the push's own delete after it sent a DELETE (`_syncDelete*`), and retiring a workout exercise | yes, each call |
| `_mergeIntoServerMeal` — a new meal answered with one this device already holds moves its foods there and is deleted | yes, at its one call site |
| the legacy folds (`_deduplicateAll`), and the pull's content folds | yes, the whole of each |
| `MealDao.deduplicateMeals`, called by the pull and by the progress screen | yes, inside the method |
| `_removeDeletedElsewhere`, and the pull's per-record writes (`_applyEach`) | yes |
| the pull adopting an unpushed meal or session for the same day | restamps the row; deletes nothing |
| the 409 re-mints (`_mintNewIds`, a meal's food entries, a template's `assignServerId`) | change an id; delete nothing |
| the schema-42 heal (`_healBackfilledEntries`, §21) | changes an id; deletes nothing |
| `clearAllUserData` at sign-out | yes, and it empties the outbox |

None needed fixing. Two tests now pin the two where a tracked delete would do
the most damage (§24). The deletes that stay tracked are the user's own — the
calendar's remove, an exercise taken out of a workout, a weigh-in deleted,
a plan deleted with its placeholder sessions — and recording those is the point.

The general lesson is about what a flag can know. `sync_status` is this
device's record of its own conversation with the server: what it sent, and
what it heard back. It cannot say what the other side holds after a
conversation that broke off halfway, because the device genuinely doesn't know.
When a decision depends on a fact you can't observe, look for the action that
is correct under both answers. A DELETE by a client-minted id is one: it
removes the row if the server has it and costs a 404 if not. Skipping it was
correct under one answer only, and the tests happened to ask only that one.

### Why nothing caught the trigger

- **The compiler couldn't.** The condition is a string of SQL inside a trigger
  the database installs at open. Nothing typed ever sees it.
- **The test pinned the premise, not the failure.** *the server never had
  records no DELETE for it* built its "unpushed" row the obvious way: a row
  that was never sent at all, which is the one case where the status test is
  right. The fake could already lose a POST's answer (`postsLosingResponse`) —
  the retry test in the group above used it — but no delete test combined the
  two.
  A test written from inside a rule's own assumption can only confirm the
  assumption.

### Existing installs

Schema 42 (`if (from < 42)`, `app_database.dart`) gives every existing row
without an id one, in SQL rather than a Dart loop over rows: a
`randomblob`-based expression shaped like a v4 UUID, evaluated per row, one
statement per table. Before that it does three things the new rules need:

1. A row with no id that is marked `pendingUpdate` was never created on the
   server — the old push caught that by the null id and POSTed it — so it
   becomes `pending`, which is what now POSTs it.
2. A meal or plan whose list holds a food or workout that never reached the
   server is marked changed. §18 explains why: the owner's push is what sends
   its list now, and a clean one takes the server's list on the next pull.
3. A meal food without an id is flagged (`id_backfilled`) before it is given
   one. An id made up here, years after the food was logged, may not be the
   only id that food has: §21 is about the one it may already have on the
   server.

---

## 16. What the server does with an id

Every create DTO and every batch item gained an optional `Id`. One helper
resolves it for all of them (`ClientIds.CreateOrResolveAsync`,
`FitTracker.Api/Services/ClientIds.cs`):

| The id… | The create… |
|---|---|
| names one of the caller's rows | applies the sent fields to it, and returns it |
| names someone else's row | throws `ClientIdConflictException`, which a global filter answers with 409 |
| is new | inserts the row under it |
| was not sent | mints one, as before — every shipped app sends none |

### Why a repeat applies the fields

The obvious rule is "a repeat returns the row it already made". It loses an
edit:

| Time | Device | Server |
|---|---|---|
| t0 | workout pending; POST id=X, "Push Day" | stores X, "Push Day"; the answer is lost |
| t1 | user renames it "Push Day A" (still pending, `local_rev` 1) | X, "Push Day" |
| t2 | retry: POST id=X, "Push Day A" | *return-only:* answers X, "Push Day" |
| t3 | `_markSent` sees `local_rev` unchanged since t2's read → `synced` | X, "Push Day" |
| t4 | the next pull reconciles a clean row → "Push Day" is back | |

A retry is the device's latest word on the row, so the server applies it. That
makes a create with an id a total operation — "make the server hold this row
as I hold it" — and it paid for itself elsewhere. Part one's
`_keepWorkoutForHistory` had to decide whether a workout it was reviving was on
the server (`pendingUpdate`) or not (`pending`), from a null id that no longer
exists. It now always says `pending`: the create goes out under the workout's
id, and the server answers with its row updated, or makes one.

### Two requests, one new id

The lease (part one §8) stops two runs on one device, but not one request
arriving twice: a client that timed out and retried while the server was still
working on the first attempt. Both find the id free and both insert; the second
fails on the primary key. The helper catches that once and resolves the id
again, which now finds the first request's row.

One detail there is easy to get wrong. After the failed save, Entity Framework
still tracks the row it failed to insert. A tracking query for that key returns
the tracked instance, not the stored one — identity resolution — so the second
look would have been answered by the row that never landed, and the next save
in the request would have tried to insert it again. The repositories' inserts
go through `SaveNewAsync` (`DbContextExtensions.cs`), which stops tracking
whatever a failed save was inserting before the exception goes on.

### 409, and what the device does with it

A v4 UUID colliding with another account's is not something that happens by
chance. The 409 exists so that a guessed or replayed id can neither read nor
overwrite another user's row. The device's answer is to mint a fresh id for the
refused row and leave it pending (`_mintNewIds`, `sync_service.dart`), which
costs nothing: nothing on the server refers to an id it never accepted. This is
also why the push never sends a *reference* to a row the server doesn't have
yet (`_serverIdIfPushed`) — a workout exercise naming a custom exercise that
hasn't been created. Held back until the exercise is created, the reference can
never point at an id that later gets replaced. (Held back means the row that
refers *waits*; §19 is about the version of this that sent null instead.)

`_mintNewIds` only touches rows that are still `pending`, which is what makes
it safe to hand a whole refused batch: a row the server already holds keeps
its id. A meal's foods have no status column, and they are upserted every time
their meal changes, so most of any batch of them is on the server already, under
the ids it carries; a fresh id for each of those would store every one of them
a second time. So the 409 names the id it refused
(`{ "error": "id_in_use", "id": … }`), and only that entry is re-minted
(`_refusedId`).

### A guard that was dead became a hole

`ScheduledWorkoutRepository.CreateScheduledWorkoutAsync` opened by looking the
session up by id — with no owner in the condition. While the server minted
every id this could never match; `docs/trainer-console-duplicate-rows.md` §5
records it as "a guard keyed on an identity the caller never supplies guards
nothing". The moment the app started supplying one, the same line would have
answered anyone who named an id with that session, sets and all. The lookup is
gone; the helper's, which checks the owner, replaces it. The general point is
the reverse of the one that doc made: code that is harmless *because* an input
never arrives stops being harmless the day it does, and nothing marks it.

---

## 17. Why the server still de-duplicates by content

Client ids make one intention idempotent: however many times a device sends
"create meal X", there is one meal X. They say nothing about two intentions.
Two devices logging lunch on the same day mint two ids for what the product
says is one meal. So do a phone before and after a reinstall. Only content can
see that those are the same row:

| Create | Content key the server keeps |
|---|---|
| meal | user, day, category (`docs/trainer-nutrition-duplicate-meals.md`) |
| session | workout, UTC day (`docs/trainer-console-duplicate-rows.md` §3) |
| workout exercise | workout, exercise, position |
| session exercise | session, workout exercise |

So a create can still answer with a different id from the one it was sent.
**The device keeps whichever id comes back** — `_markSent` stores it — and
that is a rule, not a detail: a device that kept its own would push updates to
a row the server doesn't have.

It also means the part of the create that *follows* has to be written for an
answer that names an existing row. That was the lesson of
`docs/trainer-console-duplicate-rows.md` §2 — an idempotent outer call does
not make its side effects idempotent — and it has two halves. The first version
of this part got both wrong.

**What goes next must not replace what that row holds.** The first version
took the other meal's foods into the local one and then sent the union as the
meal's whole list. The union was only as complete as what this device could
see, and §18 is what the gap cost. Now `_mergeIntoServerMeal` only points the
local meal at the server's, and its foods are upserted into that meal one by
one: nothing in that request can remove a food it doesn't name.

**The row is not in step with the server yet.** The server answers a content
duplicate with its own row *as it holds it*: another device's session, not
completed; another device's meal, with that device's primary food; an entry in
the workout's slot, without this device's notes. The first version marked the
local row sent against the `local_rev` it had read, which made it clean — and a
clean row is the server's to overwrite on the next pull. A workout the user had
finished on this device showed as not done after the next sync.

| Time | Device | Server |
|---|---|---|
| t0 | session for today, completed here, `pending`; POST id=X | already has Y for that workout today, not completed; answers Y |
| t1 | `_markSent(Y, local_rev)` → `synced` | Y, not completed |
| t2 | the pull reconciles a clean row: completed ← false | Y, not completed |

That is §16's reason a repeat *applies* its fields, arriving from the other
side. §16 made the server apply what it was sent when it answers with the row
the id names. When it answers with a row the *content* names, it can't apply
anything — it has no way to know the two devices meant the same fields — so
the device has to know it wasn't applied. Every such answer is now marked with
`_markSent(…, -1)`: the row takes the server's id and stays `pendingUpdate`,
and this device's fields follow as an update of that row — later in the same
push for a workout exercise, in the next one for a session or a meal
(`_syncNewScheduledWorkout`, `_syncNewWorkoutExercisesBatch`, `_syncNewMeal`).
The update is last-writer-wins for the row's own fields, which is what every
other edit to it already is.

The rejected alternative was to have the server refuse a content duplicate
with 409. That is simpler on the server and strands the second device: it
holds a meal with foods in it and no way to learn which meal to put them in.

---

## 18. A meal's foods are upserted; a plan's workouts go whole

Part one sent two owned lists one member at a time: a meal's foods were added
with a batch and removed with `DELETE api/Meal/{m}/foods/{food}`, and a plan's
workouts likewise. Each removal needed a row in the deletion outbox carrying
the ids of both ends. The food DELETE was addressed by meal *and food item*,
so it could not say which of two portions of the same food to remove.

The first version of part two sent both lists the way set templates and logged
sets already went: whole, from their owner. The owner is what is dirty — the
owned-list triggers mark it for an addition, and marked it for a removal too —
and its push sent `PUT api/Meal/{id}/foods` with every entry under its id, or
`PUT api/WorkoutPlan/{id}/workouts` with every workout id. No outbox, and two
portions told apart by their ids. For plans it still works that way. For meals
it lost food, and a meal's foods are now upserted instead.

### What the whole list cost

A whole-list PUT says "the meal holds exactly these". A list this device builds
can only name what this device holds. Three ordinary situations left the
device's list short of the server's:

| Situation | What the PUT did |
|---|---|
| Device A logs lunch with a food it has just created, and pushes. Device B hasn't pulled since; it logs lunch too, and its create is answered with A's meal. | The merge added A's entries it could resolve. A's new food wasn't on B yet, so its entry was skipped — and B's PUT deleted it. A's copy of the meal was clean, so A's next pull deleted it there too. |
| A meal with an unsent change is skipped by the pull (a dirty list is this device's to send). Meanwhile another device adds a food to it. | The next PUT, built from the local list, erased it. |
| An entry whose food row is gone from this device (a dangling reference). | It had no food id to send, so it was left out — and deleted from the server, where the append-only push had always left it alone. |

The first version called the list's trade-off last-writer-wins, and for a
plan, that's roughly what it is. For a meal it was worse. Last-writer-wins
loses the other device's *edit*; this lost the other device's *data*, and the
"winning" device had never seen what it removed.

### Why nothing caught it

- **The compiler couldn't.** A list is a list. Nothing in the types says
  "complete" — whether the device's list was the meal's whole contents or only
  the part of it this device could see is a fact about another machine.
- **The tests couldn't, as written.** The fake API has no state: it answers a
  PUT with 200 and forgets it, so no test could observe what the server held
  afterwards. The merge test gave the other device's meal a food this device
  already had, so the one entry that would have been skipped never existed.
  And every test had one device; the failure takes two.
- **The design carried a rule across a boundary it doesn't hold across.** "The
  owner is dirty, and sends its list whole" came from set templates and logged
  sets, where it is right: those lists have one writer, the device that logs
  the set, so this device's list *is* the list. A meal has as many writers as
  the user has devices.

### Upsert by id, delete by id

A dirty meal now sends each of its foods to the foods batch that already existed,
`POST api/Meal/{id}/foods/batch`, as `{id, foodItemId}` (`_upsertMealFoods`).
The server stores each one through `ClientIds.CreateOrResolveAsync`: a repeat
of an id is that entry again, given the food sent; an id stored under another
of the caller's meals is moved into this one (the device's dedup folds move
foods between twin meals, ids and all); someone else's is refused with 409.
Nothing the request doesn't name is touched. Shipped apps send bare food item
ids, which the endpoint still reads, element by element, as new entries.

Removing a food is a DELETE again, recorded by the database like any other row
(`sync_triggers.dart`: the meal-food owned list has a deletion instead of
dirtying its owner on delete). It is addressed by the entry's own id —
`DELETE api/Meal/{m}/foods/{entryId}` — which is what tells two portions of
one food apart; the endpoint still takes a food item id from a shipped app.

Why this can't lose another device's food: every request names what it
changes. An upsert names the entries this device holds; a delete names one
entry this device removed. The server never has to read anything into an
absence. A dangling entry is neither sent nor deleted: it has no food id to
send, and its removal records nothing (the trigger's `EXISTS` condition) —
this device can't say what it was, so it says nothing.

| | Whole-list PUT | Upsert + DELETE |
|---|---|---|
| a food another device added, not yet pulled here | deleted | untouched |
| a food removed here | by its absence from the list | by its id |
| two portions of one food | by id | by id |
| a lost answer | the PUT again | the upsert again, which stores nothing twice |
| a food whose row is gone from this device | deleted | untouched |
| cost of a removal | nothing extra | one outbox row, one DELETE |

### What it still can't do

The upsert sends every food a dirty meal holds, including ones it pulled from
elsewhere. Suppose another device takes oats out of a meal this device holds.
If this device pulls first, the pull makes its clean copy of the meal match the
server's (`_applyServerMeal`), and the oats go. If it edits the meal *before*
pulling, the upsert sends the oats back. So a removal made on one device can be
undone by an edit on another that hasn't pulled — the reverse of the bug above,
and a much narrower one: an addition was erased whenever two devices logged the
same meal; this needs an edit to the same meal in the gap between the other
device's removal and this one's next pull.

Closing it needs one of two things: a sent/unsent state on every meal food, so
only unsent ones go, or the server's own record of what it deleted, so it can
refuse an upsert of an entry it has removed. The second is part three's
tombstones, which do it for every table at once (§23).

### A plan's workouts still go whole

A plan link has no id of its own: the server never named one, and older builds
stored the *plan's* id in the column. There is nothing to upsert a link by, so
a plan still sends its whole list, and a removal still dirties the plan. Two
rules keep that list from doing what the meal list did. It is only sent when it
is complete — while a workout in it is not on the server yet, the list waits
(§19) — and a clean plan takes the server's list on pull
(`_mirrorPlanWorkoutLinks`). What's left is last-writer-wins for the list: a
trainer adding a workout to a client's plan while the client's phone holds an
unsent change to that plan loses to the phone's list. The window is the push
debounce, ten seconds, and part three keeps last-writer-wins at the level of
the whole aggregate for the same reason: anything finer needs a version on
every row.

The server's replace now keeps exactly one link per workout. It used to keep
every link to a wanted workout, and the batch it replaced had stored a link
again each time it was sent one — so plans with twin links exist, and a replace
that kept them left the Trainer Console listing the workout twice.

### The replace endpoints keep ids, through one procedure

`ReplaceSetsAsync` and `ReplaceSetTemplatesAsync` used to mint fresh ids on
every replace, and the device paired the answer with its request by position.
So after every push, the ids the device held named rows the server had just
deleted, correct only for as long as nobody looked. Both now store each row
under the id it was sent with, and the device marks what comes back by id. An
id already stored under another of the caller's parents is moved (the device's
dedup folds move sets between twin session exercises, ids and all); one stored
under someone else's is refused with 409.

The replace was written out three times — the meal-food PUT was the third — and
the copies had already drifted: one detached the stale rows through a helper,
one pruned a loaded navigation, and none checked for foreign ids inside the
transaction. That last one mattered because the check was the only thing
keeping the bulk delete to the caller's rows: it deleted by parent *or by id*,
and an id is exactly what a caller chooses. Now there is one procedure,
`ReplaceListAsync` (`DbContextExtensions.cs`), and in one transaction it checks
for foreign ids, deletes — with the caller's ownership in the delete's own
condition — detaches, inserts and commits. The check makes the ordinary case a
clean 409. The ownership condition makes the race harmless: a row another
account stores under one of those ids between the check and the delete is not
deleted, and the insert fails on its key instead. A check that is a separate
read can only ever describe the past; the write has to carry the rule itself.

The batches that lead to a replace also stopped checking ownership twice. The
service used to ask who owned the parent, then call a repository that asked
again; now the repository's answer (null for a parent that isn't the caller's)
is the only check. An empty batch still asks, so it still answers 404.

---

## 19. `pending` ends the moment the server has the row

§15 moved "not pushed yet" from a null id to `pending`, and read it as "this
device hasn't heard back". The first version still set that status at the end
of a push rather than at the answer: `_syncNewPlan` marked the plan sent after
its workout list had gone, `_syncNewMeal` after its foods, and
`_mergeIntoServerMeal` gave the meal the server's id and left it `pending`
until the list succeeded. The reasoning — "marked first and then failing on
its list left the list behind a row that no longer looked like it had anything
to send" — was right about the list and wrong about the status. A failure
between the two requests left a row the server held at `pending`, and
`pending` is the one status every reader takes for "the server hasn't got it":

| Time | Device | Server |
|---|---|---|
| t0 | new plan P, and its placeholder sessions, `pending` | |
| t1 | POST P — answered | stores P |
| t2 | PUT P's workouts — times out; P stays `pending` | P |
| t3 | phase 5: a session of P. `_serverIdIfPushed(P)` → null, so `workoutPlanId: null`; marked `synced` | stores the session with no plan |
| t4 | nothing left to send for the session, ever | the Trainer Console lists it as unplanned |

Nothing on the device ever corrected t3: the session was clean, so the next
edit to it — if there ever was one — would have sent null again. The same read
dropped the workout from `_putPlanWorkouts`, which unlinked it on the server.

So every successful create or adoption now takes the row out of `pending`
straight away: `_markSent(…, -1)` records the server's id and leaves the row
`pendingUpdate` — on the server, still dirty — and whatever the push sends for
it next is what cleans it (`_syncNewPlan`, `_syncNewMeal`; `_mergeIntoServerMeal`
writes the id and the status in one statement). The status now records exactly
one fact: whether this device has heard the server has the row.

The one place that sets `pending` on purpose is `_keepWorkoutForHistory`, and
it is right to: it can't tell whether the server still has a workout it had
asked to delete, and with client ids it doesn't need to — the create goes out
under the id the workout already has, and the server answers with its row or
makes one (§16).

### One way to ask

"Is this row on the server?" was asked as `!= SyncStatus.pending` in some
places, `== SyncStatus.pending` negated in others, as a private `_onServer` in
the dedup folds, inside `_serverIdIfPushed`, and as `_pushed` in the meal
template store. It is now `SyncStatus.isOnServer`, beside `isDirty`, and every
Dart site asks that (the SQL filters that select by status keep their column
test; they can't call a getter). The template store, which keeps its facts in
SharedPreferences, calls its own check `_isOnServer` and documents it as the
same question. A question that decides what gets sent should have one
spelling, so that changing what it means changes it everywhere.

### A reference that can't be sent yet waits

`_serverIdIfPushed` returns null for a target that isn't on the server yet, and
the callers sent that null. The server can't tell "this session has no plan"
from "this session's plan hasn't arrived", so it believed the first. Null is not
an absence of an answer; it *is* an answer, and a wrong one.

Now a row whose reference can't be sent yet isn't sent. It stays dirty, and
goes on a later push, after its target's:

- `_scheduledWorkoutBody` returns null — the session waits — while its workout,
  its plan or the workout it was generated from is on this device but not on
  the server;
- `_putPlanWorkouts` sends nothing while a workout in the plan isn't on the
  server — sent without it, the list would unlink it from a server that may
  well have it (a lost answer, or a workout kept for its history);
- `_mealBody` waits for the meal's primary food, which it used to send as the
  all-zero id.

Pushes run in dependency order — workouts, then plans, then sessions — so the
usual wait is none at all: the target goes earlier in the same run. The wait is
for the run where the target's push failed. A target that is gone from the
device altogether is different: there is nothing to wait for, and the
reference goes as null (a plan deleted here has already detached its
sessions).

### Why nothing caught it

- **The compiler couldn't.** `_serverIdIfPushed` returns `String?`, and a null
  is exactly what a nullable JSON field takes. "Null because there is none"
  and "null because I can't say yet" have the same type.
- **The tests couldn't.** In every test the plan went up before its sessions,
  and the fake answered every request. The failure needs a request to fail
  *between* two requests of one row — the create answered, the list refused.

---

## 20. An answer says which item it answers

§17's content keys mean a batch, too, can answer an item with a row that isn't
the one it sent: the workout-exercise batch answers an item for an occupied
slot with the entry in it, and the session-exercise batch answers an item with
the entry the session already holds for that workout exercise, or under a fresh
id when the id sent is stored elsewhere. The first version paired such an
answer with its item on the device, by the server's own key — "matching on the
slot there is matching on the server's own key, not guessing". It was guessing:
the device's picture of the slot is not the server's.

| Time | Device | Server |
|---|---|---|
| t0 | entry *a* (Squat, position 0) removed: `pendingDelete`. Squat added back at 0 as *b*, `pending` | *a* in slot (Squat, 0) |
| t1 | the push creates first: POST *b* | slot taken: answers with *a* |
| t2 | no answer carries *b*'s id; the slot matches *a*, so *b* takes *a*'s id, `synced`, and *b*'s set templates replace *a*'s | *a* |
| t3 | the push sends *a*'s DELETE | *a* removed (or retired) |
| t4 | the next pull: *b* is clean and missing from the server, so it is retired | |

An undo, or taking the last exercise out and putting it back, and the exercise
vanished from every device. Two things were wrong, and both changed:

- **Deletes go first.** `_syncWorkoutExercises` sends a workout's removed
  entries before it creates anything, so by the time a create reaches the
  server the slot is free. A delete that fails stops that workout's push for
  the run, for the same reason.
- **The answer names its item.** Both batches now echo, on every entry that
  answers an item, the id that item was sent with (`requestedId`). Pairing is
  a lookup, not an inference, and the device never looks at a slot, a position
  or an order. Shipped apps read the keys they know and ignore the new one, and
  it is left out of every response that isn't a batch answer.

One pairing on the device is still not by id: the entries a session *create*
answers with. The server makes those itself, one per workout exercise, so
nothing was sent for them and there is no id to echo; they are linked by the
(session, workout exercise) key the server made them on — two ids, not a name
or a position. Anything they miss goes to the batch, which names its items.

### Names

The same guess was made with names. `_exerciseServerId` resolved a built-in
exercise this device hadn't linked yet through "a linked built-in of the same
name" — found with a substring search, so an unlinked Squat could go up as
Front Squat — and since the update path used it too, an edit could rewrite an
entry the server already held into a different lift, on every device and in the
Trainer Console. The push now matches nothing by name: an entry whose built-in
exercise isn't linked yet waits, `pending`, until `_syncSystemExerciseIds` links
it on the pull. That linking is now exact — the English name, else the German
one, ignoring case, each local row claimed once — and its old last resort, "the
only unlinked exercise a substring search turned up", is gone.

### Why nothing caught it

- **The tests answered in order.** Every stubbed batch answer listed its rows in
  the order they were sent and under the ids they were sent with; the slot
  fallback ran only in the one test written for it, whose slot held no row
  being deleted.
- **Test data had unique names.** No fixture held two exercises where one name
  contains the other, which is most of a real exercise catalogue.

---

## 21. The one content match: healing what schema 42 minted

Part one kept `_stampMealFoodEntriesFromServer` for one state, and the first
version of this part removed it for the reason §14–§16 give: with ids minted on
the device, nothing new needs it. The state is this. An older build's foods
batch committed on the server and its answer was lost, so the server's meal
holds this device's entries under ids the device never heard, while the
device's rows have no id. Schema 42 then gives those rows fresh ids — and they
are fresh, distinct from each other, and wrong: each is a second name for an
entry the server already holds under its first.

| Step | Device | Server |
|---|---|---|
| before the upgrade | lunch: five foods, no ids | lunch: the same five, under ids it minted |
| schema 42 | five fresh ids | |
| push | the lunch create is answered with the server's lunch; its five foods go up under the fresh ids | ten foods |

A lunch of five became ten: the doubled foods
`docs/trainer-console-duplicate-rows.md` §2 fixed, back for exactly the users
who had them before. Nothing new is at risk: data logged under this build has
had its id from the start. The migration's rows are.

So schema 42 flags each meal food it gives an id to (`id_backfilled`), and the
flag gets one look. Before a meal holding flagged foods is upserted — against
the foods its create was answered with, or one `GET api/Meal/{id}` for a meal
the server already had — and when the pull adopts such a meal, each flagged
food takes the id of an *unclaimed* server entry of the same meal naming the
same food item (`_healBackfilledEntries`). Unclaimed means no row on this
device holds that id, no deletion of it is waiting to go, and no other flagged
food took it first; so two portions each claim one entry, and a server entry
is claimed at most once. The flag is cleared whether or not a match was found.

The match needs no quantity of its own. A food item row is one logged portion
— adding a food writes a new row with that portion's macros — so the same food
item is the same food at the same amount.

Why this does not break "a name, a position or a response index is not an
identity": that rule is about pairing two rows that each have an identity, where
a guess can pair the wrong two. A flagged row has none. Its id was made up by
the migration, after the fact, and names nothing anywhere. The match adopts the
only identity the row ever had, which is on the server. It runs once per row,
only for rows the migration minted, so nothing logged since the upgrade — and
nothing twice — is ever matched this way. And the worst a wrong match can do is
give two portions of one food item each other's ids: the same food at the same
amount, which nothing can tell apart. It is the only content match on a meal's
foods, and nothing else should become one.

Schema 42 hasn't shipped, so the flag is part of it rather than a schema 43. A
schema number is a promise to the installs that already ran it; no install has
run this one.

### Why nothing caught it

- **The upgrade test asked the question the migration answered.** It checked
  that every row got an id, and that the ids were distinct. They were —
  distinct from each other. Whether they were distinct from what the server
  held is a question about another machine's history, and the test had one
  machine.
- **"Nothing new needs it" was true**, and it was the only thing anyone
  checked. A migration's output is old data wearing new clothes.

---

## 22. What went, and what stayed

| Removed | Why it was there | Why it can go |
|---|---|---|
| `_stampWorkoutExercisesFromServer` | GET the workout before creating its exercises, in case a lost response had already created them | the create is idempotent on the id; posting again *is* the question |
| `_stampMealFoodEntriesFromServer` | link local foods to the returned meal's foods by food item | a meal's foods are upserted by id; the one state it existed for, an older build's lost answer, is healed once for the rows schema 42 minted (§21) |
| the GET in the session-exercise sweep | find the entries the server made when the session was created | the session create and the exercise batch both answer with them |
| the pull's "session links" step | the same, in the pull | its null test would never have been true again |
| pairing batch answers by index, then by slot | — | every batch answer names the item it answers (`requestedId`, §20) |
| the name fallback in `_exerciseServerId`, and `_syncSystemExerciseIds`' "only candidate" | resolve a built-in that wasn't linked yet | a name is not an identity; an unlinked built-in's entry waits (§20) |
| `PUT api/Meal/{id}/foods` | added by the first version of this part, never shipped | a replace from a device that can't see the whole list deletes what it can't see (§18) |
| `markMealSynced`, `markPlanWorkoutSynced` | callers above | no callers |

The dedup folds all stayed. It is tempting to call them dead now, and for data
written from here on, they are: no retry makes a second row, and pulls no longer
overlap. But every device that ran an earlier build still holds what those
builds left, and the server still holds the twins they created, which a full
pull on a new phone brings straight down. The folds are what heal that. What
changed is their job description: `_deduplicateAll` now says in its doc comment
that nothing new should be added to them, and they can go when the data they
heal is gone.

---

## 23. What was rejected

- **An `Idempotency-Key` header.** The standard answer for payment APIs. The
  server stores key → response for some hours and replays the response to a
  repeat. It would have fixed retries, and nothing else: the device still
  wouldn't know a row's id until an answer arrived, so it still couldn't refer
  to a row it had just made, and the key would be a second identity living
  beside the row's, in a table of its own, expiring on a timer — a retry after
  the timer is a duplicate again. With the id minted on the device, the key
  *is* the row's primary key: it never expires, and it is the same id the pull
  and every later update use.
- **Better matching on the device.** That is what the table in §14 is. Every
  heuristic identified rows by something that is not an identity — a name, a
  position, a day — and each one had a case where two different rows share it
  (two workouts called "Upper A"; a superset that repeats an exercise; two
  portions of oats). §20's slot fallback was the last of them.
- **A separate client-reference column** on each server table, keeping the
  server's own primary key. It avoids trusting a client-chosen key, at the price
  of two ids per row, and every reference on both sides choosing one of them.
  The server's keys were already GUIDs, the owner check makes a chosen key
  harmless, and a v4 collision is not a real risk.
- **Refusing content duplicates with 409.** See §17.
- **Integer or sequential ids from the device.** Two devices would mint the
  same ones.
- **Keeping the server's unresolved entries in the meal's PUT.** It mends the
  merge in §18 and nothing else: a dirty meal skips the pull, so there is no
  list of the server's entries to keep. The device would have to read the meal
  before every write — a read-modify-write, with a window of its own.
- **Replacing only the entries this device knows about.** "Knows about" is a
  set the server can't see, so every request would have to carry it — every id
  held, plus the ones wanted. That is an upsert with explicit removals, which
  is what §18 does, with the removals sent as they happen.
- **A sync status on every meal food**, so only unsent foods go up. It closes
  the window §18 leaves (a removal undone by an edit on a device that hasn't
  pulled), at the cost of a status, triggers and sweeps for a table that has
  none. Part three's tombstones close the same window for every table.
- **A schema 43 for the heal flag.** §21: 42 hasn't shipped.

---

## 24. What the tests pin

In `test/sync/client_ids_test.dart` unless noted. Each was run against the
code before the change, or — for those marked \* — with just the one rule it
pins put back to its old form, and failed there. The two marked † were run
with `untracked` taken off the delete they cover, and failed; with the old
status test put back in the trigger as well, they pass — which is the point
of them: that test used to hide exactly this mistake.

| Test | Pins |
|---|---|
| *has its global id from the moment it is inserted* | §15 |
| *is created under that id, and a retry after a lost response sends the same one* | §14: the fake stores the POST and loses the answer |
| *whose id the server refuses (409) gets a fresh one* | §16 |
| *is not referred to by id until the server has it* \* | §16: `_serverIdIfPushed` |
| *records a DELETE for any row with an id, pushed or not* \* | §15: the trigger asks only for an id; a built-in exercise records nothing |
| *whose create reached the server but whose answer was lost is deleted there too, and not brought back* \* | §15: the fake stores the POST and loses the answer; the delete goes through the weight screen's own path; one DELETE, and the pull doesn't restore the row |
| *that was never sent costs one DELETE, which a 404 settles* \* | §15: the cost, and that the outbox ends empty |
| *a local row folded into another holding the same id records no DELETE for it* † | §15: `_deduplicateAll` stays `untracked`; tracked, it deletes the server's live meal |
| *a new meal the server answers with one already here records no DELETE when it moves into it* † | §15: `_mergeIntoServerMeal` stays `untracked` |
| *two portions of one food are told apart by their ids* \* | §18: a removed food is a DELETE by the entry's id |
| *an edit sends only this device's foods, and none of them as a list that could leave another device's out* \* | §18: the upsert, not a replace |
| *a new meal the server already had for that day sends only its own foods to it, and is on the server from then on* \* | §17–§19: only this device's foods; `pendingUpdate` after the create even when the foods fail; its fields follow as a PUT |
| *a new meal answered with another stays changed, so its own fields follow as an update* \* | §17 |
| *a food not on the server yet leaves the meal to go again* | §18 |
| *a food whose row is gone from this device is neither sent nor deleted* \* | §18: the trigger's `EXISTS` condition |
| *an id the server refuses (409) is the only one replaced* \* | §16: `_refusedId` |
| *a clean meal takes the server's list on pull, a dirty one keeps its own* | §18 |
| *a meal this device hasn't pushed is adopted by the pull* \* | §15: the fallback tests status |
| *a removed one goes as the list without it, not as a DELETE* (plans) | §18 |
| *a clean plan takes the server's list on pull* | §18 |
| *is out of pending as soon as its create is answered: a plan whose workouts then fail to go still reaches its sessions* \* | §19: `_syncNewPlan`'s `_markSent(…, -1)` |
| *a new meal whose foods fail to go is on the server, and is updated rather than created again* \* | §19: `_syncNewMeal`'s `_markSent(…, -1)` |
| *a session whose plan isn't on the server yet waits for it, rather than going without it* \* | §19: `_scheduledWorkoutBody` |
| *a plan's list waits for a workout the server may not have, rather than unlinking it* \* | §19: `_putPlanWorkouts` |
| *a create the server answers with another row stays changed, so this device's fields follow as an update* \* | §17: sessions |
| *one taken out and put back in the same place is deleted before the new one is created* \* | §20: the request order |
| *an answer is paired with the item it names, not by slot* \* | §20: `requestedId`; the twin answered with the slot's entry takes its id and follows as an update |
| *one whose built-in exercise isn't linked yet waits, and never goes up as another lift with a similar name* \* | §20: no name fallback, in the create or the update |
| *built-ins are linked to the server's by their exact name only* \* | §20: `_syncSystemExerciseIds` |
| *a food an older build sent but never heard back about* — three tests: *in a meal the server has*, *in a meal the create is answered with*, *in a meal the pull adopts* \* | §21: the flag, the three places the heal runs, one server entry per flagged row, the flag cleared, asked once |
| *a meal template is created under the id minted when it was made* | §15, for SharedPreferences |
| *deleted before the server confirmed it is still deleted there, in case its create landed* \* (templates) | §15 |
| *an install upgraded from schema 41* \* | §15: ids backfilled and distinct, built-ins left alone, statuses moved, owners dirtied, the never-sent meal food flagged; a deleted never-pushed row is recorded like a pushed one |
| `sync_tracking_migration_test.dart` › *a trigger an earlier build installed is replaced on open, with no schema bump* \* | §15: an install holding the status-gated trigger takes the new one from `installSyncTriggers` |
| `sync_service_test.dart` › *takes the id of the row the server answers with* \* | §17, §20: the slot's entry, paired by `requestedId`, followed by a PUT |
| `sync_rework_test.dart` › *are linked by the item each answers, not by position* \* | §20: the session-exercise batch |
| `FitTracker.Api.Tests/ClientIdCreateTests.cs` (30 tests) | §16–§20: a repeat returns and updates the same row with no second; every create the app sends; no id still mints one; the PK race; foreign ids refused, including a system exercise's and another user's session; the 409 filter; content de-duplication still answering with its own row; replaces keeping and moving ids; a replace never deleting a row that isn't the caller's, with another account's row appearing between the check and the delete; the foods batch storing each entry once, removing nothing, moving an entry between the caller's meals, refusing someone else's, and reading both shapes; removing a food by its entry id; the plan replace, including empty lists and twin links; every batch answering 404 for someone else's parent, empty ones included; both batches echoing `requestedId`, and nothing else carrying it; both shapes of the session-exercise batch; `TotalWeightGrams` |

The server tests were mutation-checked the same way: with ids ignored, with the
set replace minting ids, with a batch's ownership check removed, with the plan
batch's duplicate check removed, with a repeat that returns without applying,
with the template's weight left unsaved — and, for the review's changes, with
the replace's delete unscoped, the foods batch ignoring ids or not moving an
entry, the foreign owner check gone, the bare-id reader gone, removal by food
item only, twin plan links kept, an empty batch answering `[]`, and either
batch's echo removed.

Existing tests changed where they had encoded the old contract. The fake API
now answers an unstubbed POST the way the API does for a create it accepts —
with what it was sent, a batch naming each item's id as `requestedId` — can
fail one with a status and a body or lose its answer, and records every request
in order. Tests that stubbed a server-minted id for a batch now expect the ids
the device sent. A food removed from a meal now expects a DELETE by the entry's
id, and a food added to one an upsert naming it; a workout exercise answered
with the slot's entry now expects the answer to name it and a PUT to follow;
and a workout kept for its history now comes back `pending` rather than
`pendingUpdate` (§16).

Three tests asserted that deleting a row that was never pushed tells the server
nothing, and now assert the opposite: *the server never had records no DELETE
for it* became *records a DELETE for any row with an id, pushed or not*; the
meal-template test *deleted before it was pushed tells the server nothing*
became the lost-answer case above; and the schema-41 upgrade test's last check
now expects both deletions recorded.

---

## 25. The rules part two leaves behind

- **A row is born with its id.** Never write `server_id` null to "re-queue" a
  row. The server mints an id for one sent without, the device marks what
  comes back by id, and so it never recognises the answer: the row is sent
  again on every push. Re-queue with the status.
- **"On the server" is `SyncStatus.isOnServer`.** Never test `serverId` for
  null; the test still compiles and is simply never true again. Read `pending`
  as "this device hasn't heard back", not "the server doesn't have it" — and
  end it the moment a create is answered, with `_markSent(…, -1)`, before
  anything else the push sends for that row.
- **A delete is recorded for any row with an id, pushed or not.** A DELETE for
  a row the server never got costs a 404, which the push drops; skipping it
  loses the delete whenever a create's answer was lost. The flip side is
  sharper than part one's: an engine delete outside `untracked` is now a
  server DELETE even for a `pending` row — including one that shares its id
  with a row the server has.
- **Send a reference only once its target is on the server, and until then
  hold back the row that refers** (`_serverIdIfPushed`). Never send null in the
  reference's place: the server stores it.
- **Keep the id a create answers with — and if it isn't the one you sent, the
  row stays `pendingUpdate`.** The server de-duplicates by content, answers
  with its own row as it holds it, and has applied none of yours. What follows
  the create is written for an answer that names a row that already exists:
  add to it, never replace it.
- **A batch's answer names the item it answers** (`requestedId`). Pair by it;
  never by index, position, slot or name. Send deletes before creates.
- **A create with an id is the row's whole current state.** The server applies
  a repeat; that is what makes it safe to re-send one whose answer was lost.
- **A list with one writer can be sent whole; a list with several is upserted
  by its members' ids, with each removal its own DELETE.** Set templates and
  logged sets are the first kind; a meal's foods are the second. A plan's
  workouts are sent whole because a link has no id, and pay last-writer-wins
  for it. Either way a clean owner takes the server's list on pull, and the
  sync engine's own write that changes one marks it (`_dirtyIfClean`).
- **A new create endpoint** takes an optional `Id`, resolves it through
  `ClientIds.CreateOrResolveAsync` with an owner lookup, and inserts with
  `SaveNewAsync`. **A batch against a parent that isn't the caller's answers
  404**, never `200 []` — empty batches included — and the owner is checked
  once, where the write happens. **A list replace goes through
  `ReplaceListAsync`**, whose delete carries the caller's ownership itself.
- **The deletion outbox is for rows, and for members of an upserted list.** A
  member leaving a list that is sent whole is a change to its owner.
- **The schema-42 heal is the only content match on a meal's foods.** It adopts
  an identity a migrated row never had here. Don't add another.

Names in part one that this part changed: `_syncMissingScheduledExerciseSets`
is now `_syncSessionExercises`, and `_addMissingPlanWorkoutLinks` is now
`_mirrorPlanWorkoutLinks`. Names the review changed: `_putMealFoods` is now
`_upsertMealFoods`, `_storeScheduledExerciseServerIds` links only a session
create's answer (the batch's goes through `_linkAnsweredScheduledExercises`),
and the dedup folds' `_onServer` is `SyncStatus.isOnServer`.

---

# Part three: pull only what changed, with explicit deletes

Parts one and two made both ends honest about identity and about what changed
on the device. The pull was still the old one: every step downloaded every row
the account had ever written, and a row missing from that download was read as
"deleted somewhere else". That is expensive, which is why the pull still ran at
most every six hours, and it is a guess, which is why §5 needed a guard for the
day the guess is wrong.

Part three replaces the guess with a record and the full download with a
delta. The server keeps two facts it never had: when each aggregate last
changed, and which rows it deleted. A new endpoint, `GET api/Sync/changes`,
sends a device what changed since the last time it asked and what was deleted
since, and a create naming a deleted id is refused.

This part lands in one pull request in two halves. The server's half (§26–§34)
is written first and deploys first, ahead of any app that uses it; every list
endpoint stays as it was, for shipped apps and the Trainer Console. The device's
half follows in the same pull request and is written up in §35 onwards.

---

## 26. Why deleted things kept coming back

Of the four symptoms in §1, "deleted things come back" is the one that survived
the most fixes. Each earlier fix closed one road back, and each road was a
different way of not knowing about a delete:

| How a deleted row came back | Closed by |
|---|---|
| The device saw a row missing from a full list, took it for lost, and pushed it again | Part one §5: a clean row missing from a list is deleted here instead |
| A row deleted on the device while its create's answer was still lost left no DELETE behind | Part two §15: every row with an id records its DELETE |
| A device that hasn't pulled yet still holds the row, and sends it: an edit to a meal upserts every food it holds, the one removed elsewhere included (§18); a retried create re-sends a row whose answer it never heard | This part: the server refuses to re-create an id it deleted (§30) |
| The pull can only learn of a delete by noticing an absence | This part: the server records the delete and says so (§29) |

The last row is the one that matters for everything else. Part one's §5 already
said it: "absent from a list" is an inference. It rests on the list being
complete, and a list can be short for reasons that have nothing to do with
deletes — a server fault, an endpoint that filters, a response cut off. Part
one guarded the worst of it (an empty list deletes nothing) and admitted the
rest.

It also blocks the delta. A pull that only fetches what changed does not list
the rows that didn't, so in a delta *every* unchanged row is absent. The moment
the pull stops downloading everything, absence stops meaning anything at all.
An incremental pull needs deletes to be positive facts — a row the server
writes when it deletes something, which says what and when. That row is a
**tombstone**.

### Why nothing caught it

- **The compiler couldn't.** An absent row is not a value. There is no
  expression in either codebase whose type is "the row the server no longer
  has"; there is only a list that is one element shorter than it used to be,
  and a list of any length type-checks.
- **The tests couldn't.** A pull test stubs the server's list, so "deleted
  elsewhere" is a list the test itself wrote one element shorter. The test and
  the pull share the inference, and neither can check it: the question — did the
  server delete this, or just not send it? — is about another machine.

---

## 27. Every aggregate knows when it last changed

### What is stamped

Nine tables are **aggregate roots**: the rows the feed ships, each with
everything that hangs off it, exactly as the list endpoints already return
them. Each gained `UpdatedAt` (UTC) and implements `ISyncRoot`
(`FitTracker.Api/Models/ISyncRoot.cs`):

| Root | Owner column | Its children |
|---|---|---|
| `Exercise` (the user's own) | `UserId` (null for built-ins) | — |
| `Workout` | `UserId` | exercise entries (`WorkoutExercise`), their set templates |
| `WorkoutPlan` | `UserId` | its workout links (`WorkoutPlanWorkout`) |
| `ScheduledWorkout` | none — its workout's `UserId` | exercise entries (`ScheduledWorkoutExercise`), their logged sets |
| `Meal` | `UserId` | food entries (`MealFoodEntry`) |
| `FoodItem` | `UserId` | — |
| `MealTemplate` | `UserId` | items |
| `WeightTracking` | `UserId` | — |
| `UserSettings` | `UserId` | — |

The stamp lives on the root, not on every row, because the root is what the
feed sends: a device receiving a session replaces its exercises and sets by id
in one go, so it never needs to know which set changed, only that the session
did. That is also why a child's change has to reach its root. A logged set that
changes without its session changing is a set the feed never sends.

### Who stamps it

Nobody by hand. `SyncChangeInterceptor` (`FitTracker.Api/Data/`) runs before
every save, reads the change tracker, and:

1. stamps every root the save adds or changes;
2. stamps the root of every child the save adds, changes or removes — and when
   a change *moves* a child (a meal food upserted into another of the caller's
   meals, which is how part two's dedup folds reach the server), both roots,
   the one it left as much as the one it joined;
3. writes the tombstones (§29).

A root the save isn't already holding is stamped with one `UPDATE` of its
`UpdatedAt` column, issued just before the save's own statements. It is not
loaded. The first version loaded every such root, tracked, and let the save
write it back. That cost a `SELECT` and a whole-row `UPDATE` per save, and the
foods batch saves once per entry, so a meal of eight foods was written eight
times.

A root is also stamped at most once per transaction
(`SyncChanges.StampAsync`, which keeps a record per context of what the
current transaction has stamped). Inside one transaction nobody else can see
anything before the commit. The first stamp is therefore the one every reader
sees, and the next seven would only take the same row lock again. The
record is what makes a foods batch write its meal once, and a sets replace
write its session once instead of twice (§28).

Outside an explicit transaction that `UPDATE` commits on its own, ahead of the
save it belongs to. If the save then fails, the root has been stamped for
nothing and the feed sends it once more than it needed to. That is the harmless
direction. The other order, a save that commits while its stamp doesn't, is a
change nobody hears of.

This is part one's argument about triggers, on the other side of the wire. A
rule every repository must remember ("set `UpdatedAt` when you change a root,
and when you change a child, find its root and set that") is a rule the next
repository forgets, and forgetting it compiles, saves, answers 200 and loses
nothing anybody can see — until a device never receives the change. The
interceptor is registered in `AppDbContext.OnConfiguring`, not in
`Program.cs`, so no context can be built without it: the API's, the test
fixture's, a second one a test opens mid-call.

**Rejected:**

- **Setting `UpdatedAt` in each repository method.** The discipline this whole
  rework has been removing, one table at a time. Part one moved it into the
  device's database for the same reason.
- **Postgres triggers.** They would see bulk statements too (§28), which is
  their one real advantage. But the tests run on SQLite, built from the model
  with `EnsureCreated()`, so a trigger written in a migration would be
  invisible to every test in the suite. That is exactly how three indexes once
  drifted from the model for months (`.github/workflows/api.yml` says so), and a
  change-tracking rule nothing tests is worse than an index nothing tests.
- **Postgres's `xmin`, or a row version per table.** A version per row answers
  "did this row change", not "did this aggregate change". `xmin` in particular
  is a transaction counter that wraps around and has no index, so it can't be
  the cursor.

### The trainer's writes are the client's changes

The owner is the row's owner, not whoever saved. A trainer editing a client's
workout from the Workout Builder writes rows whose `UserId` is the client's,
through the same services the client's own app uses
(`docs/trainer-workout-builder.md` §1), so the client's workout is stamped and
arrives in the client's feed, and a trainer deleting it writes the client's
tombstone. Nothing special happens for trainers; it falls out of stamping the
row that changed. The tests pin it anyway
(`ATrainersEditBumpsTheClientsWorkout`, `ATrainersDeleteWritesTheClientsTombstone`,
`ATrainersEditReachesTheClientsFeedAndNotTheTrainers`), because part four will
hang the trainer's live notifications off exactly this.

### A write that changes nothing stamps nothing

EF marks an entity modified only when a value actually differs. So an update
that writes back what was already stored — a repeat of a create carrying the
same fields, a PUT of an unchanged meal — stamps nothing, and the feed does not
send the row again. A repeat that *does* carry a change is an update like any
other and is stamped (`ARepeatedCreateThatAppliesAChangeStampsTheRoot`). Part
two's reason a repeat applies its fields (§16) is also why it must be stamped:
the device's other installs only hear of that edit through the feed.

That is correct for the server, and it puts one obligation on the device,
which §35 has to meet: a device that skips an aggregate in a delta because its
own copy is dirty cannot count on the push to bring it back. If the push turns
out to change nothing on the server, there is no echo.

### Indexes

Each root has `(UserId, UpdatedAt)`, which is the feed's whole query: this
user's rows changed since the cursor. EF dropped six single-column `UserId`
indexes in the same migration, since the composite serves both. Two roots
differ:

- **`ScheduledWorkout`** has no owner column; it belongs to whoever owns its
  workout. Its index is `(WorkoutId, UpdatedAt)`: the feed joins the user's
  workouts, then range-scans each one's sessions by when they changed.
- **`UserSettings`** has none. Its unique index on `UserId` already narrows a
  user to one row, and a second index would be pure write cost.

### Existing rows

Migration `AddSyncChangeTracking` backfills `UpdatedAt = now()` on all nine
tables. The column default would otherwise be year 1, which hides every
existing row from every cursor; with the backfill, the first delta any device
asks for after the deploy, from any cursor earlier than it, is a full pull.

---

## 28. What the interceptor can't see

The interceptor sees the change tracker, and the change tracker sees what goes
through it. Three kinds of write don't:

- `ExecuteDelete` and `ExecuteUpdate`, which translate straight to SQL;
- the database's own `ON DELETE CASCADE` and `ON DELETE SET NULL`, which delete
  or change rows of *other tables* that EF never loaded;
- raw SQL, of which there is none on synced tables.

Every one of these on synced data has to say what it did by hand, with three
helpers in `SyncChanges` (`FitTracker.Api/Data/SyncChanges.cs`):

- `TouchAsync` stamps roots named by id, in one statement;
- `TouchWhereAsync` stamps whichever roots a predicate matches when the
  statement runs;
- `Bury` adds tombstones to the next save.

These are all of them:

| Call site | What EF doesn't see | What it now does |
|---|---|---|
| `ReplaceListAsync` (`DbContextExtensions.cs`), behind the set and set-template replaces | the bulk delete of the list — and of the caller's rows stored under the sent ids in *other* lists, which the app moved there | immediately before the delete, one statement stamps the list's own root and the root of every row the delete is about to remove |
| `WorkoutRepository.DeleteWorkoutAsync` | the bulk delete of the workout's placeholder sessions | a tombstone for each one actually deleted |
| the same | the cascade deleting links in plans that list the workout | stamps, by predicate, the plans listing it, immediately before the delete |
| `WorkoutRepository.DeleteWorkoutExerciseAsync` | the bulk delete of the placeholder entries sessions hold for the exercise | stamps those sessions |
| `WorkoutPlanRepository.DeletePlanAsync` | `SET NULL` on each of the plan's sessions | stamps, by predicate, the plan's sessions, immediately before the delete |
| `MealRepository.DeleteMealAsync` | the cascade deleting the meal's foods | nothing is left to the cascade: the save loads the foods and deletes them itself, and each gets a tombstone (§29) |
| `UserRepository.DeleteUserAsync` | everything, by cascade | nothing: the account's tombstones go with it, and there is no device left to tell |

Each runs in one transaction, begun before anything it decides from is read,
so the stamp or the tombstone commits if and only if the write it describes
does.

### A list read first is already out of date

The first version of this table did the right things from the wrong
information. Each call site read a list, then wrote. It read the roots to stamp
and the sessions that were "only placeholders", and afterwards it deleted.
The list was correct when it was read. By the time the delete ran, another
request could have committed a change it didn't include. Postgres runs these
transactions at READ COMMITTED, so each statement sees whatever has committed
by the time that statement starts. Starting a transaction is not enough: a
transaction begun before the read still lets the next statement see a newer
database than the read did.

| Time | Trainer deletes a client's workout | The client's phone |
|---|---|---|
| t0 | reads the sessions: all placeholders, none has a logged set | |
| t1 | | logs a set in one of those sessions and commits |
| t2 | deletes the sessions it read, by id | |
| | the cascade deletes the set; the session's tombstone tells every other device to delete it too | the set is gone from the server |

The same shape hid in four more places. A plan linked the workout between the
read of the plans and the cascade that removed the link. A session was
scheduled under a plan between the read and `SET NULL`. A set was stored under
an id the replace was sent between the read of the roots and the delete. A food
was moved into a meal between the read of its foods and the meal's cascade.
Each time, a row was changed or deleted and nothing told a device.

The fix is the same each time: **the write asks the question itself, as it
runs.**

- **A delete that was guarded by a read repeats the guard in its own
  predicate.** The placeholder delete is `emptySessionIds.Contains(sw.Id) &&
  !sw.Exercises.Any(e => e.Sets.Any())`. A session that gained a set since the
  read is left alone. The call site then compares the row count with the list
  it read. For a workout, the rows actually deleted get tombstones and the
  workout stays (`HasLoggedHistory`). For a workout exercise, the entry is
  retired instead of deleted, because it has history now. A tombstone is
  written only for a row the delete really removed. A tombstone for a session
  that survived would make every device delete that session, and the set with
  it.
- **A stamp before a cascade is a predicate, issued immediately before the
  statement that cascades.** For example,
  `WorkoutPlans.Where(p => p.PlanWorkouts.Any(l => l.WorkoutId == id))`, with
  no list of ids read beforehand. The window can't be closed completely
  without locking, but there is no longer a round trip inside it. The
  `UPDATE` also takes a row lock on every root it stamps. Every other writer of
  that root's children stamps the same row (§27), so that writer now waits for
  this transaction to finish.
- **The replace names its list's root outright**
  (`ReplaceListAsync(…, listRoot, …)`), as well as the roots of the rows it is
  about to delete. So even an empty list stamps, and locks, its root. The replace
  records that root as stamped, so the insert's save doesn't write it again.

Nothing in the suite could see any of this, because it takes two requests.
Every test runs one call on one connection, and a race needs a second writer
between two of that call's statements. `InterleavedCommit`
(`FitTracker.Api.Tests/InterleavedCommit.cs`) plays that writer. It runs one
statement on the call's own connection just before the call's first write, so
the call has already read and hasn't written yet. Each race above now has a
test that injects the other request's row there. The test fails against the
read-then-write version and passes when the write asks for itself.

### Why nothing would catch the next one

This section is the one most likely to be wrong again, and it is worth being
exact about why.

- **The compiler can't tell you.** `ExecuteDeleteAsync()` returns the number of
  rows it deleted; the method compiles and the rows are gone. `Remove(workout)`
  compiles to a delete of one row in one table, and nothing in its type says
  that `AppDbContext`, in another folder, told Postgres to delete rows of another
  table with it. What the interceptor can see is a property of a
  runtime object — the change tracker's contents at the moment of a save — and
  no type describes it.
- **The ordinary test can't either.** The replace tests from part two replace a
  list with a non-empty list. The inserted rows are tracked, the interceptor
  stamps their root, and the test passes whether or not the bulk delete said
  anything. The bulk delete is only on its own when the list is replaced with
  *nothing*, or when a row moves in from another parent, and those are the two
  cases the tests had to be written for (`AReplaceThatOnlyDeletesBumpsItsRoot`,
  `ARowAReplaceMovesBumpsTheRootItLeft`).

So the rule is a rule, and the test is how it is kept: **a new `ExecuteDelete`
or `ExecuteUpdate` on a synced table, or a new `ON DELETE` rule between them,
stamps or buries at the call site — by predicate, in the write's transaction,
immediately before it, never from a list read earlier — and gets a test that
backdates every root (`DbFixture.Backdate`) and checks the one it should have
moved, and one that commits a row in between with `InterleavedCommit`.**

---

## 29. Tombstones

A `SyncTombstone` (`FitTracker.Api/Models/SyncTombstone.cs`) is five columns:
its own id, the owner's `UserId`, an `EntityType` (`exercise`, `workout`,
`workoutPlan`, `scheduledWorkout`, `meal`, `mealFood`, `foodItem`,
`mealTemplate`, `weight`), the deleted row's `EntityId`, and `DeletedAt`. The
interceptor writes one in the same save as every root delete, so a delete that
commits has its record and one that fails has none.

### Why meal foods, and only meal foods

Children don't need tombstones. The feed ships an aggregate whole, and a
device replaces its children with the ones it received, so a set template or a
logged set that is gone from the session is gone from the device. A meal's
foods are the exception because of what part two made them: the only list
**upserted by id from several writers** (§18). Every other list is sent whole by
the one device that owns it (sets, set templates) or has no ids (plan links).
A food's id is therefore one a device that hasn't pulled can send again, into
this meal or — after its dedup folds moved it — into another, and refusing
that (§30) needs a record of the id.

For the same reason a deleted meal's foods get tombstones too. Without them, a
device that had folded the deleted meal's twin into another could upsert the
deleted meal's foods into the survivor. The database would cascade them without
EF ever loading them. The first version listed them with a `SELECT` before the
save and tombstoned that list. It was a list of what the cascade was *expected*
to remove, and it was wrong both ways:

- a food moved into the meal after the `SELECT` went with the cascade and no
  tombstone (§28's race);
- a food the same save moved *out* of the meal was still listed under its old
  meal. It got a tombstone although it survived, and the feed would have told
  every device to delete a live food.

The interceptor now loads the meal's foods, tracked, and deletes them itself
in the same save (`DeleteFoodsOfAsync`). The tombstones are then for exactly
the rows the save deletes, by construction. A tracked food answers that query
with its current `MealId`, so one this save moves elsewhere is recognised and
left alone. `MealRepository.DeleteMealAsync` stamps the meal first, inside its
transaction, and that stamp is what closes the race. The foods batch, which is
how the app adds and moves foods, stamps the same meal row inside *its*
transaction before writing a food. Each of the two therefore waits for the
other's row lock. A move either commits before the delete's stamp, and the load
sees its food, or waits until the delete has committed and then finds no meal
to write into.

Workout exercises are the nearest case: the device creates them by id, and
both the trainee and a trainer's Workout Builder remove them. A deleted one is
not tombstoned. That is left for now: a removed entry with history is retired
rather than deleted, the workout it left is re-sent whole, and the trade-off is
written down in "What is deliberately not here yet".

### Never pruned

Tombstones are kept for ever, deliberately:

- a device's cursor can be any age — a phone left in a drawer for a year — and a
  pruned tombstone is a delete that device never hears of, which is the bug
  this part exists to end;
- the 410 in §30 refuses a deleted id for as long as the tombstone exists, and
  a device holding the row is exactly as old as its cursor;
- a tombstone is five narrow columns. A heavy user deleting a hundred rows a
  week writes about a megabyte a year, indexes included.

Pruning is a job with a cut-off that has to be chosen, a rule for what a device
older than the cut-off does, and a test for both. None of it is needed yet.

### Why not a `DeletedAt` column on each table

Soft-delete would have given the feed the same fact without a new table. It
would also have put a filter in every read in the API: every list endpoint,
every Trainer Console aggregate, every ownership check, every content
de-duplication. `docs/trainer-session-review.md` §3 is what one such column cost
— `RemovedAt` on workout exercises — and its rule, that every query answering
"what is in this workout" must exclude it and every query resolving history
must not, is one every new query has to remember. Nine such columns would be
nine such rules. A tombstone keeps deletion out of every read but the one that
asks about it.

---

## 30. A deleted id can't come back

`ClientIds.CreateOrResolveAsync` gained one row in its table
(`FitTracker.Api/Services/ClientIds.cs`):

| The id… | The create… |
|---|---|
| names one of the caller's rows | applies the sent fields and returns it |
| names someone else's row | 409 (`id_in_use`) |
| **names a row the caller deleted** | **410 (`id_deleted`)** |
| is new | inserts under it |
| was not sent | mints one — shipped apps are unaffected |

### Why refuse rather than re-create

The only device that sends a deleted id is one that hasn't heard of the delete.
Here is §18's open window, which part two named and left for this part:

| Time | Device A | Server | Device B (hasn't pulled) |
|---|---|---|---|
| t0 | removes the oats from lunch; DELETE by the entry's id | entry deleted | lunch holds the oats |
| t1 | | | adds a banana to lunch; the dirty meal upserts every food it holds, oats included |
| *before* | | the oats are created again, under their old id | |
| *now* | | 410, naming the oats' id | deletes its oats |

Re-creating would be the server agreeing with whichever device spoke last,
which is last-writer-wins for the row's *existence* — and the writer that speaks
last after a delete is, by construction, the one that didn't know about it. A
lost create answer (§15) ends the same way: a retry after the row was deleted
elsewhere would bring it back.

The 410 names the id, as the 409 does (`ClientIdGoneFilter`), because a foods
batch can be refused for its entries and the device has to know which.
It is registered globally for the 409's reason: a controller that forgot a
catch would turn a deleted id into a 500 the app retries for ever.

### A batch is refused whole

The body is `{ "error": "id_deleted", "id": "…", "ids": ["…", …] }`. `ids`
lists every deleted id the request carried. `id` is the first of them, kept
because the device's first reader of a 410 looks there. A single create
carries one id, so there the two say the same thing.

The foods batch (`MealRepository.UpsertFoodEntriesAsync`) used to find out
about a deleted id the way every create does: one entry at a time, as it
reached it. Each entry saves on its own, and there was no transaction around
them. When entry *k* was refused, entries 1 to *k*−1 had already been
committed, the meal had been stamped, and the entries after *k* had never been
looked at. Other devices then pulled a half-applied meal. The answer also named
one gone id, so a meal holding *n* foods removed elsewhere took *n* sync rounds
to settle.

Now the batch runs in one transaction. Before it writes anything, it asks
about every id it was sent in one query: which of them have a tombstone of the
caller's and no row. If any do, it applies nothing and answers 410 with all of
them. The device drops those entries and sends the rest in one more round. Any
other refusal partway, such as a 409 for someone else's id, rolls back the
entries before it too. The per-entry tombstone lookup inside `ClientIds` is
given `_ => false` there, because the batch has already asked.
`ABatchCarryingDeletedIdsIsRefusedWholeAndNamesEveryOne` and
`ABatchRefusedPartWayAppliesNothing` pin both.

### Before the content check

Meal and session creates also de-duplicate by content (§17): a meal for a day
and category that already has one is answered with that meal. The tombstone is
checked first, before `insert` runs, and this ordering is the point of a test
(`ADeletedMealIsGoneEvenWhenItsDayHasAnotherMeal`). Checked after, a stale
device's create of a deleted lunch would be answered with the day's *other*
lunch — logged since, on another device — and the stale device would then move
the deleted lunch's foods into it.

### Scoped to the caller

The check asks whether *this caller's* tombstone names the id. Another
account's tombstone says nothing about this caller's rows, and refusing on it
would tell the caller that the id had once existed.
`SomeoneElsesDeleteDoesNotStopACreate` pins it: with the owner taken out of the
lookup, it fails.

### What it costs

Delete wins over a concurrent edit. A food added, offline, to a meal another
device has since deleted is lost with the meal. That is the usual rule for
tombstones, and the alternative — the edit resurrects the meal — is the bug.

Every create that sends an id pays one indexed lookup, `(UserId, EntityId)`,
and only when the id isn't already stored: a repeat is resolved before it. The
lookup is `ISyncTombstoneRepository.WasDeletedAsync`, which the services
depend on directly. There is one exception. A workout exercise is never
tombstoned (§29), so its create passes `_ => false` rather than run a query
that can only answer no. That query would also have suggested, to anyone
reading it, that a removed entry's id is refused. It isn't.

---

## 31. The changes feed

`GET api/Sync/changes?since=<ISO-8601 instant>` (`SyncController`,
`SyncFeedService`), authorized, for the caller's data only:

| Field | Holds |
|---|---|
| `exercises` | the caller's own exercises, as `GET api/Exercise/UserExercise` returns them |
| `workouts` | as `GET api/Workout`: every exercise entry — retired ones with `removedAt` set — and their set templates |
| `workoutPlans` | as `GET api/WorkoutPlan`, with the whole `workoutIds` list |
| `scheduledWorkouts` | as `GET api/ScheduledWorkout`, with every exercise and its logged sets |
| `foodItems` | as `GET api/FoodItem` |
| `meals` | as `GET api/Meal/all`, with every `foodEntries` entry |
| `mealTemplates` | as `GET api/MealTemplate`, with every item |
| `weights` | as `GET api/WeightTracking/TrackWeight` |
| `settings` | as `GET api/UserSettings`, or null when unchanged or never saved |
| `deleted` | `[{ entityType, entityId, deletedAt }]`, every delete of the caller's since the cursor — or ever, without one |
| `cursor` | the `since` to send next time |

Each list holds the aggregates whose root was stamped at or after `since`.
Without `since`, every list holds everything and `deleted` holds every
tombstone the caller has. Built-in exercises are not the caller's data and are
never in it; linking them to the device's seeded copies still goes through
`GET api/Exercise/AllExercises`.

### No cursor is not the same as no data

The first version sent no deletes with a full answer. Its reasoning was that a
device with no cursor starts from nothing and holds nothing a tombstone could
remove. That is true of a fresh install. It is false of the device that asks
first and most often: an install upgrading to the app that reads the feed. That
install holds everything its old full pulls downloaded, and it has never had a
cursor.

The API deploys when this pull request merges, and the app ships later. In
between, every delete made on another device or by a trainer is recorded as a
tombstone that the upgrading device has never seen. Its first answer is the
only one that can pass those deletes on, because every later answer starts
from a cursor after them. With `deleted: []` it could only have inferred them
from absence, and absence is the inference this part exists to remove.

So without a cursor, `deleted` is every tombstone the caller has. A fresh
install receives deletes for rows it doesn't hold, and deleting a row that
isn't there costs nothing. The alternative was to have the client send an
epoch `since` on its first run. That puts a rule on every client for a case
the server can cover by itself, and a client that forgot the rule would fail
silently. `WithoutACursorItReturnsEverythingTheCallerHasAndEveryDelete` pins
this behaviour.

### Why the existing DTOs

Every list in the answer comes from the service behind the matching list
endpoint, asked with a filter (`ChangedSince`, `SyncChanges.cs`). There is no
second query and no second mapper, and that is the design, not a shortcut:

- The device already parses these shapes: its pull reads exactly these lists
  today. The client half changes where they come from, not how they're read.
- The feed can't drift from the list endpoints. A field added to a DTO reaches
  both, and so does a fold, a filter or a bug fix. That is
  `docs/trainer-console-duplicate-rows.md` §5's lesson — use the one definition
  rather than keep a second in step with it — applied to a mapper.
- It keeps the list endpoints honest for the readers that stay on them —
  shipped apps and the Trainer Console — because they are the same code.

### Why the cursor overlaps

The cursor is the server's clock when the answer began, taken before the first
query, minus two minutes. The subtraction is for a race that nothing else
covers. A save stamps `UpdatedAt` when it starts, and its rows become visible
when it commits; between the two, a feed can run:

| Time | A client's save (one set logged) | A feed for another device |
|---|---|---|
| 12:00:00.000 | stamps the session 12:00:00.000 | |
| 12:00:00.050 | | cursor taken; the queries don't see the uncommitted session |
| 12:00:00.200 | commits | |
| next pull | | `since` = the cursor. *Without the overlap* it is 12:00:00.050, the session's stamp is earlier, and the set is never sent. *With it*, `since` is 11:58:00.050 and it is. |

Cloud Run can run more than one instance, and their clocks are close but not
identical, which is the same race with the stamp taken on one clock and the
cursor on another. Two minutes is far wider than either needs; the price is
that whatever changed in the last two minutes is sent twice, and applying a row
twice is harmless by construction. The cursor is the server's clock and never
the device's, because a phone's clock is whatever its owner set it to.
`ARowStampedJustBeforeTheLastAnswerArrivesWithTheNextOne` pins the overlap.
The row's stamp in that test is read from the clock *before* the answer began,
one second earlier. The first version took the stamp from the cursor the
answer returned (`cursor + 1 minute`). A stamp derived from the cursor always
lands after the cursor, whatever the overlap is, so that test still passed with
the overlap set to zero. It now fails that way. A test that computes its input
from the output of the code under test is often checking the code against
itself.

### No paging

An answer without `since` is the same data today's full pull downloads over ten
requests, and every later answer is smaller. Paging would need a stable order
across requests and a cursor that points inside one, for a volume nobody has
yet shown to be a problem.

### Not a snapshot

The lists are read one after another, not in one transaction. A write that
commits between two of the reads can leave the answer referring to a row it
doesn't include — a session whose new workout was created just after the
workouts were read. The row is not lost: it was stamped after the cursor was
taken, so the next answer carries it. For the same reason one answer can list a
row as changed *and* deleted, when the delete commits between the read of that
list and the read of the tombstones. Applying the deletes after the
aggregates, as §35 asks of the device, makes that case come out right.

---

## 32. An edit that had never worked

The test for a meal template's items (`ATemplateItemBumpsItsTemplate`) failed
the first time it ran, and not on its assertion.
`MealTemplateRepository.UpdateAsync` replaced a template's items by assigning
the navigation, `template.Items = incoming.Items`. The new items already had
their ids, and a row EF discovers through a navigation with its key already set
is taken for a stored one: it was saved as an `UPDATE`, which matched nothing,
and EF threw a concurrency exception. Every `PUT api/MealTemplate/{id}` that
carried items has failed like this since the service was written, and the app
has been sending those PUTs since part one (§4). The items now go through the
`DbSet`, the fix `WorkoutPlanRepository.ReplacePlanWorkoutsAsync` already
carries a comment about.

Nothing had caught it because no test had ever updated a template that had
items; the part-two test for the same PUT saved its batch weight with an empty
list. It is a small instance of this part's subject: a write can fail, or
succeed without saying what it did, and only a test that reads back the state
another reader will see can tell.

---

## 33. What the tests pin (server)

In `FitTracker.Api.Tests/SyncChangeTrackingTests.cs` (27) and
`SyncFeedTests.cs` (10). Each was run against a skeleton — the columns and
the endpoint in place, no stamping, no tombstones, a feed that returned
everything — and failed there, except the ones that describe what a full answer
already did (everything without a cursor, only the caller's rows, retired
entries included, a whole aggregate for a changed child), which are there so
the delta keeps doing it. *ASessionExercisesNote…* was added after the mutation
run below found a rule no test held, and fails with that rule taken out.

| Test | Pins |
|---|---|
| *ACreateStampsTheRoot*, *AnUpdateStampsTheRoot*, *ARepeatedCreateThatAppliesAChangeStampsTheRoot* | §27 |
| *ASetTemplateChange…*, *ALoggedSet…*, *ASessionExercisesNote…*, *AMealFood…*, *APlanLink…*, *ATemplateItemBumpsItsTemplate* | §27: each child reaches its root; §32 |
| *AMealFoodMovedToAnotherMealBumpsBoth* | §27: both ends of a move |
| *AReplaceThatOnlyDeletesBumpsItsRoot*, *ARowAReplaceMovesBumpsTheRootItLeft* | §28: `ReplaceListAsync` |
| *RemovingAnExerciseBumpsTheSessionsWhosePlaceholdersGoWithIt*, *DeletingAPlanBumpsTheSessionsItDetaches*, *DeletingAWorkoutBumpsThePlansThatListedIt*, *DeletingAWorkoutWritesTombstonesForThePlaceholderSessionsItRemoves* | §28: each bulk statement and cascade |
| *ATrainersEditBumpsTheClientsWorkout*, *ATrainersDeleteWritesTheClientsTombstone* | §27: the owner, not the actor |
| *DeletingEachRootWritesItsTombstone*, *RemovingAFoodFromAMeal…*, *DeletingAMealWritesTombstonesForItsFoods*, *DeletingAnAccountLeavesNoTombstonesBehind* | §29 |
| *ACreateOfAnIdTheCallerDeletedIsGone*, *AFoodRemovedFromAMealCannotBeUpsertedBack*, *ADeletedMealIsGoneEvenWhenItsDayHasAnotherMeal*, *SomeoneElsesDeleteDoesNotStopACreate*, *TheRefusalReachesTheAppAs410* | §30 |
| *WithoutACursor…*, *ItReturnsOnlyWhatChangedSinceTheCursor*, *AChildsChangeShipsItsWholeAggregate*, *ItReturnsTheDeletesSinceTheCursor*, *ItReturnsOnlyTheCallersData*, *ARetiredExerciseStillShipsInsideItsWorkout*, *ATrainersEditReachesTheClientsFeedAndNotTheTrainers* | §31 |
| *TheCursorIsWhenTheAnswerBeganLessTwoMinutes*, *ARowStampedJustBeforeTheLastAnswerArrivesWithTheNextOne*, *TheEndpointAnswersForTheCallerAndReadsTheCursorAsAnInstant* | §31: the cursor, and `since` read as an instant whatever its offset |

Twelve more were added after the owner's review, and
*WithoutACursor…* now expects every delete. The first version passed the whole
suite with each of the defects below, which is the reason each of these tests
exists. Every one of them was checked against a mutation that puts the old
behaviour back, and every one failed there:

| Test | Pins | Fails when… |
|---|---|---|
| *WithoutACursorItReturnsEverythingTheCallerHasAndEveryDelete* | §31: deletes on a full answer | a full answer sends `deleted: []` |
| *ABatchCarryingDeletedIdsIsRefusedWholeAndNamesEveryOne*, *ABatchsRefusalNamesEveryId…* | §30: all or nothing, every id | the up-front tombstone query is taken out |
| *ABatchRefusedPartWayAppliesNothing* | §30: one transaction | the batch runs without one |
| *DeletingAWorkoutKeepsASetLoggedAfterItsCheck*, *RemovingAnExerciseKeepsASetLoggedAfterItsCheck* | §28: the delete repeats its guard | the guard is dropped from the delete's predicate |
| *DeletingAWorkoutBumpsAPlanThatListedItJustBefore*, *DeletingAPlanBumpsASessionScheduledUnderItJustBefore*, *AReplaceBumpsTheRootOfARowMovedUnderASentIdJustBefore* | §28: stamp by predicate, just before | the roots come from a list read earlier |
| *DeletingAMealTombstonesAFoodMovedIntoItJustBefore* | §29: the meal is stamped first | the delete doesn't stamp the meal first |
| *AFoodMovedOutOfAMealInTheSaveThatDeletesItGetsNoTombstone* | §29: tombstones for what the save deletes | foods are matched by the meal they're stored under |
| *ABatchOfFoodsWritesItsMealOnce*, *AReplaceWritesItsSessionOnce* | §27: once per transaction | the per-transaction record is switched off |
| *ARowStampedJustBefore…* (rewritten) | §31: the overlap | `Overlap` is zero |

`SyncChangeTrackingTests.cs` now holds 39 tests and `SyncFeedTests.cs` 10.

Then each rule was taken out on its own and the suite run again. Each of these
failed at least one test: every explicit stamp and tombstone in §28's table; each
child in the interceptor's map; the original parent of a move; the cascaded meal
foods; stamping added and changed roots; the tombstone check, and moving it
after a meal's content check; the owner in the tombstone lookup and in the
feed's tombstone query; a session's owner in its tombstone; the overlap; the
filter; tombstones on a full answer. One did not: without the guard that skips
tombstones for an account deleted in the same save, the tombstones are written
and then cascaded away with the account, which the test can't tell apart. The
guard stays, because it keeps account deletion from depending on the order EF
chooses for an insert and a delete in one save.

---

## 34. The rules part three leaves behind (server)

- **`UpdatedAt` is never set by hand.** The interceptor stamps it; a bulk write
  stamps through `SyncChanges.TouchAsync` or `TouchWhereAsync`. A child table
  added under a synced root goes in the interceptor's map (`CollectRoots`), or
  its changes never leave the server. A root is written once per transaction,
  and only its `UpdatedAt` column.
- **A bulk write, or a database cascade, on a synced table says what it did.**
  `TouchAsync`/`TouchWhereAsync` for the roots it changed, `Bury` for the roots
  it deleted, in the same transaction as the write — and a test that backdates
  and checks, because nothing else will notice (§28).
- **A write never acts on a list read before it.** A delete guarded by a read
  repeats the guard in its own predicate and tombstones only what it removed.
  A stamp ahead of a cascade is a predicate issued immediately before that
  statement. A race needs a test that commits in between (`InterleavedCommit`),
  because no single-request test can fail on one (§28).
- **Every root delete, and every meal food delete, leaves a tombstone,** written
  by the save that deletes it — for the rows it deletes, never for the rows it
  expects a cascade to. Tombstones are never pruned.
- **A create resolves a client id through `ClientIds.CreateOrResolveAsync`,**
  which now needs `deletedByCaller` — `ISyncTombstoneRepository.WasDeletedAsync`
  — and refuses a deleted id with 410 before any content check runs. A batch
  asks for all its ids at once and is refused whole, naming every one.
- **An answer without a cursor carries every tombstone.** No cursor means the
  device has never asked, not that it holds nothing.
- **The feed reuses the list endpoints' own services.** A new synced list is a
  list endpoint with a `changedSince` parameter, and a field in the feed is a
  field in that endpoint's DTO.
- **The cursor is the server's, taken before the first query, minus the
  overlap.** Don't shorten the overlap below the time a save can take between
  stamping and committing.

---

## 35. The device's half

The server's half gave the device two facts it never had — which aggregates
changed since a given moment, and which rows were deleted — and one new answer,
410. This half is what the device does with them. Put shortly: the pull stopped
downloading the account and started asking a question, *what changed since I
last asked?*, and it stopped guessing what had been deleted.

| | Before | Now |
|---|---|---|
| What a pull fetches | nine GETs of the account's data, every list in full, plus the built-in exercise catalogue | one `GET api/Sync/changes?since=<cursor>`; the catalogue only when something needs it (§36) |
| How a delete elsewhere is learned | a row missing from its list, guarded against a list that came back empty | the server says so: a tombstone in the answer (§39), or a 410 answering a create (§40) |
| A clean row the server lists | mostly left alone — only a workout, a plan's list and a meal's list were reconciled | takes the server's copy |
| A dirty row the server lists | skipped | skipped, and the cursor stays where it was (§37) |
| When it runs | launch and resume, at most every six hours | launch and resume, at most every two minutes, and in the background task (§42) |

The apply code did not change shape. Each `_pull…` method used to fetch its
list and then apply it; it now takes its list from the answer and applies it
with the same code — `_applyServerWorkout`, `_applyServerScheduledWorkout`,
`_applyServerMeal` and the rest. The feed was built to send exactly the DTOs
those methods already read (§31), so this half changes where the lists come
from, not how they are read. There is one apply path, not a second one for the
feed that would drift from the first.

What did change inside them is that a clean row now takes the server's copy
wherever it used to be insert-only: a custom exercise, a food item, a weight's
value and note, a plan's name, dates and cycle. Under the full pull those were
written once and never again, so an edit made on another device, or by a
trainer, never reached a device that already had the row. With a delta that
gap would have been the whole point of the answer: the answer lists the row
*because* it changed.

Two things deliberately kept their old rule. Settings had no sync status, so
the pull couldn't tell a local edit it hadn't sent from a clean copy; they
only filled in a device that had none, and the push sent them whole. That
one has since been closed: schema 46 gives the row `sync_status` and
`local_rev` like every other synced table, the pull takes the server's copy
over a clean row (theme included) under `untracked`, and keeps a dirty one
for the push. It had cost more than staleness. A first sign-in filled the row
in without the theme, the scheduler woke on that write and PUT the row back,
and the account's `dark` became the device's default `light` everywhere —
`docs/test-phone-findings-2026-10.md` §8. A
weight's *date* is still not overwritten: the push sends a record's local wall-clock
time with no offset and the server stamps it UTC as it stands, so the date it
echoes back is this device's moved by its time-zone offset. Written over a
record logged west of Greenwich, it would move the weigh-in to the day before.
That round trip is its own bug, older than this part, and is listed below.

Two properties of the answer the apply code already had to live with, and now
relies on. A row can arrive twice — the cursor overlaps by two minutes (§31) —
so applying one is idempotent: an insert of a row already held becomes an
update of it. And a row can refer to one that only arrives in the next answer:
a session whose workout isn't here yet is skipped, as it always was. That is
safe only because the two were stamped after the cursor this answer returns,
so the next answer carries both; it is also why the order of the steps — a
row's references before the row — matters for the common case and not for
correctness.

---

## 36. The cursor

`sync_meta` (drift schema 43, `lib/core/database/tables/sync_tables.dart`)
holds one row: the `cursor` of the last answer this device applied whole,
exactly as the server wrote it. The next pull sends it back as `since`
(`ApiClient.getChanges`; Dio encodes it, so an offset's `+` survives).

It lives in the database, not in SharedPreferences beside the pull's
timestamp, because it describes the data and has to go when the data goes.
`clearAllUserData` — sign-out — deletes it in the same `untracked` transaction
that empties the tables. A cursor that outlived its data would tell the next
account's first pull that this device already held everything up to the last
account's position; that pull would fetch nothing, and the new account would
open to an empty app. `clearPerAccountPrefs` removes the pull timestamp for the
same reason, and says so.

### A pull with no cursor

A pull with no cursor sends no `since`, and the server answers with
everything. There are three ways to have no cursor, and they differ in what
the device already holds:

| No cursor because… | The device already holds |
|---|---|
| a fresh install, or a new sign-in | nothing |
| an install upgraded from schema 42 | whatever its last full pull brought down — including rows another device has deleted since |
| the server refused one of this device's DELETEs (§41), or the user pressed "Restore from server" | everything |

The server's half was first written for the first row only: an answer without
`since` listed everything and no deletions, on the reasoning that a device
holding nothing has nothing a deletion could remove. The second row is not
that case. An upgraded install's last full pull ran up to six hours before the
upgrade, and whatever was deleted elsewhere in between is still on it. Before
this part, the next full pull's absence inference would have removed it; that
inference is gone, and the only thing left that can is a tombstone. So the
device treats `deleted` the same in every answer — applied after the
aggregates, with the same protections for history — and a cursorless answer has
to carry every deletion the server has recorded for the account.
*an install upgraded from schema 42 … applies what was deleted meanwhile*
pins the device's side of that.

### When it moves

The cursor is stored only after the whole answer applied: every step ran
without failing, and no row was held back (§37). Anything less, and the next
pull asks for the same changes again. Applying a row twice is harmless by
construction (§31), so asking again costs bandwidth, never correctness.

> **Changed since:** a row held back no longer holds the cursor. With no
> cursor yet and one row that could never be sent, "asking again" was the
> whole account on every app open, 2.4 MB each time, for good. The cursor now
> moves on and the held root is remembered in `sync_refetch`, then read on its
> own once it is clean. A failed step still holds it. See §37's note and
> `docs/mobile-data-usage.md`.

That made one old kindness wrong. `_applyEach` applied each record in its own
savepoint, and a record that failed was logged, skipped and forgotten — "one
record the device can't take costs that record, not the step". Under the full
pull that was true, because the record came back on the next pull and was
tried again. With a cursor, a skipped record would be behind the cursor and
never be sent again. So a record that fails still doesn't stop the rest of its
step, but the step now reports failure once the rest are applied, and the
cursor stays.

### The built-in catalogue

Built-in exercises are the server's catalogue, not the account's data, so
they are not in the feed; linking the device's seeded copies to the server's
ids still goes through `GET api/Exercise/AllExercises` (`_syncSystemExerciseIds`).
The catalogue is several hundred exercises, with descriptions in two
languages. The full pull fetched it every time, which was affordable once
every six hours and is not on every resume. It is now fetched only when
something needs it (`_needsCatalogue`): a pull without a cursor; an answer
whose workout names an exercise this device holds under no id (a built-in the
server added since the last link, in a workout a trainer assigned); or a
workout here using a built-in that isn't linked yet, whose entry waits, unsent,
for the link (§20).

> **Changed since:** "a pull without a cursor" is no longer a reason. It was
> half of what one stuck row cost. The last reason is asked at most once a day
> (`sync_meta.catalogue_fetched_at`), because a seeded built-in whose name the
> server's catalogue lacks stays unlinked, and so "needed", for good. See
> `docs/mobile-data-usage.md`.

---

## 37. A row held back holds the cursor

> **Changed since:** the rule below, that a server version the pull skipped
> must still arrive, stands. The way it was kept, holding the cursor, does
> not. It assumed the held row would be sent soon. A row that could never be
> sent (a meal whose food the API refused) held a cursorless phone at "ask for
> everything" on every app open. The cursor now moves on, and the root is
> remembered in `sync_refetch` in the same transaction. Once this device has
> sent its change, the next pull reads that root on its own
> (`GET api/<type>/{id}`, the same shape as the feed) and applies it like an
> answer's. Only aggregates with children another device can add are
> remembered: meal, workout, plan, session and meal template. A weight, a
> food or a custom exercise is sent whole, so the server ends up holding this
> device's copy. See `docs/mobile-data-usage.md` §5.

The pull has always skipped the server's copy of a row this device holds an
unsent change to: the change is the push's to send, and overwriting it would
lose it. Skipping is still the rule. What changed is an assumption that used to
come with it for free, and is now false:

> The push will send this device's copy, the server will stamp it, and the next
> answer will bring the result back.

§27 is why not. The server stamps a root only when a value actually changes,
so a push that writes back what the server already holds leaves no trace in
the feed. That is not exotic:

| Time | This phone | Server | Tablet |
|---|---|---|---|
| t0 | lunch: oats, clean | lunch: oats | |
| t1 | | lunch: oats, banana — stamped | adds a banana |
| t2 | logs a yoghurt in lunch by mistake and takes it out again: lunch is marked changed, and its list is what it was | | |
| t3 | pull: lunch is in the answer, and changed here too → skipped | | |
| t4 | push: the yoghurt's DELETE (404), lunch's fields and its oats — all already there, so nothing is stamped | lunch: oats, banana | |
| t5 | *had t3 stored its cursor:* the next answer starts after t1 and doesn't list lunch. The banana never arrives. | | |

Holding the cursor at t3 means t5 asks from before t1 again, finds lunch clean,
and takes the banana. `_holdBack` counts every such skip, and `pullAll` stores
the answer's cursor only when the count is zero.

A skip counts wherever the pull makes one, at every level of an aggregate: a
root; a workout's exercise entry, or an entry's set templates; a session's own
fields, an exercise's note or its log; a meal, a food item, a weight, a custom
exercise, a plan, a meal template. A retired workout exercise is not dirty and
holds nothing: it is history, kept as it is. A row the pull itself marks
changed — a meal it adopts, a log it re-queues to overwrite stale copies on the
server — is not a skip either: the pull applied the server's copy, and the push
that follows does change the server.

### What it costs

Every answer until the held row is clean repeats what the held one carried.
Usually that is one answer: the push runs straight before every launch and
resume pull, so a row is rarely still dirty when the pull arrives. A row the
push can never send would hold the cursor for good, and the one such row the
pull could meet — a workout that isn't a template, which the push never sends —
is not held back for that reason. A row the server keeps refusing does hold it,
and the answers grow until that is fixed. That trade is deliberate: an answer
that grows costs bandwidth, and a cursor that moves past a row it skipped costs
the row.

### Why nothing caught it

- **The compiler couldn't.** A skip is a `return`. A return with a consequence
  somewhere else — "and now the next answer must carry this again" — looks
  exactly like a return with none.
- **The tests couldn't have, as written.** The fake API answers whatever the
  test put in it, whatever the device pushed. "The push's echo will come back"
  is true in every test that doesn't set out to make it false. The test for it
  (*is left for the push, and the cursor stays until it is clean*) asserts the
  cursor itself, not an outcome that a lenient fake would supply anyway.
- It was found at design time, not in production, only because §27 wrote the
  obligation down before this half was written. That is the argument for a
  server change ending with a list of what it assumes of its client, as the
  server's half of this part did.

---

## 38. Deletions after aggregates

An answer is not a snapshot (§31): its lists are read one after another, so a
row deleted while the answer is being put together can be listed as changed
*and* as deleted. The order the device applies them in decides the outcome:

| Order | What happens to the row | And then |
|---|---|---|
| deletions, then aggregates | deleted, then inserted again from the list | the cursor moves past the tombstone, and nothing will ever say it was deleted again — it is back for good |
| aggregates, then deletions | inserted or updated, then deleted | gone, as it is on the server |

So `pullAll` applies `deleted` last, as its own step (`_applyTombstones`).

Within the deletions, rows go before the rows they hang on: a meal's foods
before meals, sessions before workouts, and so on. A workout is kept when a
session here logged sets against it (§39), and that question has to see the
sessions as the server left them. If the same answer deletes a session and then
its workout, deciding about the workout first would find the session still
there, keep the workout, and create it again on the server — and then delete
the session that was the reason.

Neither order is wrong in any one step: each step is correct on its own. The
failure is in the order two correct steps run in, which is the kind of thing a
test only finds when it builds the one answer that shows it. *is applied after
the answer's aggregates, which can list the same row as changed* is that
answer.

---

## 39. A deletion is a fact now

Every deletion reaches the same method, `_goneElsewhere(entityType, id)`,
whether it came as a tombstone in an answer or as a 410 answering a create
(§40). Each runs under `untracked`: the server already deleted the row, so
recording a DELETE for it would only buy a 404.

| Deleted elsewhere | Here |
|---|---|
| a meal's food | that entry goes; its meal is not marked changed — this is the server's list, not an edit to send back |
| a meal | goes, with its foods — whatever unsent change it holds |
| a session | goes, with its exercises and sets — unless it holds logged work not sent yet: then it takes a fresh id and is created again |
| a plan | goes; the sessions it scheduled stay, detached, as the server's `SET NULL` left them |
| a workout | goes, with its entries, templates, plan links and unlogged sessions — unless a session here logged sets against it: then it and the sessions the server had take fresh ids and are created again |
| a custom exercise | goes — unless a workout here uses it: then kept as it is, taking a fresh id only if it holds an edit not sent yet |
| a food item | goes — unless a meal logged it: then kept the same way |
| a weight | goes |
| a meal template | goes, and nothing is remembered to tell the server |

### Deletion wins over an unsent edit

The old sweep left a row with an unsent change alone, for the push. A
tombstone can't be treated that way, for two reasons. The edit could never
land: a PUT of the row finds nothing (404), and a create of its id is refused
(410), so the row would sit dirty for good, sent on every push, keeping the
sign-out warning up. And a deletion skipped for a dirty row would come back in
the next answer, find the row still dirty, and be skipped again — so the cursor
could never move past it. A tombstone always resolves the row, one way or the
other; it never holds the cursor. §30 already made the same call on the
server: a food added offline to a meal another device deleted is lost with the
meal, because the alternative is the addition bringing the meal back.

### Unless history hangs on it — two kinds

The exceptions are the history protections the old sweep had, now applied to a
fact instead of a guess. They come in two kinds, and they are handled
differently on purpose.

**History that needs the row on the server.** A set can only be sent under a
session the server holds, and a session under a workout. A workout the server
deleted can't have had logged sets there — it refuses that delete with 409 — so
if sessions here logged sets against it, those sets are this device's and have
not been sent. Kept under the old id, they never could be: the id is refused
for good. So the workout takes a fresh id and goes `pending`
(`_recreateWorkout`), and so does each session of it the server had
(`_recreateSession`); their exercise entries, set templates, session exercises
and sets keep their ids — the server keeps no tombstone for those — and go
`pending`, so they are created again under the new rows. Sessions nothing was
logged in were deleted on the server with the workout, and go here too. A
session deleted on its own is kept only for logged work not sent yet: sets the
server already had don't keep it, because whoever deleted it did so knowing
what was in it.

**History that only reads the row.** A workout entry refers to its exercise,
and a meal's food to its food item, and on the server both references are
opaque ids with no foreign key behind them (`WorkoutExercise.ExerciseId`,
`MealFoodEntry.FoodItemId`). Nothing there needs the row to exist; this device
needs it to show a name and macros. So it is kept as it is. Creating it again,
as a workout is, would be worse than it looks: every device that kept it would
create its own copy under its own fresh id — the duplicates part two ended.
Only one holding an edit not sent yet takes a fresh id, because that edit needs
somewhere to land.

### What absence inference cost

Removing `_removeDeletedElsewhere` removed one guess, and it is worth listing
what that one guess had been costing, because none of it looked like a cost at
the time:

- **Every pull was a full download.** In a delta every unchanged row is
  absent, so a pull that infers deletes from absence can't be a delta. Hence
  the six-hour throttle, hence data that arrived hours late (§42).
- **It needed a guard for its own failure** — an empty list deletes nothing —
  and the guard was a second guess: "an empty answer is far likelier to be a
  server fault". A list that was short rather than empty, from a filter or a
  cut-off response, had no guard at all.
- **It could only see roots.** A food removed from a meal elsewhere was noticed
  only when this device's copy of the meal was clean; a dirty one sent the food
  back with its next upsert (§18's open window).
- **It left every dirty row alone,** so a row edited here and deleted elsewhere
  was pushed back up — the original "deleted things come back" — and part one
  had to be careful to make that only an update, never a create.

A tombstone has none of these properties, because it isn't read out of
anything. It is a row the server wrote when it deleted something.

---

## 40. A 410 is a tombstone delivered on the push

A device learns of a deletion from whichever of its two conversations with the
server gets there first. Often that is the push: it runs before every launch
and resume pull, and ten seconds after an edit. A device that hasn't pulled
since another device's delete will send a create naming the deleted id, and
the server answers 410 (§30). That answer carries exactly the fact a tombstone
does, so it is handled by exactly the same code: `_create` hands it to
`_goneElsewhere`, and the row is deleted or created again under a fresh id as
the tombstone would have made it. There is no second set of rules for "the
push found out first".

| Where a 410 arrives | What it names | The device |
|---|---|---|
| a create of a root (`_create`) | the row sent | `_goneElsewhere` for the row's type |
| a meal's foods batch (`_upsertMealFoods`) | one entry of the batch | drops that entry, as the tombstone would, and sends the rest again |
| a meal template's create | the template | removes it, remembering nothing to send |

The foods batch is the window part two named and left open (§18, "What it
still can't do"): an edit to a meal on a device that hadn't pulled a food's
removal sent the food back. From the device's side, §30's table ends like this:
the tablet removes the oats; the phone, not having pulled, adds a banana; its
upsert names the oats; the server answers 410 for them; the phone drops its
oats and sends the banana again. *a food removed from a meal on one device is
not put back by an edit to the meal on another device that has not pulled
yet* is that sequence.

One path no longer waits to be told. `_syncDeleteWorkout` sends a workout's
DELETE, the server accepts it, and then the local delete refuses because a set
was logged against the workout in the moment between — an active workout open
on it. It used to create the workout again "under the ids it already has — the
server deleted those rows, so a create under them makes them afresh". The
server now keeps a tombstone for that workout and every placeholder session its
delete removed, so that create would be answered 410. It goes straight to
`_recreateWorkout`.

A PUT is not a create and doesn't go through `ClientIds`, so an update of a
deleted row answers 404, not 410. That is left to the tombstone: the row stays
dirty until the pull brings the deletion, which is now at most one resume away.

---

## 41. A DELETE the server refuses

Part one's `_pushDeletions` dropped a DELETE the server refused — 409 for a
workout that sessions elsewhere logged sets against, 403 for one a trainer
assigned — on the grounds that "the next pull brings the row back, which is the
server's answer". The device had already deleted the row; the full pull would
list it again and restore it.

A delta doesn't. The refused row hasn't changed on the server, so no answer
after the cursor lists it, and the device would be missing a row the server
kept for good. So a refused DELETE now drops the cursor, and the next pull asks
for everything, as the full pull always did. It is rare, and it costs exactly
what every pull used to.

The general shape is worth naming. The full pull was a safety net nobody had
written down: anything the device got wrong about which rows exist was put
right within six hours, by accident. Every comment that said "the next pull
brings it back" was relying on it. Removing the full pull meant reading every
such comment again and asking whether the delta still brings it back — this
was the one where it didn't.

---

## 42. When the pull runs

The pull runs on launch and on resume, at most every two minutes
(`_runInitialSync`, `main.dart`), and in the background task after its push.
Settings' "Restore from server" asks for everything, whatever the cursor says
(`pullAll(everything: true)`): it is what someone presses when this device's
copy looks wrong. Every pull still goes through the in-flight join, the lease
and `SyncBusyException` (§8).

The six-hour throttle could go because the reason for it went. It existed
because a pull downloaded the whole account, every list, plus the catalogue;
run on every resume, that is megabytes for a long-time user on every glance at
the phone. It cost more than bandwidth: a trainer's edit to a client's
workout, or a session logged on the client's tablet, reached the phone up to
six hours late. A delta answer is the size of what changed — on most resumes,
nearly nothing — so the pull can run whenever the app comes to the front. The
two-minute interval is not a throttle on data; it only stops a burst of
resumes — a permission dialog, a glance at the notification shade — from
pulling once each. It keeps the old key, `last_pull_timestamp`, which
sign-out clears, so a new account's first launch never waits for it.

The background task pulls too. That used to be unthinkable for the same
reason: a background task that downloads the account daily is a background
task the OS kills. Now it asks for a day's changes, so a trainer's edits are
often already on the phone when it is next opened.

---

## 43. What the tests pin (device)

In `test/sync/changes_feed_test.dart` (15 tests). Each was run with the one
rule it pins taken out, and failed there — the code had no cursor, feed or
tombstone to run them against before.

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *the pull asks for everything the first time, and after that only for what changed since the last answer* | §36; §35: a clean row takes the server's copy; a row absent from an answer is not deleted | the cursor never stored; food items insert-only again |
| *… asks for everything when the user restores from the server* | §42 | `everything` ignored |
| *… no longer asks for the list endpoints* | §35, §36: after the first, a pull fetches only the feed | a list GET put back; the catalogue fetched on every pull |
| *… fetches the built-in catalogue when an answer names an exercise this device has not linked* | §36 | the catalogue fetched only without a cursor |
| *the built-in catalogue is fetched when a workout here waits on a built-in not linked yet* | §36 | the waiting check removed |
| *a row this device holds an unsent change to is left for the push, and the cursor stays until it is clean* | §37 | the hold ignored |
| *a deletion in the answer removes a clean row with what hangs only on it, and tells the server nothing* | §39 | tombstones not applied |
| *… keeps a workout that a session here logged unsent sets against, and creates it again under a fresh id* | §39 | the workout kept under its old id |
| *… is applied after the answer's aggregates, which can list the same row as changed* | §38 | deletions applied first |
| *a create the server answers 410 deletes the row when nothing hangs on it* | §40; the deletion is `untracked` | the 410 not handled; the deletion tracked |
| *… gives the row a fresh id when history hangs on it, and creates it under that* | §39, §40 | the workout re-created under its old id |
| *a food removed from a meal on one device is not put back by an edit to the meal on another device that has not pulled yet* | §40, closing §18's window | the batch's 410 not handled |
| *a DELETE the server refuses drops the cursor, so the next pull asks for everything and the row comes back* | §41 | the cursor kept |
| *signing out forgets the cursor with the data it describes* | §36 | `clearAllUserData` leaving `sync_meta` |
| *an install upgraded from schema 42 gains the cursor table, and its first pull asks for everything and applies what was deleted meanwhile* | §36: schema 43 on a real upgrade; a cursorless answer's deletions applied | the schema not bumped |

Existing tests changed where they had encoded the list GETs or absence. The
fake API answers `GET api/Sync/changes` from a map a test fills in
(`FakeApiClient.changes`), records each `since`, and refuses a POST naming an
id in `deletedIds` with 410, as the server does; `stubEmptyPull` now stubs the
catalogue and an empty answer. Every test that stubbed a list endpoint for a
pull now puts the same rows in the answer instead — a change of where they come
from, not of what they say. Five in `sync_rework_test.dart` changed in meaning:

- *a pull step that fails* used to fail the workouts step by leaving its GET
  unstubbed; there is no such GET, so it now gives the answer a workout this
  build can't read, and also checks that the cursor stays.
- *a row deleted elsewhere* — *is deleted here, not pushed back to the server*
  and *a session: goes with its exercises and sets* now deliver the deletion as
  a tombstone instead of leaving the row out of a list, and check that nothing
  is sent back; *is not assumed from an empty list* became *is not assumed from
  a row missing from the answer*; and *is kept while it holds an edit this
  device has not sent* became *is deleted even while it holds an edit this
  device has not sent: the edit could never land* — the one assertion that
  turned round, for §39's reason.

---

## 44. The rules part three leaves behind (device)

- **A deletion is known only from the server saying so** — a tombstone in an
  answer, or a 410 answering a create. Never from a row being absent: in a
  delta, every unchanged row is.
- **Both reach `_goneElsewhere`, and nothing else decides.** A new synced type
  gets a case there, with its history rule: history that needs the row on the
  server gets a fresh id and is created again; history that only reads it
  keeps it as it is.
- **Deletions are applied after the answer's aggregates,** and within them
  children before parents.
- **A row the pull skips because it is dirty holds the cursor** (`_holdBack`).
  So does a record that fails to apply, and a step that fails. The cursor is
  stored only when the whole answer applied.
- **A tombstone never holds the cursor.** It always resolves the row.
- **The cursor lives in `sync_meta`, and is cleared with the data** — by
  `clearAllUserData`, and by a refused DELETE, after which the next pull asks
  for everything.
- **A pull without a cursor applies `deleted` like any other answer.** It may
  be an upgraded install that holds rows deleted elsewhere.
- **Anything that relied on "the next pull brings it back" has to be read
  again.** Only an answer after the cursor comes back.
- **A new synced root needs, on the server, `UpdatedAt` and a tombstone on
  delete (§34), and a place in the feed; on the device, an apply method fed
  from the answer, a hold for a dirty copy, and a case in `_goneElsewhere`.**
- **A 410 on a foods batch means the batch applied nothing.** The answer
  names every deleted entry in `ids` (`id` is the first); the device drops all
  of them in one pass and sends the rest again, so a meal that lost several
  foods elsewhere converges in one retry, not one per food.

---

# Part four: live updates

Parts one to three made the data right and the pull cheap. Neither side learned
of a change any sooner, though. The phone pulled when it was opened, and the
Trainer Console read a client's data when the trainer navigated to it. A client
finishing a session at the gym reached the server within seconds (§9), and then
sat there until the trainer happened to click. A trainer editing a client's
programme reached the client's phone the next time it was opened.

Part four has the server say *something changed* to whoever should know, and
each side fetches the change straight away through the paths it already had.
The server says it two ways:

| | To a trainer's console | To a client's phone |
|---|---|---|
| When | anyone changes a client of theirs' data: the client, or a trainer | somebody other than the client changes the client's data |
| How | `ClientDataChanged` on the SignalR socket the console already holds | a data-only FCM message, `sync_requested` |
| Carries | whose data, and which panes it touches | nothing but its type |
| Answered by | refetching those panes through the console's endpoints | a pull (§36) |
| When it is missed | the console refetches on focus and on reconnect | the app pulls when it is next opened |

This part lands in one pull request in two halves, like part three. The
server's half (§45–§49) deploys first; with no console listening, it sends
events to empty groups and pushes a type no shipped app acts on, which costs
nothing. The console's and the app's half follows in the same pull request and
is written up in §50 onwards.

---

## 45. A signal, not the data

### The contract

Both halves were written at once, against this:

- **Where.** The console's existing chat connection, `/hubs/chat` (token in
  `?access_token=`, as for chat). After every connect and every reconnect the
  console invokes `JoinTrainerGroup()`, a hub method with no arguments. It puts
  the calling connection in the group `trainer:{trainerId}`
  (`ChatHub.TrainerGroup`) if its user holds a trainer licence, and otherwise
  does nothing. Nothing is joined when a connection opens (§46). It returns
  normally when there is nothing more to do: the connection joined, its user
  holds no licence, or its id can't be read. It throws a `HubException` when
  the join failed, and the console calls it again, with backoff (§46). A
  licence, once found, is remembered by the instance, so only a trainer's first
  join there reads it (§46).
- **Conversations, on the same connection.** Not part of this event, but joined
  again at the same moments, and changed by the third review. After every
  connect and reconnect a client joins its chat conversations with
  `JoinConversations(Guid[] otherPartyIds)`, which returns `string[]`: the ids
  it refused, because the caller has no Active relationship with that user on
  either side, each once, in the order asked, as lower-case hyphenated GUIDs.
  An empty array means every one was joined, into the same
  `chat:{trainerId}:{clientId}` group `JoinClientGroup` joins. A refusal is an
  answer and the client stops asking for that id. The call throws a
  `HubException` when the lookup or a group add failed, and the client then
  asks again for the whole batch, and when it is given more than 500 distinct
  ids (`ChatHub.MaxConversationsPerJoin`), and never otherwise. An empty batch
  returns `[]` and asks nothing, and a caller whose id can't be read has every
  id refused.
  `JoinClientGroup` is unchanged, for the apps already shipped (§46).
- **What.** One hub event, `ClientDataChanged`, with one argument. On the wire
  (SignalR's JSON protocol, which camel-cases):

  ```json
  { "type": 1, "target": "ClientDataChanged",
    "arguments": [ { "clientId": "5b1e7c2a-3f0d-4c1e-9a55-0c2f6d8e4b71", "areas": ["sessions", "workouts"] } ] }
  ```

  `clientId` is the owner of the data, formatted exactly as the console's own
  endpoints format a client's id: a lower-case, hyphenated GUID, the same
  string the roster's `clientId` holds. `areas` is a non-empty subset of
  `workouts`, `sessions`, `nutrition` and `weight`, sorted ordinally, so
  `nutrition` comes before `sessions`, `weight` and `workouts`
  (`DataAreas`, `ClientDataChangedDto`).
- **To whom.** The groups of the trainers with an **Active** relationship to
  that client, and nobody else (§46).
- **The push.** When the person who made the change is not the data's owner, the
  owner's devices get `{ "type": "sync_requested" }` and nothing more, collapsed
  under the key `sync_requested` (§46).
- **When.** Once per request, after it has committed, never inside a
  transaction (§48).
- **Failure.** A send or a push that fails is logged. The request never hears
  of it (§48).

An area is a pane of the console, not a table on the server, because the one
thing the console does with it is decide which panes to fetch again:

| The change is to… (a child's change is its root's, as in §27) | Area |
|---|---|
| an exercise, a workout (its entries and set templates), a plan (its workout links) | `workouts` |
| a scheduled workout (its exercises and logged sets) | `sessions` |
| a meal (its foods), a food item, a meal template (its items) | `nutrition` |
| a weight entry | `weight` |
| settings, which hold the calorie goal | `nutrition` |

Settings were first given no area, on the reasoning that no pane shows them.
One does. The Nutrition pane's calorie ring and Client Detail's intake are
measured against the client's calorie goal, and the goal is a setting. A client
who changed it on their phone pushed it, the push committed, and no event went
out. The trainer went on reading the old goal, and a wrong "kcal remaining",
until the tab next regained focus. Every other change to the same pane arrived
within a second or so, which made this one look like a bug in the console
rather than a gap in a table on the server.

Nothing caught it because the one test that looked at settings asserted the
gap. `EachKindOfDataIsReportedInItsArea` listed `["settings"] = ""`, with a
comment saying no pane showed them. A test written to pin a decision can't tell
you the decision was wrong. It only guarantees the decision is kept. The row
now reads `nutrition`. `EverySyncedRootHasAnArea` walks every `ISyncRoot` in the
assembly and fails for any without an area, so the next root can't be left out
by the same reasoning unless someone deletes a test to do it.

A change to any setting now refetches the Nutrition pane, the theme and the
display name included. That is one read for a change the trainer can't see, and
settings rarely change. Splitting them by field would put knowledge of which
columns each console pane reads into the server's change tracking, which is a
second copy of the console's layout that nothing would keep in step.

### Why the event carries nothing

The obvious event carries the change: the session that was logged, the meal
that was added. The console would apply it and never make a request. This one
says only *whose* data changed and roughly where, and the console answers it by
fetching the affected panes through the endpoints it already uses. That costs a
round trip per event. It buys three things, and the first is the reason.

**Every read of a client's data goes through one door.** Each Trainer Console
endpoint checks, on every call, that the caller has an Active relationship with
the client (`IsActiveTrainerOfAsync`), and CLAUDE.md is explicit that this check
is the security boundary and the app's gate is not. An event carrying data would
be a second way for a client's data to reach a trainer, with its own access
check to keep in step with the first. `docs/trainer-console-duplicate-rows.md`
§5 is about exactly that shape of mistake: two definitions of one thing, each
right on the day it was written, drifting apart. An event with nothing in it
has nothing to protect. The worst a wrongly delivered one could leak is that a
named user's data changed.

**The console keeps one way of building a pane.** Session Review, the nutrition
summary and the roster KPIs are aggregates the server computes. An event that
carried a changed set would have the console recompute them from fragments, and
get them subtly different from what the endpoint returns.

**A missed event costs nothing but time.** This is §48's subject, and it
decides the design as much as the first reason does. An event that carries data
is an update to a copy, and a lost one leaves the copy wrong. Nothing will
correct it until something replaces the whole copy. An event that carries
nothing is a hint that the copy is stale. Every such hint means the same thing,
so a refetch after ten missed hints is as good as receiving all ten.

### Why one hub

The console already holds a `ChatHub` connection for as long as it is open.
`TrainerConsoleHome` owns it so that it survives switching sections. A second
hub would mean a second socket per open console. On Cloud Run an open socket is
an in-flight request, which keeps an instance allocated. That is the one real
running cost of SignalR here, and a second hub would double it for the same
people. The console asks to join a group on that socket, rather than being put
in one when it connects. §46 says why.

---

## 46. Who hears of it

### Only the console joins

The first version joined at connect. `ChatHub.OnConnectedAsync` looked up the
caller's licence and, if there was one, added the connection to
`trainer:{trainerId}`. The argument for it was that the console never had to
remember to ask: an old console build, or one that had just reconnected, was in
the group without doing anything. Review found that it cost more than that
bought, in two ways no test was looking at:

- **Every connection paid for it.** `OnConnectedAsync` runs for every socket the
  hub accepts, and again on every automatic reconnect. That includes every
  trainee's coach-chat connection. Each one ran a licence query, and a trainee
  holds no licence, so nearly every one of those queries was asked to find
  nothing.
- **The wrong socket of the right person joined.** A trainer is also a ForgeForm
  user (CLAUDE.md, "Web support"), and their trainee app opens the same hub for
  their own coach chat. That connection's user held the licence too, so it
  joined, and their phone received every `ClientDataChanged` about every client
  and threw each one away.

`JoinTrainerGroup()` replaces it. It takes no arguments and reads the caller's id
from their token, as every other hub method does. It checks the licence and adds
the calling connection, and only that one. The console calls it after every
connect and every reconnect, because a reconnect is a new connection id and
SignalR forgets a connection's groups along with the old one. Connecting alone
joins nothing and reads nothing (`Connecting_joins_no_group_and_reads_nothing`).

The argument for joining at connect doesn't hold up either. No old console
build needs protecting, because the console that reads these events and the call
that joins the group ship in the same change. And a reconnect was never
something the console could ignore, since it refetches every pane shown when
its socket comes back (§55).

### A join that fails says so

A failure inside `JoinTrainerGroup` was at first logged, and the call returned
normally, as the connect-time join had done. In `OnConnectedAsync` that was
right: an exception there refuses the connection, chat included. In a method the
console calls it was wrong, because a normal return is how the console learns
that it joined. Review traced what followed. The licence query throws on a
transient database error just as the console connects. The hub logs a warning
and returns. The console takes that for a join and never asks again, so it sits
outside `trainer:{id}` for as long as that connection lives, which for a console
left open is hours, and hears no `ClientDataChanged` in that time. The refetch on
focus (§55) still bounds how stale a pane can get once the trainer clicks back
in, but a console the trainer is only watching never regains focus.

Now the way the call ends is the console's instruction:

| `JoinTrainerGroup()`… | when | and the console |
|---|---|---|
| returns normally | the connection joined; its user holds no licence; its id can't be read | stops. Asking again would get the same answer |
| throws `HubException` | the licence read threw, or the group add did | asks again, with backoff |

The exception's message says only that the join failed. What went wrong is
logged on the server. `HubException` is the exception SignalR hands to the
caller with its message intact; any other reaches the client as a generic error,
and its detail would be a database's error text in a browser console. The
exception ends one invocation, not the connection, so chat on the same socket
is untouched whichever way the join ends.

Nothing caught the swallowed failure, because every test of the join asked what
happens when nothing goes wrong. A test of failure has to make the join fail,
and none did. `A_join_whose_licence_read_fails_asks_to_be_retried` now gives the hub a
licence table that throws, and `A_join_whose_group_add_fails_asks_to_be_retried`
a group store that does. Both fail against the version that logged and
returned. The general form: a method a client calls in order to be told
something has to report its failure. Logging and returning is right only where
nobody is waiting for the answer, and a hub method always has someone waiting.

### A refusal is an answer

Chat has joined a SignalR group per conversation since it was built, one
`JoinClientGroup(otherPartyId)` per thread, and part four made the client join
every one of them again after each connect, because a group belongs to a
connection id and a reconnect is a new one (§50). The third review followed one
conversation through that loop: one whose relationship had ended while the
console was open.

`JoinClientGroup` refuses a pair with no Active relationship by throwing
`HubException("Not authorized for this chat.")`. A database error during the
same lookup also reaches the client as an exception. The client has no way to
tell "you may not" from "not right now", so it treats both as a failure and
tries again on its backoff, which settles at once a minute. The conversation
was asked about every minute for as long as the console stayed open, and every
time the server ran the lookup, one or two queries, and threw.

Each side was correct on its own. The server refused what it should refuse,
and the client retried what looked like a failure. The loop lived between
them, in an error channel carrying two meanings, so no test on either side
could see it: no hub test asked what `JoinClientGroup` does with a pair that may
not join, and a client test could only be written against an exception that
said nothing about which meaning it had. The general form: when "no" and "not
now" arrive the same way, a caller that retries "not now" will retry "no"
forever. A refusal has to be an answer.

`JoinClientGroup` is left exactly as it is. Shipped apps call it, SignalR binds
a hub method by its name and its number of arguments
(`docs/chat-attachments.md` §A.4), and those apps already do what they do with
its exception. The new method sits beside it:

```csharp
Task<string[]> JoinConversations(Guid[] otherPartyIds)
```

| `JoinConversations(ids)`… | when | and the client |
|---|---|---|
| returns `[]` | every conversation was joined | stops |
| returns some of the ids | the caller has no Active relationship with those users, on either side; the rest were joined | stops asking for those |
| returns every id, asking nothing | the caller's id can't be read | stops: asking again would read the same token |
| returns `[]` at once, asking nothing | the batch was empty | nothing to do |
| throws `HubException` | the lookup or a group add failed | asks again for the whole batch, with backoff |
| throws `HubException`, asking nothing | more than 500 distinct ids | only a broken or hostile client gets here |

The rest of the contract is in the details:

- **The same groups.** Each allowed conversation joins
  `chat:{trainerId}:{clientId}`, the group `JoinClientGroup` joins and
  `SendMessage` sends to, whichever side of the pair the caller is on. Two
  people who each train the other have two conversations, and `JoinClientGroup`
  has always taken the one where the caller is the trainer, because
  `ResolvePairAsync` asks that side first. The batch takes the same one,
  whatever order the database returns the two rows in.
- **One query.** `ITrainerClientService.ResolvePairsAsync` resolves every pair
  at once, next to `ResolvePairAsync`, through
  `ITrainerClientRepository.GetActivePairsAsync`: Active rows where the caller
  is the trainer and the client is one of the ids, or the caller is the client
  and the trainer is one of the ids. On Postgres that is
  `"TrainerId" = @caller AND "ClientId" = ANY (@ids)` or the mirror of it, and
  both halves have an index, `(TrainerId, Status)` and `ClientId`'s. Twenty
  conversations were twenty calls and up to forty queries, one after another;
  they are one of each.
- **The answer's form.** Refused ids are de-duplicated, in the order they were
  asked, and written the way §45 writes `clientId`, lower-case and hyphenated,
  so the client can compare them with the ids it holds as strings.
- **The cap.** 500 distinct ids. A trainer's conversations are bounded by their
  seats, and the largest tier has 100 (`LicencePlanCatalog`). A licence can be
  comped above its tier by hand, a trainee adds their own trainer, and a client
  may hold a conversation whose relationship ended until its first refusal. 500
  is five times the largest tier. The cap also has to come before a harder
  limit: SignalR refuses a message over 32 KB by closing the connection, not by
  failing the call, and an id is 39 bytes of JSON, so 500 of them are about
  20 KB. `JoinConversations_refuses_a_batch_over_the_cap_before_asking_anything`
  checks the cap stays at least twice the largest tier, because a legitimate
  client over it would get an exception, ask again, and never join anything. A
  tier that outgrows it means raising the cap, and one message holds about 800.

Two other shapes were rejected. A refusal could have kept the exception with a
message the client recognises, but then the wording of an error becomes a
protocol that nothing checks on either side, and the next person to reword it
restores the loop. And the answer could have been a status per id, but there
are only two outcomes, and one is the absence of the other, so the refused
ids are the whole answer.

### What a send waits behind

ASP.NET Core SignalR runs one hub call per connection at a time
(`HubOptions.MaximumParallelInvocationsPerClient`, 1 by default). A call that
arrives while another is running waits for it. §50 took the joins off the
client's chat path: the console reports `connected` at the handshake and sends
without waiting for any join. Review found that the queue had only moved to the
server. A send the console made a moment after reconnecting still arrived
behind `JoinTrainerGroup`'s licence query, and behind every `JoinClientGroup`,
one after another.

Raising the limit would have ended the queue and broken chat. Serial calls are
what keeps one connection's sends in the order they were made. Two sends
running at once can be stored in either order, each stamped when the server got
to it, and in a conversation the order is the meaning
(`docs/chat-architecture.md` §3). So the limit stays, and what a send can queue
behind is made cheap instead:

| Before a send, on a new connection | Before | Now |
|---|---|---|
| `JoinTrainerGroup` | a licence query, on every connect and reconnect | a licence query the first time a trainer joins on an instance, and nothing after that for an hour |
| the conversations | one `JoinClientGroup` each, one or two queries each, one after another | one `JoinConversations`, one query |

So after a connect a send waits, at most, for one batched pair lookup and one
licence read, and the licence read only for a trainer this instance hasn't seen
within the hour.

The licence is remembered in `IMemoryCache`, per instance, keyed by the user's
id, and only once it has been found. A yes can be remembered because nothing
takes a licence away. It is created at registration and nowhere else
(CLAUDE.md, "Trainer licensing"), and a lapsed one is kept, read-only, and
still joins (see the next section). The one way a licence goes is with its
account, and the account's relationships go with it, so a join the cache lets
through in the hour after that is to a group nothing is sent to. The hour bounds the memory
to the trainers whose consoles joined recently, not the freshness. A no is not
remembered. Only the console calls this, and its gate lets only a trainer in,
so a no is rare and saves next to nothing, while remembering it would give
every signed-in user who asks a place in the cache. A read that throws is not
remembered either. The call's contract is unchanged: a normal return means
done, and a `HubException` means ask again.

Nothing caught the queue, because nothing that runs in a test has one. The
hub's tests call one method on a hub made for that call, and the serial
dispatch belongs to SignalR's connection handling, which no unit test runs.
The cost was latency, not a wrong answer, and at test scale not even that. The
only way to see it was to read how the framework dispatches a call.
`A_trainers_second_join_reads_no_licence` now counts the second join's queries,
and `Only_a_licence_found_is_remembered_and_only_for_its_holder` checks that a
no is read every time and that one trainer's yes doesn't stand in for anyone
else.

### Only an Active relationship, checked when the event is sent

CLAUDE.md's rule for this codebase is to tie SignalR group membership and any
trainer-facing data access to an Active relationship, not to a role.
`trainer:{trainerId}` is joined on a licence, which is a role, whoever the
trainer's clients are. It is the one exception to that rule. CLAUDE.md now
records it next to the rule, with its reason. An exception argued only in a
design document reads as a breach to anyone who reads the rule first, and the
review that found it read it exactly that way.

The reason is that the group grants nothing. It is an address, one per trainer,
that only that trainer's own connections can be in: the id comes from their
token, not from anything they send. What reaches the address is decided per
event. `LiveUpdateNotifier` looks up, when it sends, the trainers whose
relationship with that client is `Active`, and sends to their groups and no
others. A Pending invite, a relationship the client or the trainer has ended,
and a trainer of somebody else get nothing
(`AClientsWriteReachesOnlyTheirActiveTrainer`).

The alternative keeps membership per client: at connect, the trainer's
connection joins `client:{id}` for each Active client, and events go to the
client's group. It is the same query, run at the wrong time. A relationship that
ends while the console is open leaves the connection in the group, still
receiving, until it reconnects. A client who accepts an invite during that time
is not in it until then either. Membership computed at connect is a snapshot of
the relationships at connect, and it goes stale for exactly as long as the
socket lives, which for a console is all day. Checked at send, the first event
after a relationship ends goes nowhere.

The rule is there so that access can't outlive the relationship it was granted
for. A membership check meets that once, when the connection joins. A filter on
every send meets it every time an event is sent, which is strictly more often,
so the exception keeps what the rule protects more tightly than following the
rule would.

Being a trainer is holding a licence (`docs/trainer-licensing.md`), so that is
what `JoinTrainerGroup` checks — not having clients, which would leave a new
trainer's console deaf until the first invite was accepted. A lapsed licence
still joins: a read-only trainer can still read, so they can still be told
something changed.

**Why a group, and not `Clients.User`.** SignalR can address a user directly by
the id its `IUserIdProvider` reads from the connection. The default provider
reads the `NameIdentifier` claim, and a token minted by the OAuth path carries
the user's id as a bare `sub`. The hub already had to learn that once
(`ChatHub.GetUserId`, and `A_token_carrying_only_sub_is_accepted` in the chat
tests). Addressed by user, a trainer who signed in with Google would never have
received an event. The group is joined with the same reading of the id that
every controller uses, which handles both.

That reading had been copied thirteen times, two lines each: into the hub,
eight controllers (one of them three times), `RequireEntitledLicenceFilter` and
the live-update middleware.
One copy had already drifted once, which is the hub bug above. It is now one
extension, `ClaimsPrincipal.TryGetUserId(out Guid id)` in
`ClaimsPrincipalExtensions`. It reads `NameIdentifier`, then `sub`, and parses the
first one it finds as a GUID, exactly as every copy did. A `NameIdentifier` that
isn't a GUID fails rather than falling back to `sub`, which is also what every
copy did (`The_id_is_read_from_NameIdentifier_then_sub_and_must_be_a_guid`).

The sync controllers' one-line `Guid.Parse(…NameIdentifier…)` was a different
parse, and at first it was left alone, on the grounds that changing what those
endpoints answer is not a refactor. Review pointed out what that left. CLAUDE.md
said a caller's id is read only through `TryGetUserId`, and 49 copies of the old
parse in ten controllers said otherwise: Sync, Workout, WorkoutPlan,
ScheduledWorkout, Meal, MealTemplate, FoodItem, Exercise, WeightTracking and
UserSettings. That parse reads `NameIdentifier` alone. A token carrying only a
bare `sub`, the OAuth case the extension exists for, gave it null, and
`Guid.Parse` threw. Every sync endpoint answered 500 while the hub and the
console accepted the same token. The rule written down was not the rule in the
code, and a reader who trusted it would have been wrong about exactly the
endpoints the app syncs through.

They have all moved over. Each action now begins
`if (!User.TryGetUserId(out var userId)) return Unauthorized();`, the form
`AuthController` already used, and the rest of each action is unchanged:

| The token carries | Before | Now |
|---|---|---|
| `NameIdentifier`: every token `AuthService` mints, because the bearer handler maps its `sub` to it | the user | the user |
| a bare `sub` and no `NameIdentifier` | 500 | the user |
| neither | 500 | 401, as every other controller already answered |

Shipped apps send the first kind and see no change.
`ATokenCarryingOnlySubReadsTheFeed` and `ATokenWithoutAUserIdIsUnauthorized` pin
the other two rows on `GET api/Sync/changes`, and both fail against the old
parse.

Nothing noticed the contradiction, because every copy worked for every token
the app sends. A rule that nothing checks only describes the day it was
written. `Nothing_else_in_the_api_reads_a_callers_claims` reads the API's
source, so the next copy fails a test instead of waiting for a review to find
it. What it reads for is two sections down: its first version looked for too
little.

### An id that names nobody

The first version of this section ended by keeping a check. Five controllers
(Workout, WorkoutPlan, ScheduledWorkout, Exercise and WeightTracking) followed
the new first line of every action with a second,
`if (userId == Guid.Empty) return NotFound("User not found");`, 44 of them in
all, on the reasoning that an all-zero id was about something else. The third
review read them beside the thirteen other controllers that read a caller, and
found it was the same thing. An all-zero caller id is a token that names no user, which is the case
`TryGetUserId` exists to answer, and the API answered it three ways:

| Where the all-zero id arrived | What it answered |
|---|---|
| the five controllers with the check | 404 "User not found", a code that says the thing asked for isn't there |
| most reads elsewhere | 200 and an empty list: the data of a user who doesn't exist |
| creates elsewhere | 500, the new row's owner breaking its foreign key to `Users` |

`TryGetUserId` now returns false for it. The 44 checks could no longer be
reached, and are gone. A check on a route's or a body's id is a different
thing, and those are untouched. Every controller now answers 401, as it does
for any other token without a user in it:

| The token carries | Before | Now |
|---|---|---|
| an all-zero id | 404 in five controllers, 200 or 500 elsewhere | 401 |

No token issued to a user carries it, because a user's id is minted with
`Guid.NewGuid` when they register, so nothing a shipped app sends is answered
differently. That is also why nothing caught the disagreement. No test sent
the id, because no real token has it, and the checks looked like care. But a
defensive check copied to 44 call sites is a copy of a rule like any other,
and these copies disagreed with the thirteen controllers that had none for as
long as both existed. `An_all_zero_id_names_nobody` pins the extension, reading the
id from `NameIdentifier` and from `sub`.
`A_controller_answers_an_all_zero_id_401_without_reading_anything` plays it
against `WorkoutController`, one of the five, which answers 401 before any
query. Both fail with the refusal taken out of the extension. No existing test
pinned the old 404.

### What counts as reading a caller's claims

`Nothing_else_in_the_api_reads_a_callers_claims` first failed only for the
text `FindFirst`. Review pointed out how much that left open. `User.Claims`,
`User.Identity.Name`, `HasClaim`, SignalR's `Context.UserIdentifier`, ASP.NET
Identity's `UserManager.GetUserId(User)` or a bare `"sub"` compared by hand
would each have been a new copy of the parse, and each passed it. Of the twelve
reads later inserted into a controller or the hub to check the new version,
the old one caught two, `FindFirst` and `FindFirstValue`.

The rule is now a table in the test, `ClaimReads`, and the test's
documentation says what it means. A line of the API's C# reads a caller's
claims if it:

- calls a principal's or an identity's lookups: `FindFirst`,
  `FindFirstValue`, `FindAll` or `HasClaim`;
- touches the `.Claims` of a principal, an identity or a token (the namespace,
  `System.Security.Claims`, is not a read);
- reads `Identity.Name`, which the framework fills from a claim;
- uses SignalR's own reading of the id, `UserIdentifier`, or implements the
  `IUserIdProvider` behind it;
- calls or declares a `GetUserId` that is handed something:
  `UserManager.GetUserId(principal)`, `IUserIdProvider.GetUserId(connection)`,
  or a helper given a principal to read;
- names the id's claim type (`ClaimTypes.NameIdentifier`,
  `JwtRegisteredClaimNames.Sub` or `.NameId`, `"sub"`, `"nameid"`) anywhere but
  as the type of a `new Claim(…)`.

Only `ClaimsPrincipalExtensions` may. Two boundaries needed deciding. The first
is issuing against reading. `AuthService` names `JwtRegisteredClaimNames.Sub`
when it mints a token, and a rule against the name alone would forbid the one
place a token is made. Making a claim issues it, so the claim type is allowed
as the type of a `new Claim(…)` and nowhere else. The second is the
parameterless `GetUserId()` that seven controllers and the hub keep, a
one-line wrapper over `TryGetUserId`. It has nothing to read but the caller,
and any way it could read the caller other than through the extension is one
of the lines above, so it is allowed. A `GetUserId` that is handed something to
read is not. A line that is only a comment is skipped, so a comment can name
any of these. The match is on text, not syntax, so `List<T>.FindAll` is
caught as well, and the answer there is `Where`. A failure names each file,
line and kind of read.

A scan like this has a blind spot of its own. On a clean tree it passes
whether it is looking or not, so a pattern that stopped matching would never be
noticed: it is §49's "nothing could have happened" again. Two theories keep the
rule itself honest. `The_rule_catches_each_way_of_reading` holds one line per
kind of read, and each must be caught by exactly one pattern.
`The_rule_lets_issuing_and_the_one_reading_through` holds lines that must pass:
minting a claim, the namespace, the extension's own call, the wrappers, and
comments. Each of the twelve inserted reads fails the scan of the real tree.

### The push goes only to someone else's change

A client who logs a meal on their phone already has the meal on that phone.
Pushing `sync_requested` to every device they own after every write would wake
the phone that just wrote, to pull what it just pushed. The server can't tell
which of the owner's devices made the request, so it can't leave that one out.
The push is therefore for the case the owner could not otherwise learn of: a
change somebody else made. In practice that is a trainer, and the actor is the
signed-in caller, read by the same `TryGetUserId` the controllers use, `sub`
included. A client's second device learns of the client's own edit on its next
pull, as it always has. A request with no signed-in caller asks for no pull.
Nobody made it, so it isn't somebody else's change.

The trainer who made the change still gets the event on their own console,
because they are the client's Active trainer like any other. That is
deliberate: the console refetches what it just wrote, which costs one read, and
any second console the trainer has open is brought up to date by it.

### Data-only, collapsed, and not urgent

The message is `{ "type": "sync_requested" }`: no notification block and no
data. The app pulls through endpoints that check who is asking. It shows
nothing, so there is nothing to render, and data in the payload would be
another way round the endpoints (§45).

It is **collapsed**, with Android's `collapse_key` and iOS's `apns-collapse-id`
both set to `sync_requested` (`FirebasePushSender.ToMulticast`). A trainer
saving a workout in the Workout Builder makes a burst of requests, and each
one that changes the client's data queues a push. While a phone is offline or
dozing, FCM keeps only the latest message under one key, so the phone wakes
to one message, not twenty. Chat messages are not collapsed. Each one is its
own content, and the key is null for them.

It is sent at **normal priority**, where chat is sent at high. This is the one
property of the message the contract didn't fix, and it protects chat. FCM
starts delivering an app's high-priority messages at normal priority once it
sees that they don't lead to a visible notification, and a `sync_requested`
never does. Sent at high priority,
it would teach Android that this app's high-priority messages are noise, and
the messages that would then arrive late are chat's. Normal priority costs
nothing here. The app acts on the message only while it is open, and a device
in use receives a normal-priority message at once.

iOS has never been built (`docs/push-notifications.md`). The collapse header is
set anyway, so the server's half of the contract holds for both platforms. What
else a data-only message needs to reach an iOS app, `content-available` among
it, belongs to setting iOS up.

---

## 47. Whose data a write changed

The server already knew which aggregates each write changed. Part three's
interceptor stamps every root a save touches, and §27 recorded that it stamps
the owner's row, not the actor's, "because part four will hang the trainer's
live notifications off exactly this". So recording what changed is not a second
analysis of each write. It is the same one, written down.

Each request has one `ChangedDataLog` (`FitTracker.Api/Data/ChangedDataLog.cs`),
registered per scope and given to the request's `AppDbContext` through its
constructor. The same instance is what the middleware later reads. A context
built without one records nothing: a test's, or the one the notifier itself
queries through.

### Through the change tracker

`SyncChangeInterceptor` records, for every save, the same three things it stamps
and buries (§27, §29). Each is recorded as `ChangedData(Owner, Area)`, with the
owner already found:

| What the save does | Whose change it records |
|---|---|
| adds or changes a root with an owner column | the owner, read off the row |
| adds or changes a session | its workout's owner: from the tracker if it holds the workout, otherwise read with the save's other workouts; a session the tracker doesn't hold is read with its workout's owner, in one query |
| adds, changes or removes a child | its root's owner (the root the interceptor stamps): from the tracker if it holds the root, otherwise read once per kind of root for the whole save |
| deletes a root, or a meal food | the tombstone's owner, in the area of its type |

### Owners are found when the write happens

The first version didn't find them there. A root reached through a child was
recorded by its id, and `LiveUpdateNotifier.OwnersOf` looked its owner up after
the request, one query per kind of root. The reasoning was that a query in the
save runs inside the write's transaction, to find out something nobody needs
until after the commit. Review showed what that saving cost.

**A third switch to keep in step, and the one that failed in the worst place.**
`DataAreas.Of` gave a root its area, `DataAreas.OfTombstone` gave a deleted row
its area, and `OwnersOf` gave a root its owner. They were three type switches,
each correct on its own, kept in step by hand. The first two answer null for a
type they don't know, because they run inside a save and a missing area must
never cost a write. `OwnersOf` threw instead, and it threw in the notifier, while
the request's changes were being grouped by owner, before anything had been sent.
The dispatcher caught the exception, logged it and gave up on the request. So a
root added to `DataAreas.Of` and not to `OwnersOf` would have cost more than its
own event. It would have cost every event and every push the request made, for
every owner, including owners already known from rows that named them. No test
could fail, because every root that reached `OwnersOf` at the time had an entry.
The hazard was real only for the next root, which is the one nobody tests.

**A second round of queries after every write.** The notifier ran one owner
query per kind of root the request had reached by id, one after another, and
only then asked for trainers. A trainee's sets batch, which reaches its session
only through the sets, cost two queries after the request, the first of them to
learn an owner the request had already checked.

Now the interceptor finds each owner as the save is written. `ChangedData` holds
an owner and an area and nothing else, so it can't say "owner unknown", and the
notifier has nothing to look up. A root the tracker holds costs nothing, and
a write that checked ownership by loading the root holds it. A root the tracker
doesn't hold costs one query per kind of root. That is the query `OwnersAsync`
already ran for tombstones, and for a sets batch it is the same query the
notifier used to run, moved into the save. A root that isn't found is left out
on its own, and no other owner's record depends on it. `TouchAsync`, the one
bulk helper that recorded by id, now takes its owner the way `TouchWhereAsync`
does (below).

`EveryOwnerIsKnownByTheTimeTheRequestEnds` plays four writes that each reach
their owner only through a root the tracker doesn't hold: a set template, a
logged set, a meal food and a plan link. Then it counts what the notifier asks
the database. It was five queries. It is one.

The switches collapsed as well. `OwnersOf` is gone. `DataAreas` is now one table
instead of two switches: each row names a synced type, the tombstone type its
deletes are buried under, and its area, and `Of` and `OfTombstone` both look it
up. A new root is one row, so it can no longer be given an area for its changes
and forgotten for its deletes. Two things are still kept by hand, because each
does a different job per type. `CollectRoots` says which root each child
belongs to. The tombstone switch in `BuryAsync` reads each type's owner, which
for a session or a meal food is someone else's column.

### One read per table, per save

Finding owners in the save moved their reads into the write. That was the
point, and it has a cost the first version didn't count carefully enough. The
interceptor runs in `SavingChanges`, before EF sends any of the save's
statements. A save outside an explicit transaction runs these reads on their
own, before EF opens the transaction it wraps the save in, and they hold
nothing. A save inside a caller's transaction, which is every batch and every
replace, runs them inside it. On Postgres a plain `SELECT` takes no row locks
and blocks no writer. What it does cost is a round trip, and the caller's
transaction stays open that much longer, holding whatever locks its earlier
saves took.

Review found the reads were also repeated. Two parts of the interceptor want
owners, the tombstones and the record, and each asked for its own. A session
has no owner column, so its owner is its workout's, and it was found through a
second read of the workouts table. So a save that reached workouts both
directly, through a changed exercise entry, and through a session read the
workouts table twice. Removing a food from a meal read the meals table twice,
for the same id: once for the food's tombstone and once for the record of the
meal. That is a trainee editing their diary, not a contrived case.

Now `ReadOwnersAsync` is the only place a save reads owners. It gathers every
workout id and every meal id the tombstones and the record will ask about, and
reads each table once. A session the tracker holds adds its workout's id to the
one read of `Workouts`. A session the tracker doesn't hold is still read on its
own, joined to its workout, because until it has been read there is no workout
id to add. Plans and templates are reached only one way, and are read there
too. It all runs before the save's stamps, so inside a caller's transaction no
lock this save takes is held across the reads, and the record that follows
makes no queries at all.

| The save | Reads before | Reads now |
|---|---|---|
| an exercise entry changed, a session it holds changed, a session it doesn't hold gained an entry, no workout held | 3, two of them of `Workouts` | 2: `Workouts` once, and the session joined to its workout |
| a food removed from a meal the tracker doesn't hold | 2, both of `Meals` | 1 |
| a write that loaded the roots it changed to check who owns them, which is most | 0 | 0 |

Nothing noticed the second read, because every test of owners asked whether the
right owner was found, and a second read finds the same owner. A repeated
query is correct code, like the roster's N+1 (`QueryCounter`), and only
counting sees it. `ASaveReadsTheOwnersOfItsWorkoutsInOneQuery` and
`RemovingAFoodReadsItsMealsOwnerOnce` count a save's `SELECT`s by the table
they read from. Both fail against the version that asked twice.

The lookups did not move back out of the save, to the notifier after the
commit. The reasons for finding owners where the write happens, given above,
stand: one place that knows how each root reaches its owner, bulk writes that
say whose data they changed, and nothing for the notifier to look up. What that
costs is now at most one read per table the tracker doesn't cover, plus one for
sessions it doesn't hold, and usually nothing.

### What the change tracker doesn't see

§28 listed the writes the interceptor can't see: `ExecuteDelete`,
`ExecuteUpdate` and the database's cascades. Each already had to stamp by hand,
and each now has to say whose data it changed. Otherwise a trainer clearing a
prescription (a replace with nothing), or a client deleting a plan with
sessions under it, commits, answers 200, and is never told to anyone.

| Call site | What it records, and how |
|---|---|
| `ReplaceListAsync` (sets, set templates) | its list's owner, which the caller now passes (`owner:`), in the area of the list's root: `TouchWhereAsync` records it |
| `WorkoutRepository.DeleteWorkoutAsync`, plans losing a link | the workout's owner, `workouts`: `TouchWhereAsync` |
| the same, placeholder sessions deleted in bulk | the tombstones it writes by hand (`Bury`) are rows of the next save, and are recorded like the save's own |
| `WorkoutRepository.DeleteWorkoutExerciseAsync`, sessions losing placeholder entries | the workout's owner, `sessions`: `TouchAsync` |
| `WorkoutPlanRepository.DeletePlanAsync`, sessions detached by `SET NULL` | the plan's owner, `sessions`: `TouchWhereAsync` |
| `MealRepository.DeleteMealAsync` | the meal's owner, twice over: the stamp, and the meal's tombstone |

`TouchWhereAsync` stamps whatever roots a predicate matches when it runs (§28),
so it can't know their ids, and can't look their owners up. Its caller names the
owner instead, and the parameter is **required**. Every call site already had
the owner at hand: it is the user whose row is being deleted or replaced, and
the roots a predicate stamps there are that user's too. A default of "nobody"
would have compiled everywhere and notified nobody. That is the one part of this
the compiler can hold. A new bulk statement can't be written without saying
whose data it changes, though it can still say the wrong user, which only a test
will notice.

`TouchAsync` is given its roots' ids, so it could look their owners up. It takes
the owner as a required parameter anyway. Its one caller already had the owner,
since it had just checked that the workout was the caller's, and a lookup would
have been a query inside the write's transaction to learn what the caller
already knew.

`TouchWhereAsync` records only when the statement stamped at least one row. A
plan with no sessions under it, deleted, says `workouts` and not `sessions`.

### Why nothing would catch the next one

This is §28's argument again, with a smaller failure attached. A write that
records nobody is invisible to everything but a test that asks for the event:

- the compiler sees an `ExecuteUpdateAsync` returning a count;
- the write's own tests check the rows, and the rows are right;
- the feed is right too, because the stamp is separate from the record;
- the console still shows the change the next time the trainer looks, so even
  a person testing by hand sees it work, just late.

Nothing fails. The console is merely slower than it should be for one kind of
write, and nobody has a reason to suspect which. That is why each bulk path in
the table has its own test in `LiveUpdateTests`, which ends the request and
checks the areas. For the replace that is `AReplaceWithNothingIsStillReported`;
a replace that inserts rows would pass on the inserts alone, the same trap §28
fell into with stamps.

---

## 48. After the commit, once per request

### Held until it commits

A change is recorded when it is written, which is before anyone knows whether it
will commit. The log holds each one with the transaction it was written in, and
counts it only once that transaction has committed:

| Written by… | Counts when… |
|---|---|
| a save outside any transaction | the save succeeds. If EF opened a transaction of its own for it, that has committed by then |
| a save or a statement inside a transaction | that transaction commits. If it rolls back, or is disposed without a commit, never |
| a statement outside any transaction | at once: it committed by itself |
| a save that fails | never. What it recorded is taken back, even inside a transaction that goes on: EF rolls a failed save back to a savepoint, and the transaction continues |

The interceptor follows the save to its end (`SavedChanges`, `SaveChangesFailed`)
and the transaction to its commit (`TransactionCommitted`). It records last,
after the stamps and tombstones, because EF reports a save as failed only from
its statements on. A record made before a stamp that threw would never be taken
back, and the next successful save would commit it.

The foods batch shows why this can't be simpler. It runs in one transaction and
saves once per food, so its first food's save succeeds before its second food
is refused (§30). A log that counted a save as done when the save returned
would announce a meal that the rollback then took back.
`ARolledBackTransactionNotifiesNobodyAndLeavesWhatCommittedBeforeIt` plays that
request after a weight logged on its own. The event names the weight, and not
the meal.

### Why never before

An event sent from inside a transaction can announce a change that a rollback
then takes back, as above. That only costs a wasted refetch. The worse case is
a change that does commit, because the event can still arrive too early:

| Time | A client's phone logs a set | The trainer's console |
|---|---|---|
| t0 | the sets batch writes the set, in its transaction | |
| t1 | (if the event were sent here) | receives `ClientDataChanged` |
| t2 | | refetches Session Review; its read runs on another connection and can't see an uncommitted row |
| t3 | commits | |
| | | shows the session without the set, and has been told everything it will be told |

An event is a promise that a read will now see something new. Sent before the
commit, it breaks the promise for exactly the reader it was sent to. Nothing
retries: the console has done what it was asked, and the change sits unseen
until the tab next regains focus. Nothing tests this by accident either. In a
test, the read and the write share one connection, where the uncommitted row is
visible.

### Why once per request

A transaction commit is not the unit either. A trainer saving a workout in the
Workout Builder makes one request, and that request is a dozen saves, several
in transactions of their own: the workout, each exercise entry, each list of set
templates.
Sent at each commit, it would be a dozen events for one click, each asking the
console to refetch the same pane. The console debounces, but the server has no
reason to make it.

So nothing is sent at a commit. `LiveUpdateMiddleware` runs around every
request. When the request is done it takes what the log holds as committed, and
hands it on once, with the caller. `LiveUpdateNotifier` sends one event per
owner, naming every area the request changed for them
(`ManyChangesInOneRequestAreOneEventPerOwner`). A trainer's request touching two
clients is two events and two pushes, one each.

The middleware takes the log in a `finally`. A request that commits and then
fails, say while writing its answer, still changed the data, and the change is
still reported (`ARequestThatFailsAfterCommittingStillQueuesWhatItCommitted`).

### After the answer, off the request

The notifying itself runs after the request, on a detached task with its own DI
scope (`LiveUpdateDispatcher`). It is chat's pattern (`ChatPushDispatcher`, and
`docs/chat-architecture.md` §18). Waiting would put a relationship query, a
hub send and a round trip to Google in front of every write's answer. Failures are logged there, one send at a time. A hub that throws
doesn't stop the push (`AFailedSendStillAsksForThePull`), a push that throws
doesn't stop the next owner (`AFailedPushStopsNothingElse`), and the request
finished before any of it began.

§18 also warns against exactly this. Cloud Run only guarantees CPU to an
instance while a request is in flight, and work detached from a request that
has answered is throttled. The chat push is safe because it is queued from a
hub, whose socket is itself a request in flight. This is queued from an ordinary
request, and the warning applies. It applies less than it looks:

- **The SignalR event** can only reach connections on this instance (see below).
  An instance holding a console's socket has a request in flight for as long as
  the console is open, so it keeps its CPU. An instance holding none has nobody
  to send to. Throttling can only delay an event that was going nowhere.
- **The push** goes out when a trainer changes a client's data, and a trainer
  does that from the console, which holds such a socket. On a single instance,
  the usual case at this size, that is this instance.
- **Either one lost** is an update that arrives later, never a wrong one (below).

### The common case returns early

Nearly every write is a user changing their own data: a trainee's phone pushing
its sync, and most trainees have no trainer at all. For a request like that
there is nobody to send an event to and nobody to ask to pull. The notifier
finds that out with the one query it has to make, for the owners' Active
trainers. It makes that query first, and returns as soon as it finds none and
the caller owns everything the request changed
(`AUserWithNoTrainerChangingTheirOwnDataCostsOneQueryAndNothingElse`).

Both halves of the condition matter. Take a trainer's write to a client whose
relationship ended between the commit and the notification. There is no
trainer left to tell, but the client's data changed under them, and their
devices still have to be asked to pull
(`SomebodyElsesChangeStillAsksForThePullWhenNoTrainerIsLeftToTell`).

The review asked for more than that: to return before the detached task and its
scope are created at all. That would need the trainers query answered without a
new scope, and the only context that exists without one is the request's own.
Asking it there, in the middleware, puts a database round trip between the
controller's last write and the end of the response, because the response
isn't finished until the middleware returns. Keeping that round trip off the
request is the reason this section exists. The task and the scope cost a work
item and a few allocations, microseconds next to the round trip they carry. So
they stay, and that query is all the common case does.

### No backplane, and what a missed event costs

Cloud Run may run several instances of the API, and SignalR's groups live in
each instance's memory. An event sent on one instance reaches only the sockets
held on that one. A backplane (Redis, which on Google Cloud is Memorystore)
would fan every event out to every instance. It is also a fixed monthly cost
and a second piece of infrastructure to run, for a deployment that is usually
one instance. Chat has lived with the same limit since it shipped.

So an event can be missed. A write lands on instance B while the trainer's
socket is on instance A; a socket drops and reconnects between a commit and its
event; the detached task is lost when an instance shuts down. Each costs
**freshness, never correctness**, and §45 is why. The console never applies
anything from an event. Everything it shows comes from a read of the database,
so the worst a missed event can do is leave a pane showing what was true a
moment ago. To bound how long, the console also refetches when it regains focus
and when its socket reconnects, and the app pulls whenever it is opened. That
refetch is the guarantee. The event makes it sooner.

The same reasoning is why there is no acknowledgement, no retry and no queue of
unsent events. Each would make a hint more reliable, and a hint that is late
costs very little.

---

## 49. What it costs, what the tests pin, and the rules (server)

### Running cost

| What | Cost |
|---|---|
| The SignalR events | Nothing per message: the hub is part of the API, not a paid SignalR service. The real cost of SignalR here is an instance kept allocated while a socket is open, and the console already held that socket for chat. The events add a few hundred bytes to it. A second hub would have doubled the sockets, which is why there isn't one. |
| FCM `sync_requested` | Free: FCM has no per-message charge. It is sent only for a change someone other than the owner made, and collapsed. |
| The database | Per request that committed a change, after the request: one indexed query for the owners' Active trainers (`TrainerClients.ClientId`), and nothing else when there are none and the caller changed only their own data. Inside the save, before its statements and its stamps: at most one owner read per table (workouts, meals, plans, templates) for the roots the tracker doesn't hold, and one for the sessions it doesn't hold. Usually none (§47). A request that commits nothing, which covers every read, costs nothing but an empty log. Opening a connection costs nothing. Only the console asks to join its trainer group, and only a trainer's first join on an instance reads the licence; later joins read nothing for an hour. Joining a connection's conversations again costs one query per connect, whatever their number, and a conversation it may not join is refused once rather than asked about every minute (§46). |
| Not added | A Redis backplane (Memorystore is a fixed monthly cost). The focus and reconnect refetches cover what it would. |

The rework as a whole still lowers the server's load. Parts one to three replaced
nine full-list downloads on every sync with one delta.

### What the tests pin

In `FitTracker.Api.Tests/LiveUpdateTests.cs` (32), `ChatHubTests.cs` (19 more),
`DeviceTokenTests.cs` (4 more), `ClaimsPrincipalExtensionsTests.cs` (4, and two
theories of 17 and 8 cases), `SyncFeedTests.cs` (2 more) and
`TrainerClientServiceTests.cs` (a theory of 2 cases more). Each
test in the first version was written first and run against a
skeleton: the types and signatures in place, nothing recorded, nothing sent,
nothing joined. The ones that describe an absence (no event for a client with no
trainer, no group for a non-trainer) and the ones that pin a shape (the JSON, chat's FCM
mapping, every tombstone type's area) passed there, as they should. Each of
those, like every other, was then checked against a mutation that puts the
failure back:

| Test | Pins | Fails when… |
|---|---|---|
| *AClientsWriteReachesOnlyTheirActiveTrainer* | §46: Active only, and only trainer groups | the status filter is dropped |
| *AClientWithNoActiveTrainerIsNobodysEvent* | §46 | an event is sent with no group to send it to |
| *ATrainersWriteToAClientsDataAsksTheClientsDevicesToPull*, *ATrainersDeleteOfAClientsWorkoutReachesTheClient*, *ATrainersRequestTouchingTwoClientsIsOneEventAndOnePullEach* | §46: the owner's devices, when somebody else changed the data | nothing is pushed; the push goes to the actor |
| *AUsersWriteToTheirOwnDataAsksForNoPull*, *ARequestWithNoSignedInUserAsksForNoPull* | §46: only somebody else's change | every change is pushed; a request with no caller counts as somebody else |
| *EachKindOfDataIsReportedInItsArea*, *AChildsChangeIsReportedInItsRootsArea*, *EveryTombstoneTypeHasAnArea* | §45: the areas, settings in `nutrition`; §47: a root's own change, a child's through its root, a delete through its tombstone | a root is moved to another area, or settings lose theirs; a tombstone type has none; a changed root isn't recorded; a root reached through a child isn't, or its owner isn't found |
| *EverySyncedRootHasAnArea* | §45: every `ISyncRoot` has a row in `DataAreas` | a root's row is missing |
| *EveryOwnerIsKnownByTheTimeTheRequestEnds* | §47: owners found in the write; the notifier's one query | an owner is looked up after the request; a session the tracker doesn't hold isn't found |
| *ASaveReadsTheOwnersOfItsWorkoutsInOneQuery*, *RemovingAFoodReadsItsMealsOwnerOnce* | §47: each table read for owners at most once per save | the tombstones and the record each read their own; a session's workout is read apart from the save's other workouts |
| *AUserWithNoTrainerChangingTheirOwnDataCostsOneQueryAndNothingElse* | §48: the early return | the notifier asks anything more |
| *SomebodyElsesChangeStillAsksForThePullWhenNoTrainerIsLeftToTell* | §48: the early return needs both halves | the return ignores who made the change |
| *ManyChangesInOneRequestAreOneEventPerOwner* | §48: once per request, naming every area, in order | an event goes per change; the areas aren't ordered |
| *ARolledBackTransactionNotifiesNobodyAndLeavesWhatCommittedBeforeIt* | §48 | a save counts once it returns, whatever its transaction then does |
| *AFailedSaveIsNotReportedByTheSaveAfterIt*, *AFailedSaveInsideATransactionIsNotReportedWhenTheTransactionCommits* | §48: a failed save takes back what it recorded, and only that | nothing is taken back; where the save began isn't marked |
| *AReplaceWithNothingIsStillReported*, *DeletingAPlanReportsTheSessionsItDetaches* | §47: `TouchWhereAsync` | it records nothing |
| *RemovingAnExerciseReportsTheSessionsWhosePlaceholdersGo* | §47: `TouchAsync` | it records nothing |
| *DeletingAWorkoutReportsThePlaceholderSessionsItRemoves* | §47: `Bury` | tombstones written by hand aren't recorded |
| the five above, *AChildsChange…* and *ManyChanges…* | §48: a transaction's changes count at its commit | the commit is ignored |
| *AFailedSendStillAsksForThePull*, *AFailedPushStopsNothingElse* | §48: each send on its own | a failed send or push isn't caught |
| *WhatARequestCommittedIsQueuedWhenItEnds*, *ARequestThatFailsAfterCommittingStillQueuesWhatItCommitted*, *ARequestThatCommitsNothingQueuesNothing*, *TheActorIsReadFromAnOAuthTokensSubClaimToo* | §48: the middleware; §46: the actor | the queue isn't in a `finally`; an empty log is queued; the actor is read from `NameIdentifier` only |
| *AContextBuiltByDependencyInjectionRecordsIntoTheRequestsLog* | §47: the request's context records into the request's log | the context ignores the log it is given |
| *TheEventReachesTheConsoleAsCamelCaseJson* | §45: the wire format the console reads | the payload gains a field |
| *A_trainer_who_asks_joins_their_trainer_group*, *A_non_trainer_who_asks_joins_no_group*, *A_trainer_without_a_licence_who_asks_joins_no_group* | §46: a licence makes a trainer | nothing is joined; the licence isn't checked |
| *Connecting_joins_no_group_and_reads_nothing* | §46: only the console joins | a connection is joined, or anything is read, when it opens |
| *A_join_whose_licence_read_fails_asks_to_be_retried*, *A_join_whose_group_add_fails_asks_to_be_retried* | §46: a failed join throws `HubException`, whose message carries no detail | the failure is logged and the call returns normally; the exception's detail is sent to the caller |
| *A_caller_whose_id_cant_be_read_is_not_asked_to_retry* | §46: a normal return for what asking again can't change | the hub throws for a token it can't read |
| *The_id_is_read_from_NameIdentifier_then_sub_and_must_be_a_guid* | §46: one reading of the caller | `sub` is read first; a bad `NameIdentifier` falls back to `sub` |
| *Nothing_else_in_the_api_reads_a_callers_claims* | §46: that reading is the only one | any file but the extension reads a claim in one of the ways `ClaimReads` lists: each of twelve such reads inserted into a controller or the hub fails it |
| *The_rule_catches_each_way_of_reading*, *The_rule_lets_issuing_and_the_one_reading_through* | §46: the scan's rule itself | a pattern stops matching; minting a claim, the namespace or a wrapper over `TryGetUserId` is flagged |
| *An_all_zero_id_names_nobody*, *A_controller_answers_an_all_zero_id_401_without_reading_anything* | §46: an id that names nobody is 401 everywhere | `TryGetUserId` accepts the all-zero id |
| *JoinConversations_joins_the_allowed_and_names_the_refused* | §46: a refusal is an answer, in §45's form | a refusal throws, as `JoinClientGroup`'s does; the Active filter is dropped; the ids come back upper-case or without hyphens |
| *JoinConversations_asks_one_query_however_many_it_is_given* | §46: one query per batch | the pairs are resolved one at a time |
| *JoinConversations_joins_from_either_side_of_the_pair*, *JoinConversations_joins_the_group_JoinClientGroup_joins*, *ResolvePairsTakesTheSideWhereTheCallerIsTheTrainerWhicheverRowComesFirst* | §46: the groups `JoinClientGroup` joins | either side of the pair is left out of the query; the group name's parties are swapped; the client's side wins, or whichever row comes first |
| *JoinConversations_whose_lookup_fails_asks_for_the_batch_again*, *JoinConversations_whose_group_add_fails_asks_for_the_batch_again* | §46: only a failure throws, and without its detail | the failure escapes unwrapped; its detail is sent to the caller |
| *JoinConversations_takes_each_conversation_once*, *JoinConversations_refuses_a_batch_over_the_cap_before_asking_anything*, *JoinConversations_with_nothing_to_join_asks_nothing*, *JoinConversations_refuses_every_id_for_a_caller_whose_id_cant_be_read* | §46: the batch's rules | duplicates are kept; the cap is missing, off by one, or checked after the query; an empty batch queries; an unreadable caller throws |
| *A_trainers_second_join_reads_no_licence*, *Only_a_licence_found_is_remembered_and_only_for_its_holder* | §46: what a send waits behind | nothing is remembered; a no is remembered; one entry stands for every user |
| *ATokenCarryingOnlySubReadsTheFeed*, *ATokenWithoutAUserIdIsUnauthorized* | §46: the sync controllers read the caller like every other | the old `Guid.Parse(…NameIdentifier…)`, which throws on both |
| *A_sync_request_is_data_only_collapsed_and_not_urgent*, *Fcm_is_given_the_collapse_key_for_both_platforms*, *A_chat_push_to_fcm_is_unchanged* | §46: the push, and chat's untouched | it is sent at high priority, or not collapsed; Android isn't given the key; chat gains an APNs block, or loses high priority |

*A_sync_request_prunes_dead_tokens_like_a_chat_push* shares chat's pruning,
and fails with it.

The tests added in review were run against the code the review was of. Four
failed there, as they should: `EachKindOfDataIsReportedInItsArea` and
`EverySyncedRootHasAnArea` (settings had no area),
`EveryOwnerIsKnownByTheTimeTheRequestEnds` (five queries, not one), and
`Connecting_joins_no_group_and_reads_nothing` (the connection joined). Two pass
there by design. The old notifier also made one query for a trainee with no
trainer, because a weight and a setting name their owner, and it had no early
return to take wrongly. Those two pin the early return against its mutations
instead: a query added before it, and a return that ignores the actor. Every
test in the table was checked against a mutation that puts its failure back.

Two mutations survived the first run, and both taught something.

The first took out the line that makes a failed save take back what it had
recorded. The test for a failed save still passed. It checked that the failed
save sent nothing, and nothing had committed after it, so its leftover record
never had a chance to be counted by anything. The failure the line prevents is
the *next* save committing it. The test now does exactly that: it fails a save,
then logs a weight in the same request, and expects only the weight. A second
test does it inside a transaction, with a record made *before* the failure too,
so that taking back too much fails as well. The general form is the one §31
learned about the cursor: a test of "nothing happens" can pass because nothing
could have happened. It has to give the bug its way out and check it wasn't
taken.

The second took out a guard in the interceptor. It took back the save's records
if the interceptor itself threw before EF ran the save's statements, which EF
doesn't report as a failed save. No test could make it throw there. And on
another look, nothing had been recorded by then either: the records were written
after the stamps. The guard is gone, the records are written last on purpose,
and the comment at that line says why.

The third review's tests were run against the code it was of, where they could
be. `A_trainers_second_join_reads_no_licence`, `An_all_zero_id_names_nobody` and
`A_controller_answers_an_all_zero_id_401_without_reading_anything` failed there,
as they should. `Only_a_licence_found_is_remembered_and_only_for_its_holder`
passed there by design, since the old hub remembered nothing, and pins the
cache against its mutations instead. The `JoinConversations` tests and the
scan's theories had nothing to run against, since neither the method nor the
rule existed, and like every test in the table each was checked against a
mutation that puts its failure back. Two mutations survived the first run.

The first kept whichever of a mutual pair's two rows came back first, and
passed every test that went through the database, because SQLite happens to
return the trainer's side first. A test that goes through a real query can
only see the orders that query produces, and Postgres, reading a bitmap of both
indexes, is free to produce the other.
`ResolvePairsTakesTheSideWhereTheCallerIsTheTrainerWhicheverRowComesFirst` plays
the rows in both orders from a repository written for it.

The second removed the hub's early return for an empty batch, and nothing
failed, because the service returned early for an empty batch too. A guard
written twice can have either copy deleted without a test noticing. The
service's copy went, so the one that remains is the one
`JoinConversations_with_nothing_to_join_asks_nothing` watches.

### The rules part four leaves behind (server)

- **A write to synced data says whose it changed.** Through the change tracker
  that is automatic. A bulk statement stamps through `TouchAsync`, which records
  the roots it stamps, or `TouchWhereAsync`, which takes the owner and records
  them. A row it deletes gets a tombstone through `Bury`, which the next save
  records. A new bulk path gets a test that ends the request and checks the
  areas, because nothing else will notice it doesn't.
- **A new synced root is one row in `DataAreas`' table**: its type, the tombstone
  type its deletes are buried under, and its area. Tests check that every
  `ISyncRoot` and every tombstone type has a row. A new child goes in
  `CollectRoots`, and its root's owner is found there, as the save is written.
- **A change is recorded with its owner.** Find it where the write happens: from
  the row, from the tracker, or from the caller, who has already checked it.
  Never look it up after the request. A change whose owner can't be found is
  left out on its own, and never costs anyone else their event. A save reads
  each table for owners at most once: a new route to a workout's or a meal's
  owner adds its ids to `ReadOwnersAsync`, never a read of its own.
- **Nothing is sent before the commit, and nothing more than once a request.**
  Don't send from a save, an interceptor or a transaction hook. Record, and let
  the middleware hand on what committed. The middleware only sees HTTP requests:
  a hub method or a background job has its own scope and its own log, and one
  that ever writes synced data must hand that log to `ILiveUpdateDispatcher`
  itself. None does today; chat writes nothing synced.
- **The event carries no data.** A pane that needs something new gets it from an
  endpoint that checks the relationship itself.
- **Who hears of a change is decided when it is sent**, against Active
  relationships. A group is an address, never a permission, and membership is
  never computed from relationships at connect. `trainer:{trainerId}` is the one
  group joined on a role, a licence, and CLAUDE.md records it as the exception.
- **Only the console joins.** Nothing is joined, and nothing is read, when a
  connection opens. The console calls `JoinTrainerGroup()` after each connect
  and reconnect. A normal return means there is nothing more to do. A join
  that failed throws a `HubException` carrying no detail, and the console asks
  again. A hub method never logs a failure and returns as though it worked,
  because the caller reads the return as the answer. A licence, once found, is
  remembered by the instance for an hour; a no never is.
- **A refusal is an answer, not an exception.** A hub method that can say no
  says it in what it returns, and throws only for a failure worth asking again
  about, because a caller that retries failures will otherwise retry a no for
  ever. `JoinConversations` returns the conversations it refused.
  `JoinClientGroup`, which can only throw, stays as it is for the apps already
  shipped.
- **Chat's calls stay serial, so what they wait behind stays cheap.** SignalR
  runs one call per connection at a time, and that is what keeps a
  connection's sends in the order they were made, so
  `MaximumParallelInvocationsPerClient` is never raised. A call a client makes
  on every connect costs one query however much it is asked, and reads what it
  can remember only once. After a connect a send waits, at most, for one
  batched pair lookup and one licence read.
- **The common case costs one query.** The notifier asks for the owners' Active
  trainers first, and returns when there are none and the caller changed only
  their own data. Nothing may be added in front of that return.
- **A caller's id is read one way**: `ClaimsPrincipal.TryGetUserId`, which also
  refuses an all-zero id, and a controller that can't read it answers 401 and
  checks nothing more about it. A new controller, filter, hub or middleware
  doesn't write its own. `Nothing_else_in_the_api_reads_a_callers_claims` fails
  for any read `ClaimReads` lists, and a claim type is named only to issue a
  claim, in `new Claim(…)`. A new way of reading goes into that table, with a
  line in its theory that it must catch.
- **The push is for somebody else's change.** It carries only its type, is
  collapsed, and is never sent at high priority, since it never shows a
  notification.
- **A failure to notify is logged and goes no further.** Nothing in the request
  waits on a notification.
- **An event is a hint, and may be lost.** Anything the console relies on must
  also arrive by the refetch on focus or reconnect. With no backplane, a lost
  event is normal operation, not a fault.

The device's half follows in §50.

---

# Part four, continued: the device and the console

Part three made the pull cheap enough to run whenever the app comes to the
front. It did not make anyone *know* when to run it. A trainer watching a
client's session in the console saw it only when they next navigated; a
trainee whose trainer had just rewritten tomorrow's workout saw it only when
they next resumed the app. Part four has the server say "something changed",
and each side fetch it straight away.

The server's half (§45–§49) decides when to say it and to whom. This half is
what the two clients do when they hear it:

| | Hears | Does |
|---|---|---|
| **Trainer Console** | `ClientDataChanged {clientId, areas}` on the `ChatHub` socket it already holds | refetches the panes showing that client's changed areas, about a second after a burst ends; the roster and the Dashboard's figures about three seconds after any client's event; everything shown when the tab regains focus or the socket joins the trainer's group |
| **Trainee app** | a data-only, collapsed FCM message `{type: "sync_requested"}` | in the foreground, pulls now, skipping the two-minute interval but not the lease; in the background, nothing |

Neither message carries data, and neither side trusts that it will hear every
one. Those two decisions shape everything below.

---

## 50. An event that says only "go and look"

`ClientDataChanged` names a client and the parts of their data that changed —
`workouts`, `sessions`, `nutrition`, `weight` — and nothing else. The console
turns it into `ClientDataChange` (`domain/models/client_data_change.dart`) and
then reads what it shows again, through the endpoints it already reads it
from. It would have been easy to put the changed rows in the event and save the
round trip. Three things make that the wrong trade.

**The endpoints are where the access checks are.** Every Trainer Console
endpoint re-checks the caller against an Active relationship (CLAUDE.md, "Web
support": the console's gate is a UX guard, not a security boundary). An event
that carried data would be a second way for a client's data to reach a
trainer, decided at the moment the server sent it rather than the moment the
trainer reads it. A relationship ended between the save and the event would
still deliver the save. A refetch asks again, and is refused.

**The endpoints are where the shape is.** Session Review folds duplicate rows,
the nutrition summary folds meals per day and category, and the builder reads
retired exercises differently from live ones — each of those rules lives in
one read path on the server (`docs/trainer-console-duplicate-rows.md`,
`docs/trainer-session-review.md`). A payload built from whatever the save
happened to change would be a second read path, and the two would drift the
way every second read path in this repo has. An event with no data can't
drift from anything.

**It can be missed anyway (§55).** A client that must refetch whenever it
might have missed an event needs the refetch path to be complete on its own.
Once it is, data in the event only duplicates it.

What the event costs is one request per pane per burst, against endpoints
`docs/trainer-console-loading.md` §5 already bounded.

The parse is lenient in one direction only. An area this build doesn't know is
dropped and the others kept, so a server that adds an area doesn't silence an
older console; an event with no client id is dropped whole, since there is
nothing to attribute it to. The hub client (`SignalRHubChatClient`) hands the
event up as JSON rather than parsing it: it is chat's transport, the console
depends on chat and not the other way round, and the meaning of the event is
the console's.

### Only the console's socket asks to hear it

The first version had the server put every licensed trainer's connection in
their group as it opened. A trainer is also a ForgeForm user, and their own
trainee app holds the same kind of socket for coach chat, so it joined too and
received every one of their clients' events only to ignore them. The server
now joins nothing when a connection opens (§46). A connection hears
`ClientDataChanged` only after it calls `JoinTrainerGroup()`, and only the
console's does: `TrainerConsoleHome` builds its `SignalRHubChatClient` with
`joinTrainerGroup: true`, and the trainee app builds its own without.

What makes this easy to get wrong is that a SignalR group belongs to a
*connection id*, not to a user and not to the `HubConnection` object. Every
connect gets a new id, and a new id is in no group:

| Connect | Same `HubConnection`? | New connection id? | Joins again |
|---|---|---|---|
| the first `start()` | — | yes | yes |
| SignalR's own automatic reconnect (`onreconnected`) | yes | yes | yes |
| a fresh start after the connection closed for good (§55) | no | yes | yes |

A join made once, after the first `start()`, passes every test that never
drops the connection. In production it would stop live updates at the first
Wi-Fi blip, with chat still working and nothing on screen to say anything was
missing. So `SignalRHubChatClient` joins after each of the three.

### Every group, not only the new one

The first version of this section applied that rule to the one group it
added. Review found the rule was older than the group. Chat has joined a group
per conversation (`JoinClientGroup`) since it was built: `ChatRepository`
joins each one once, records it in `_watchedThreads`, and skips the join
whenever it is asked again. Nothing ever joined those groups again after a
reconnect. SignalR's own reconnect had been losing them since before part
four — every client's `ReceiveMessage` went to a connection id that no longer
existed — and the fresh start of §55 lost them the same way. Sends recovered,
because a send carries its own answer. Receives never did, for the rest of the
session, so a trainer could reply in a thread whose replies they no longer
saw.

The fix sits where the knowledge is. The transport is the layer that knows a
reconnect is a new id, so `joinGroup` now remembers each conversation it is
asked for (`_conversations`), and every connect joins all of them again,
together with the trainer group. `ChatRepository` keeps its rule, join once,
and the transport makes it true. The trainee app's coach chat joins its one
thread through the same transport, and is fixed by the same change.

The first version of that set held what had been *joined*: a conversation
went in once the connection was up, and came out again if its join failed, on
the reasoning that the caller's own retry would join it. The third review
found that the retry didn't exist, and that the set has to hold what the
client *wants* instead ("What the client wants joined", below).

### Chat doesn't wait for the joins

The first version also joined *before* it said the connection was up, and
`connect()` resolved only after the join. The console refetches when the
socket comes back (§55), and reporting `connected` first would have let that
refetch read while the connection was still outside the group. But putting the
status after the join made every chat call pay for it. `send` and `joinGroup`
wait on `connect()`, and `JoinTrainerGroup` is a round trip plus the server's
licence query. Nothing about sending a message depends on the trainer's group.

So the two needs are now met separately:

- `connect()` resolves, and `connected` is reported, as soon as the handshake
  succeeds. Chat goes ahead.
- The groups are joined after that, and nothing on the chat path awaits them.
- The one reader that does need the join — the console's refetch — waits for
  the join itself. `SignalRHubChatClient.trainerGroupJoined` fires each time
  the trainer group has been joined, and `ConsoleLiveUpdates` refetches on it
  rather than on the status (§55).

That closes the window the old ordering was protecting, and more tightly. A
change committed before the join is in the refetch, and one committed after it
arrives as an event, so nothing can fall between the two.

It took the wait off the client and left it on the server. SignalR runs one
call per connection at a time, so a send that goes ahead at the handshake
still arrives behind whatever join was sent first. The server's half of the
fix is to make those joins cheap rather than to run calls side by side, which
would cost chat its order (§46, "What a send waits behind").

### A join that fails is tried again

`JoinTrainerGroup` used to log a failure on the server and return normally,
so the console couldn't tell "joined" from "not joined". The client logged its
own failures and went on. Either way, one transient database error left the
console out of its group until the socket next happened to reconnect: no live
updates, with chat working and nothing to say so. The server now throws when
it could not add the connection. It returns normally when it did, or when the
caller holds no licence, since then there is nothing to add. A throw means try
again, and a return means done.

The third review found the conversation joins lacked the other half of that
contract: a way to say no. `JoinClientGroup` refused a conversation whose
relationship had ended by throwing, which looked to the client like any other
failure. On the server, `JoinConversations` now answers a refusal with the
conversation's id and throws only when the lookup or a group add failed, so
the client can stop asking about a conversation it may no longer join (§45,
§46).

The client retries on the same backoff as a fresh start (`restartDelayFor`:
five seconds, doubling, capped at a minute), until the join succeeds or the
connection id it was for has gone. A conversation join that fails on a
reconnect is retried the same way. Each connect starts its own round of joins.
A reconnect beginning, a close and a `disconnect()` end the old round
(`_stopJoins`), so a retry is never sent for an id that no longer exists; the
new connection's own round joins it instead.

A join that succeeded only on a retry is reported like any other, on
`trainerGroupJoined`, and the console reads everything again then. After a
reconnect, the first attempt that fails is reported too
(`trainerGroupJoinFailed`), so a join the server keeps failing doesn't also
keep the console on what it read before the drop (§55).

### A refused conversation is not asked again

A conversation join can fail for two reasons that need opposite answers. A
passing failure — a database timeout, an instance restarting — should be
tried again. A refusal — the pair no longer has an Active relationship,
because the client left or the trainer removed them — should not, because
asking again changes nothing. `JoinClientGroup` had one way to say either, a
thrown `HubException`, and the client took every throw as passing. A
relationship ended while the console was open was asked about once a minute,
a query and a server exception each time, for as long as the console stayed
open. The second review recorded it in §59 as a trade-off worth living with,
one cheap query a minute for a case the next reload ends; the third review
disagreed.

The transport now joins through `JoinConversations(ids)`, which answers with
the ids it refused (the server's half is in §45 and §46). A refused id is
taken out of the set of conversations the client wants, logged once, and
never asked about again by that transport. A throw is the passing failure,
and the whole batch is tried again, on the same backoff as the trainer
group, until it succeeds or the connection id it was for has gone. Refused
ids come back in lower case and are compared without case, for the reason
§51 gives. The server caps a batch at 500 ids, and a roster is capped at 100
seats, so the client doesn't split one.

`ChatRepository` still counts a refused conversation as watched. One whose
relationship becomes Active again while the console is open is joined when
the console next opens, not before.

### What the client wants joined

The set of conversations the transport keeps joined (`_conversations`) held,
at first, what had been joined. The third review found two ways it lost one.

**A join during a reconnect was forgotten.** SignalR keeps the same
`HubConnection` while it reconnects, so `joinGroup`'s wait for the
connection returned at once, and the call itself threw: SignalR refuses to
send while it reconnects. The id came out of the set again, and
`ChatRepository.watchConversations`, which catches a failed join so that one
conversation can't fail the whole inbox, forgot it too. The Messages screen
loads the conversation list when it is first shown, so a trainer who opened it
while the connection was coming back had clients whose messages stopped
arriving for the rest of the session, with nothing on screen to say so. The
"caller's own retry" the first version counted on was a reload of the
console.

**Two joins of one conversation could race.** Both added the id, and if
either failed it removed the id, although the other had succeeded. The next
reconnect then left that conversation out.

The set now records what the client *wants* joined, and nothing about the
connection:

| | Adds the id | Removes it |
|---|---|---|
| `joinGroup(id)` | at once, whatever the connection is doing | — |
| `leaveGroup(id)` | — | at once; sends `LeaveClientChat` if this connection id is in the group or joining it |
| a refusal | — | yes, for good |
| a passing failure | — | no; the batch is tried again |
| the connection going | — | no; the next connect joins everything wanted |

What the current connection id has joined, and has in flight, is kept beside
it (`_joined`, `_joining`) and cleared whenever the id goes. A join asked for
while this connect's joins are under way goes out together with any others
asked for in the same turn of the event loop (`_joinBatch`), which is how
`watchConversations`' one call per conversation becomes one
`JoinConversations`. One asked for while the connection is down, or coming
back, is joined by the connect that follows, and when nothing is connecting at
all it starts a connect, as a send would.

`joinGroup` now completes as soon as the id is recorded, so it no longer tells
its caller whether the join worked. Nothing needed to know: the callers'
reaction to a failed join was the bug.

### The joins go out after the sends

§50's first fix took the wait off the chat path on this side of the wire.
`connected` was reported, and sends went ahead, at the handshake, and the
joins were sent at that same moment. But ASP.NET Core SignalR runs one hub
call per connection at a time, in the order the calls arrive, so a message
sent just after a reconnect still queued behind a `JoinClientGroup` per
conversation and the trainer group's licence query.

The server's half is to make the joins cheap (§46, "What a send waits
behind"). The client's half is the order it sends in. A connect's joins now
start only once:

1. a turn of the event loop has passed, so every call that was waiting for
   the connection, and every listener of the status and of `onReconnected`,
   has sent what it had;
2. after a reconnect, the outbox replay has finished. The replay reads the
   outbox before it sends — through a worker in a browser, and on a phone
   from a database a background isolate also writes to — so a turn isn't
   enough. `ChatRepository` hands the replay to the transport
   (`beforeRejoining`) rather than running it on `onReconnected`, and the
   transport awaits it.

Then every wanted conversation goes in one `JoinConversations`, followed by
`JoinTrainerGroup`: chat first, and one call for a roster of thirty rather
than thirty. A message the trainer types after that still queues behind the
two, which is what the server's licence cache is for.

### A join is followed by a read

A group reaches only the connections in it at the moment a message is sent.
Every rule above is about getting back into the group, and none of them could
bring back what was sent to it meanwhile. A console that reconnected after a
minute in a lift had joined every conversation again and showed nothing its
clients had written during that minute: no unread badge, no preview, nothing
in the open thread. The trainee's coach chat was the same. Nor is an outage
the only window. A thread's history is read over REST before its group is
joined, and the conversation list before the joins it asks for, so a message
sent in between reached neither.

The rule, for the conversation groups and the trainer group alike: **a group
join is followed by a read, because anything committed before the join can
only arrive by reading.** A read made after the join and whatever the group
delivers after it cover everything between them. A message committed before
the join is in the read, and one committed after it goes to a connection that
is in the group.

For chat, the transport reports what each `JoinConversations` joined, once it
has answered, on `conversationsJoined`, the first connect's joins included,
and `ChatRepository` catches each of those conversations up (`_catchUp`). The
API has no "messages since": the history endpoint answers "the latest *N*",
oldest first, with *N* capped at 200. So the read has two steps:

1. **The conversation list, once for the batch.** Each row names its
   conversation's last message, so one request says which of the joined
   conversations has anything newer than the device holds. After a reconnect
   that is usually none of them, and a trainer with thirty clients pays one
   request, not thirty.
2. **The history of each that has.** The latest 50, and when that whole page
   is newer than what the device holds, the latest 200, as far back as the
   endpoint goes. A longer gap is read when the thread is next opened, and the
   list's unread count is the server's again the next time the list loads.

What the device holds (`_heldUntil`) moves only with what it reads: the
conversation list's last message, a thread's history, a catch-up. Never with a
live message, nor with the ack of one this device sent. A message missed
before the join is older than anything that arrives after it, the outbox
replay included, since the replay goes out before the joins. If the first live
message moved the mark — and it can reach the device before the join's own
answer does — every message missed before it would be skipped.

What the read finds takes the path a live message takes, `_handleIncoming`:
decrypted, counted unread unless its thread is open, and added to the open
thread. Three things keep that honest.

- **Once each.** A message sent just after the join is both on the group and
  in the read. Every message delivered is remembered by id (`_delivered`) and
  delivered once, whichever way it came first.
- **In the order it was sent.** A missed message can arrive after a newer one
  that came live, so the thread places a message the server has by its time
  rather than at the end, and the list's preview only moves forward
  (`ChatProvider._upsert`, `_applyToConversations`). An older message still
  counts as unread. A message this device has yet to send stays at the end:
  its time is the device's clock, and on a device running behind the server
  it would land above the message it answers.
- **Not counted twice with the list.** The mark is read again when the answer
  arrives, not only when the read starts. A list the Messages screen loaded
  meanwhile already counts those messages, and a thread opened meanwhile has
  shown them.

A read that fails is owed, and tried again on the transport's backoff or by
the next join of that conversation, whichever comes first (`_oweCatchUp`).

For the trainer group, the read is the console's refetch of everything shown,
which now follows every join, the first included (§55).

---

## 51. One refetch per burst

A push from a phone is several requests — the session, then its exercises, then
each exercise's log — and each commits separately, so each is its own event.
Without a debounce a finished set would refetch Session Review five times in a
second, and the last of those five reads is the only one anyone sees.

`ConsoleLiveUpdates` (`presentation/providers/console_live_updates.dart`)
collects events per client and emits one `ClientRefresh` per client a second
after the last event of a burst, and one `RosterRefresh` three seconds after
the last event for any client. The quiet period restarts on every event: a
window that opened on the first event and closed a second later would split a
push that takes two seconds into two refetches.

The two delays are different because the two refreshes are different. A pane
shows one client, and a trainer watching it wants the set they just saw logged;
a second is short enough to feel live and long enough to cover a push. The
roster and the KPIs summarise every client, so every event in the console's
whole roster moves them, and an event for any of twenty clients would otherwise
refetch them twenty times; three seconds folds more of that together, and a
roster figure a few seconds behind is not something anyone watches for.

### A debounce needs a ceiling

A timer that every event restarts waits for quiet. The first version of this
section argued that only one long push — a phone's first sync after a
reinstall — could keep it from ever getting any, and called that starvation
intended. The argument missed what the timer is shared by. There is one pane
timer and one roster timer for the whole console, not one per client, and an
event for *any* client restarts them. A trainer with a dozen clients training
at once sees events less than a second apart for the whole afternoon, since
every set logged is several requests. The pane showing the one client the
trainer is watching never refetched until the entire roster went quiet, and
the roster, on its three-second timer, starved sooner. The events meant to
keep the console fresh were what kept it stale.

Each debounce (`_Debounce`) now has a ceiling as well as a quiet period. It
fires a quiet period after the last event, or `maxWait` after the first event
it hasn't fired for yet, whichever comes first: five seconds for panes
(`paneMaxWait`) and fifteen for the roster and KPIs (`rosterMaxWait`). A burst
still costs one refetch. A stream that never stops costs one every few
seconds, which is what a trainer watching a busy afternoon should get.

A timer per client was the rejected alternative. It fixes the pane, because
another client's events no longer postpone this one's. It doesn't fix the
roster, which summarises every client and so has only one timer to give, and
it leaves the same starvation for a single client whose own push runs long.
The ceiling fixes all three with one rule.

The shape of the mistake outlives this timer: *a trailing debounce waits for
quiet, and quiet is a property of everything that restarts it, not of the one
thing you care about.* Any debounce fed by more than one source needs a
ceiling, or it is a promise to do nothing for as long as the sources are busy.

Client ids are compared without case. Both sides are the server's GUIDs,
which it writes in lower case today; a pane that stopped refreshing because one
serializer changed its mind would fail silently, and the comparison costs
nothing.

---

## 52. A refresh keeps what is shown

A refresh is not a load, and treating it as one fails in three separate ways,
all of which the existing loaders would have produced if they had simply been
called again.

**It flashes the skeleton.** Every `load` in the console set `isLoading`,
cleared the data it was replacing, and let the screen draw its skeleton —
right for switching to another client, whose data must not show under the new
name. For the same client, a second after the trainer watched a set arrive, it
blanks the pane they were reading.

**A failure becomes an error — or worse, empty.** The loaders set `error` on a
failure, and every client-scoped pane renders a full-page `ErrorStateView`
while `ActiveClientProvider.error` is set. A roster refresh that failed once in
the background would have replaced whatever pane the trainer had open with
"could not load clients". `docs/app-chrome-and-insets.md` records the other way
this goes wrong — a `finally` that restores the loading flag and drops the
reason, so a failure reads as "nothing here". Neither is acceptable for a read
nobody asked for.

**An older answer lands on a newer one.** A refresh and a load, or two
refreshes, can be in flight together; whichever answers last used to win,
including the one asked first.

So each loader grew one parameter rather than a second fetch path:
`load(clientId, keepShown: true)` on `NutritionProvider` and
`SessionReviewProvider`, `load(keepShown: true)` on `TrainerConsoleProvider`
and `ClientDetailProvider`, `loadClients(keepShown: true)` on
`ActiveClientProvider`, and `refresh`, which is `load(clientId, keepShown:
true)`, on `WorkoutBuilderProvider` (§53). With it, the loader:

- leaves the data, the selection and the loading flag alone while it reads;
- on success, replaces the data and clears any error — a refresh is also how a
  pane that failed earlier recovers;
- on failure, keeps the data up and sets nothing a screen would turn into an
  error or an empty state. It sets `refreshFailed`, which the pane shows as a
  small notice ("Said, not hidden", below).

It is only a refresh when there is something of that client's on screen to
keep. For another client, or while a load is still in flight, it is an
ordinary load — including clearing what's there. A refresh that arrives during
a load therefore issues a second read and drops the first one's answer, which
costs a request and is the only way to be sure: the first read may have
reached the server before the change was committed. The Workout Builder has a
load that clears nothing, and there "a load" and "clear what's there" had to
be told apart (§53).

### One helper for the order of reads

The first version spelled those rules out in every provider, two different
ways. Five providers carried the same `_request` counter, the same `keepShown
&& !_isLoading` and the same "swallow the failure on a refresh" block. The
Workout Builder carried a different scheme: an `_epoch` that its two loads and
five writes bumped by hand, and a refresh that returned early whenever one of
the builder's own busy flags was set. Review found the builder's scheme wrong
in three ways.

- **Two refreshes weren't ordered.** The builder's refresh read `_epoch` but
  never bumped it, and its busy check didn't count a refresh in flight. Refresh
  A and a later refresh B could read together, and if A's answer arrived last
  it passed the epoch check and put the older plan, days and library back.
  The open day being clean, it also replaced the day with the older copy and
  rebuilt the editor. All it takes is three GETs slower than the one-second
  debounce: a cold Cloud Run instance, a slow link, or a focus refetch landing
  on top of an event.
- **A refresh during a read was dropped.** The busy check included the
  builder's own loads, on the reasoning that whatever the refresh overlapped
  "shows data at least as new". That holds only for a read that started after
  the change committed. Take a `loadDays` the server has answered, a change the
  phone commits next, and its event arriving while the answer is still on its
  way back: the refresh returned, the read applied the answer from before the
  change, and nothing brought the change in until the next event or focus.
- **The next write could forget.** A write that didn't bump `_epoch` let a
  refresh started before it overwrite what it had just written, and no test
  fails when a line is missing.

`PaneReads` (`presentation/providers/pane_reads.dart`) now holds the rules
once, and all six providers read through it:

| Rule | Where it lives |
|---|---|
| Only the latest read asked for is applied | `start()` numbers every read; `settle()` refuses any but the latest |
| A refresh keeps what is shown | `start(keepShown: true, shown: …)` is a refresh only for the client on screen, with no load in flight |
| A refresh during a load supersedes it | the same check: with a load in flight it becomes a load itself, and the older read is no longer the latest |
| A refresh can't undo a write | `write(body)`: a refresh that started before a write and answered after it, or started during one, is dropped and read again once no write is in flight (`onRefreshOwed`) |
| A load a write overlapped knows it | `PaneRead.overlappedWrite`, for a pane whose loads read what its writes change: the pins keep what was written (below), and the builder's days read reads again (`readAgainAfterWrites`, §53) |
| A write the pane has moved on from holds nothing up | `forgetWrites()`, on a client switch: its writes overlap no later read and owe none (§53) |
| A failed refresh is said | `settle(failed: true)` on a refresh sets `refreshFailed`; the next read that succeeds clears it, and so does any load, at once |

A provider's read has this shape:

```dart
final read = _reads.start(keepShown: keepShown, shown: sameClient);
if (read.isLoad) { /* clear what's shown */ notifyListeners(); }
try {
  final value = await fetch();
  if (!read.settle()) return;          // overtaken: drop it
  /* apply value, clear the error */
} catch (_) {
  if (!read.settle(failed: true)) return;
  if (read.isLoad) /* set the error */;
}
notifyListeners();
```

The builder's saves, deletes and creates run through `_reads.write`, by way of
the builder's own `_write` (§53), and the nutrition pins through
`_reads.write` directly. There is no counter left to bump by hand, and a write
that isn't wrapped shows in review as a write that isn't wrapped.

Two decisions in it are not obvious.

**A refresh a write overlapped is read again, not just dropped.** Dropping it
is enough when the write succeeds, because a write that succeeds brings its
own event, and so its own refresh. When the write fails there is no event.
The change the refresh was asked for — say, the client renaming their other
day while the trainer's save was failing — would wait for the next event or
focus. So a dropped refresh is owed, and runs as the last write in flight
settles.

**A load is never overtaken by a write.** Loads are the trainer's own
navigation, to another client or a first visit, and the pane shows a skeleton
rather than a form while one runs. Nothing on screen could have been changed
by a write that the load's answer would then put back.

### Said, not hidden

The first version's refresh kept the data and set nothing when it failed. That
was right for the data and wrong for the trainer. With the API unreachable, the
console went on showing figures that got older by the minute, and nothing said
so. It was exactly the silent failure CLAUDE.md's "States every screen must
handle" rules out. It arrived by the one path that has no error state, because
that path mustn't have one.

`refreshFailed`, on every console provider, is what a screen reads.
`RefreshFailedNotice` (`presentation/widgets/refresh_failed_notice.dart`) is
the one thing a screen shows for it: a small warn-toned pill reading
"Couldn't refresh", with a Retry button, beside the data it kept.

- Client Detail, Nutrition, Session Review and the Workout Builder show it
  under their header.
- The Dashboard shows it when the roster or the KPIs failed, and its Retry
  reads again whichever did.

Retry runs the pane's own refresh, so the data stays up while it reads, and
the notice goes with the next read that succeeds. A load clears it at once. A
day switch on Nutrition reads another day, and "Couldn't refresh" over that
day's skeleton would be about a day that is no longer shown.

It is deliberately small. Nothing the trainer did has gone wrong, and what is
shown is still the last thing the server said; a banner across the pane would
claim more than that. Its accessibility decisions are these:

- **Colour is not the signal.** An icon and two words carry the meaning; the
  amber wash only reinforces it.
- **The words are not amber.** They and Retry are `onSurface`, because amber
  text on its own tint over the light page measures 4.35:1, under the 4.5:1
  that twelve-pixel text needs. The icon keeps the tone, at 4.35:1 against a
  3:1 bar. `contrast_test.dart` names each pair, in both themes.
- **The target fits the pointer.** Retry is 44×44 on a phone and 32×32 on a
  desktop.
- **A screen reader hears it arrive.** The notice is one live region labelled
  "Couldn't refresh. What's shown may be out of date.", with Retry as a button
  inside it.

Where a pane is already showing its own full-page error, the notice stays
away: that state has its own Retry, and two would compete.

### Two providers needed more

`NutritionProvider` also writes. Pinning a nutrient updates the summary
optimistically, then saves the whole set. A read that overlapped a pin write,
by starting before one or during one, can't tell whether its pins are from
before the write or after. The first version kept "the pins on screen" and
took everything else from the read.

It read those pins off `_summary`, and a day or client switch sets `_summary`
to null before it reads. So the read that most needed the guard found nothing
to keep. The trainer pins a nutrient and presses "previous day" at once. The
GET for that day is served before the PUT commits, so it carries the old pins,
and the read takes them. The PUT then succeeds, but `togglePin` only rewrote
the summary when a write failed, so nothing put the pin back. It looked lost
although it had saved, until the next load.

The pins the trainer last asked for now live in a field of their own,
`_pinsWanted`, beside the client they belong to. A load that overlapped a pin
write lays pins over whatever it returns, on any day of that client's, since
pins are per client and not per day, and whether or not a summary was on screen
when the read started.

`ClientDetailProvider` loads three sections independently. Its refresh keeps
each: a section whose read fails keeps what it showed, and `refreshFailed` is
set if any did. A refresh that reads all three clears the error a failed first
load left behind.

### What a failed pin write puts back

The first fix restored, when a write failed, the set that had been on screen
when that write was sent — its "before" — unless a later toggle had been sent
since. Review found that "before" was not something the server had ever held.
Start from no pins and toggle A, then B. The first write sends `[A]` and the
second `[A, B]`, and the second's "before" is the first's optimistic `[A]`. If
both fail, the server still holds `[]`, and in either order the screen was left
showing A:

- when the second failed first, it put back `[A]`, and the first's failure
  then found a later toggle and left it;
- when the first failed first, it left `[A, B]`, and the second then put back
  `[A]`.

What a failed write should put back is what the server is known to hold. So
the provider keeps, per client, the last set the server confirmed
(`_pinsConfirmed`): the last write that succeeded, or what a read that no write
overlapped returned. And nothing is settled until the last write in flight has.
Each write sends the whole set, so it is the latest toggle's outcome that
matters, and only once no earlier write can still land. If the latest toggle's
write failed, the confirmed set then goes back on screen with the error:

| From no pins, A then B | Server holds | Screen, first fix | Screen now |
|---|---|---|---|
| both fail, B's first | `[]` | `[A]` | `[]` |
| both fail, A's first | `[]` | `[A]` | `[]` |
| A's fails, B's succeeds | `[A, B]` | `[A, B]`, with an error | `[A, B]` |
| A's succeeds, B's fails | `[A]` | `[A]` | `[A]` |
| B's fails, A's succeeds | `[A]` | `[A]` | `[A]` |

An earlier write that fails while a later one is in flight no longer shows an
error either. The later one sent the same pins again, and an error about a
write that has been superseded is noise.

### One pin write at a time

The second fix defined the confirmed set as "the last write that succeeded",
and the third review found that "last" meant the last to answer. Two writes
that both succeed can answer in either order. Send `[A]`, then `[A, B]`, and
let `[A]`'s answer arrive last: `[A]` was confirmed, although the server had
applied it first and held `[A, B]`. A later failure then put `[A]` back on
screen. Every row of the table above has a failure in it, and none draws this.

The owner's suggestion was to stop having two in flight, and that is what the
provider now does (`_sendWantedPins`):

- **One write at a time**, for every client. A toggle made meanwhile updates
  only what the trainer wants for that client (`_pinsWanted`), and waits
  (`_pinsUnsent`).
- **When the write settles**, a wanted set that differs from the one just sent
  goes next. One toggled back to the set in flight sends nothing more.
- **The confirmed set** is the last successful answer, and answers now arrive
  in the order the writes were sent.
- **A failure stands only for the last write.** One followed by another says
  nothing, since the next sends the pins again. When the write that failed is
  the last and nothing more is wanted, the confirmed set goes back on screen
  with `pinError`.

The table's outcomes stand, except that its first row can no longer happen:
B's set isn't sent until A's write has answered. What went is the bookkeeping
that told a later toggle's answer from an earlier one's, since with one write
in flight there is nothing to tell apart.

The general form: *when every write carries the whole state, "the last one"
has to mean the last one sent, and only one write in flight at a time makes
the last answer mean that too.*

### Pin writes go through `PaneReads` too

The first fix tracked the overlap itself, with a `_pinEpoch` bumped at each
write's start and end and a `_pinWrites` count. That is the hand-rolled
request counter `PaneReads` was written to end, back again in the one other
provider that writes. Pin writes now run through `PaneReads.write`, like the
builder's. A refresh one overlapped is dropped and read again once no write is
in flight, and its second answer carries the pins the server now holds.

A day switch is a load, and a write doesn't overtake a load, so `PaneReads`
grew a small reading for it rather than a second scheme:
`PaneRead.overlappedWrite` says whether a write overlapped this read. A load
a pin write overlapped shows the set the trainer last asked for while that
client's pins are still being sent, and the confirmed set once they aren't. A
second reading, `isWriting`, told the provider whether its own write was the
last in flight; it went when pin writes became one at a time, since the
provider now knows which write is in flight.

Two general forms are worth keeping. *State a read must preserve has to live
somewhere the read's own preparation doesn't clear.* And *what a failure
restores has to be something the server was known to hold*, not whatever was
on screen when the request left.

---

## 53. The Workout Builder: an open day is the trainer's

The builder is an editor, and the day it has open is a draft the trainer may
be halfway through. Reading the plan again underneath it has the same problem
the pull has with a dirty row (§37), and gets the same answer:

- a **clean** open day takes the server's copy — the trainee reordered their
  exercises, and the trainer should see it before they start editing;
- a day with **unsaved edits** is left exactly as it is, while the rest of the
  pane — the plan card, the list of days — updates around it. The trainer's
  save is what reaches the server next, as it always was;
- a new day that was never saved counts as unsaved.

`WorkoutBuilderProvider.refresh` is `load(clientId, keepShown: true)`, so it
takes its place in the order of reads like every other pane (§52). A refresh
then goes on to its own path, `_refreshInPlace`, rather than through `load`'s
body, because `load` resets the day state and lands on the first day, which is
exactly what a refresh must not do. It reads what `load` and `loadDays` read:
the client's current plan, workouts and exercise library. The trainer's own
templates, which no change of the client's can move, are read only by a
refresh that follows a failed first load (below).

Two details made it work in the screen and not only in the provider.

**The editor's fields are built once.** `_DayEditorForm` makes its text
controllers from the draft in `initState` and is keyed by the selected day's
id, so a new draft for the *same* day left the old name in the name field —
and the next keystroke wrote the old name back into the new draft. A refresh
that replaces the draft bumps `draftRevision`, and the editor is keyed on that
too. It is bumped only when the server's copy differs from what the trainer
last saved, so the echo of the trainer's own save — the server sends the event
for that too — doesn't rebuild the form and take their cursor away.

**The builder writes as well as reads.** A refresh that started before a save
could answer after it with the day as it was before the save. The draft being
clean again after saving, the refresh would then replace it. Every save,
delete and create runs through `PaneReads.write` (§52), by way of the
builder's `_write` (below), so a refresh that overlapped one is dropped and
read again once the write settles. The first version got part of the same
effect another way. It didn't start a refresh while anything was in flight,
and bumped an `_epoch` in every write. That dropped refreshes it should have
run, and ordered none of them against each other.

### When the plan itself changed

A refresh reads the client's current plan as well as their days, and the plan
can change under the builder in four ways. The first version handled one, a
plan deleted elsewhere. The other three left the builder in states `load`
never produces:

| What happened elsewhere | The first version | Now |
|---|---|---|
| The plan was deleted | the create flow, unless a draft had unsaved edits | unchanged |
| A client with no plan got one, made on their phone | set the plan but left `isNew` true: the create flow, over a plan that now existed | ends the create flow and opens the plan's first day, as `load` would (`isNew = currentPlan == null`) |
| The first load had failed, and a refresh succeeded | never cleared `error` or fetched the templates, so the error state never recovered, by refresh or by focus | clears the error, and reads the templates the failed load never fetched (`_planLoaded`) |
| Another plan was assigned | checked the open day against every workout the client has, so the editor kept a day the list beside it didn't show | measures the open day against the new plan's days (`planWorkouts`), and lands on the new plan's first day when it isn't there |

Days that failed to load recover the same way, landing where `loadDays` would
have.

In every case the exception is the rule the whole refresh keeps. An open day
with unsaved edits stays open as the trainer's draft, while the plan card and
the list of days move on around it. So does a create flow the trainer opened
over an existing plan; it is theirs, the way a draft is. The create flow that
`load` puts a client with no plan in is the builder's own, and it ends when a
plan appears.

Nothing caught these because each is a transition between two states that the
tests only ever reached through `load`. A refresh that sets fields one at a
time can reach combinations `load` never sets together — `isNew` beside a
current plan, an error beside a plan that loaded — and every one of them
type-checks. The tests for them now start from each state `load` leaves, and
refresh into the next.

### A read that takes over another finishes its job

`load(keepShown: true)` becomes a load when a read is in flight, and
supersedes it (§52). The first version then ran `load`'s body, which clears
the plan and the open day and shows the skeleton over the whole builder. That
is harmless when the read it supersedes is itself a `load`, which had cleared
the same things already. But the builder has a second kind of load,
`loadDays`, which clears nothing: it raises the day list's loading state, and
keeps the plan and whatever day is open.

Review found the path that reached it. A trainer has a day open with unsaved
edits and presses New plan; `startNewPlan` keeps the draft, as it should. They
create the plan, and `createPlan` calls `loadDays` for the new plan's days.
Creating the plan sends an event, and its refresh, a second later, arrives
while `loadDays` is still reading the exercise library. It supersedes that
read, runs `load`'s body, and the edits are gone without a confirmation — the
one thing this section's rule exists to prevent.

A refresh that overtakes a `loadDays` of the client on screen now reads in
place, like any other refresh, and finishes the job of the read it replaced:

- it clears the day list's loading state;
- when no day is open, it lands on the first day, where `loadDays` would have;
- when it fails, it sets the error `loadDays` would have set, rather than
  leaving that read's skeleton up for good.

It still supersedes the read, since the answer in flight may predate the
change, so §52's rule holds. What changes is only what superseding costs:
nothing beyond what the replaced read had already done. A refresh that
overtakes a `load` of the same client still runs the load's body, which clears
nothing that load hadn't.

The lesson is in the word "becomes". *A read that takes over another takes
over its job, not a bigger one.* `PaneReads` decides whose answer is applied. What applying it may clear is the pane's to decide, and
that depends on which read was running, not on what the new one is called.

### A write belongs to the client it was made for

Every builder write already ran through `PaneReads.write`, so a refresh it
overlapped was read again. None of them checked *whose* builder it was
writing into when the answer came. The console switches client without
navigating anywhere, and the builder is one provider across clients, so a
write's answer landed on whichever client was loaded by then:

| For client A, then switched to B | What A's answer did to B's builder |
|---|---|
| deleted the plan | cleared B's plan and opened the create flow; a plan created there was B's second |
| saved a day | put A's day in B's list, and opened it in B's editor |
| created an exercise | added it to B's library |
| created a plan | made it B's plan, and read A's days as a load over B |
| any of them, and it failed | showed A's error on B's screen |

The fix is in one place. All five writes go through `_write`, which takes the
client id the write was made for, runs the request through `PaneReads.write`
as before, and applies the answer, or the error, only if the builder still
shows that client. Otherwise the write returns its "nothing happened here"
value (`false`, or no exercise), which also keeps the screen from confirming
it. Its busy flag is reset either way. The pull request had listed the day
save as found and not fixed; it was the same mistake as the other four, and
the same check closes it.

A check in each method would have covered these five and not the sixth. The
helper puts the capture and the comparison where a write added later can't
leave them out. What it compares changed in the third review (next).

### A client id can't tell one visit from the next

The first version of `_write` compared client ids, and argued that a write
answering after the trainer went to B and came back to A should be applied:
it is A's, and the builder shows A again. The owner found where that ends.
Create a plan for A, switch to B, and switch back to A before the create
answers. The ids match again, so the answer was applied, and the create's
`loadDays` for the new plan started while the second `load` of A was still
reading. `PaneReads` let the newer read supersede the older, as it should,
and the superseded `load` returned without a word. But that `load` was the
read that had raised `isLoading`, and nothing else would lower it: the
builder's skeleton stayed up until the trainer switched client again.

Two rules close it, one for each half.

- **A write belongs to the visit it began in.** Every `load` that takes what
  is shown off screen — another client, or the same one selected afresh —
  bumps `_clientGeneration`, and `_write` compares that instead of the client
  id. A write that answers after A → B → A is dropped: the builder has read A
  afresh since, and that read is what it shows. `loadDays` doesn't bump it,
  so a save made on the plan `createPlan` has just made still lands.
- **Every load that starts also ends.** A `load` a later read superseded still
  lowers the loading state it raised, unless that later read is a `load`,
  which raised its own (`_endOvertakenLoad`). The screen offers no write
  while it shows a skeleton, but the provider allows one, and its loading
  state no longer depends on what a write does.

The rejected alternative kept the id and added "has the builder loaded since
this write began?", which is a generation under another name, spread over two
fields. The lesson is the question each answers. *An id says whether it is
the same thing, and the question was whether it is the same visit.* A value
that can come back is not a version.

### A switch clears the last client's spinners

A switch cleared the last client's plan and days, and nothing else. A delete
of A's plan still in flight kept its spinner and the disabled buttons beside
it on B's builder, and A's plan error stayed under B's name. And when A's
write settled, its `finally` cleared its busy flag on whichever client was
shown by then, which could be B's own delete in flight: B's button came back
mid-delete.

A switch now clears every busy flag and the plan and days errors, and a write
whose visit has passed leaves the flags alone when it settles, since the
switch cleared them and they may be B's by then. It also lets go of A's
writes in `PaneReads` (`forgetWrites`), so they overlap none of B's reads:
under the next rule, B's days, read while a write about A was in flight,
would otherwise wait for that write to settle and be read a second time.

### A days read a save overlapped is read again

`PaneReads` applies a load across a write, because a load is the trainer's
navigation and the pane shows a skeleton while it runs (§52). The builder's
`loadDays` is not that. It raises only the day list's loading state and keeps
the open day, and so does a refresh that took one over ("A read that takes
over another finishes its job", above). Both read the days a save or a delete
changes while the editor is still open, so an answer from before a save put
the saved day back as it was, and one from before a delete put the deleted
day back in the list.

Both now ask `PaneRead.overlappedWrite`, and a read a write overlapped isn't
applied. `PaneReads.readAgainAfterWrites()` owes a read in its place, which
runs once the last write settles, and the days' loading state stays up until
that read lands. A read again that fails ends it the way the days read would
have, with the days error rather than the refresh notice.

---

## 54. A pane nobody can see waits

The console keeps every section it has shown mounted (`LazyIndexedStack`), so
a trainer who has opened all five has five panes listening. An event for the
client they are looking at would refetch every one, most of them behind the
one on screen — the thing `docs/trainer-console-loading.md` §7 took apart,
and the rule its §12 draws from it: *a screen nobody can see should not be
fetching*.

`LiveRefreshPane` is the one place that rule is kept. A pane's `State` mixes it
in and says three things: whose data it shows (`liveClientId`), which refreshes
concern it (`concernsLive`), and how to read again (`refreshLive`). The mixin
subscribes, and asks `Visibility.of(context)` whether the pane is shown —
`IndexedStack` reports its hidden children as not visible, and the dependency
calls `didChangeDependencies` again when that changes. A refresh for a hidden
pane is remembered, and run when the pane is next shown, unless the pane has
switched to another client in the meantime (and so read that client since).

| Pane | Refreshes on |
|---|---|
| Dashboard (KPIs) | any `RosterRefresh` |
| Nutrition | its client's `nutrition` |
| Session Review | its client's `sessions` or `workouts` — a session shows under its workout's name, against its prescription |
| Workout Builder | its client's `workouts` |
| Client Detail | any of its client's areas |
| the roster (`ActiveClientProvider`) | any `RosterRefresh`, from the shell — every pane shows it in the client switcher, so it is never hidden |

Client Detail is pushed as a route, and a route isn't under the console's
providers; `_openClientDetail` hands the `ConsoleLiveUpdates` across in a
`Provider` of its own. A pane mounted with none — alone, in a test — never
refreshes, and says so rather than failing.

A pane refreshes for the client *it* shows, not for "the active client". The
two are the same for the four sections, which follow the switcher; Client
Detail shows the client whose row was tapped, and refreshes for them.

---

## 55. Focus and reconnect: a missed event costs freshness, never correctness

The server sends `ClientDataChanged` to a SignalR group, and a group reaches
only the connections on the instance that sends to it. Cloud Run runs more than
one instance when it needs to, and there is no backplane (Redis would be a
fixed monthly cost; chat already lives with the same limit). A trainer whose
socket landed on instance A never hears about a save handled by instance B.
Events are also lost while the socket is down, and a browser tab in the
background can have its socket closed under it.

So the event is an accelerator, never the mechanism. The console reads again
without one at the moments a missed one is most likely to matter:

- **when the tab or window regains focus.** `TrainerConsoleHome` listens with
  an `AppLifecycleListener`; on web, Flutter reports a window losing focus as
  `inactive` and regaining it as `resumed`, so `onResume` covers a browser tab
  the trainer comes back to as well as the desktop and mobile apps.
- **when the socket joins the trainer's group.**
  `SignalRHubChatClient.trainerGroupJoined` fires each time the trainer group
  has been joined: on the first connect, after SignalR's own reconnect, after a
  fresh start once it gave up and closed (below), and when a join that failed
  succeeds on a retry (§50). It is the join, not the status coming back,
  because a read made before the join could miss a change committed in
  between, and no event would bring that change.
- **when a reconnect's first join fails.** `trainerGroupJoinFailed` fires
  once per connection that came back after a drop, if its first attempt at
  the join fails. The join is retried, and read again on when it succeeds;
  this read is for the meantime.

Each refetches everything shown: every pane's areas, whatever client it
shows, and the roster. That is the trade the design makes on purpose: without
a backplane an event can be missed, and when one is, the console is stale
until the trainer next looks away and back — never wrong, and never stuck.

### The first join too, and a join that keeps failing

The first version left the first connection's first join out, reasoning that
it lands while the panes make their first reads anyway. It lands *after*
those reads were asked for, which is the wrong side of them. A client who
logged a set between the Nutrition pane's first GET and the socket's first
join sent their event to nobody, and the console showed the day without it
until the next event for that client or the next focus. The second review
listed it in §59 as a gap too small to pay a refetch for. The third asked for
the rule at the end of §50 instead: every join is followed by a read. It costs one extra
refetch of what is shown per console open. A pane whose first load is still
in flight takes it as a load of its own, and one that has answered takes it as
a refresh (§52).

The opposite case was a join that never succeeded. After a reconnect the
console read again only once the trainer group was joined, so a join the
server kept failing — a licence query timing out, a database failing over —
left it showing what it had read before the drop, with chat working and
nothing to say anything was stale. Now the first attempt on a connection that
came back reports its failure, and the console reads then, and again once the
join gets through. Once, not per attempt: the retries back off to a minute,
and a read per retry would be a read of everything shown every minute for as
long as the server kept failing. A failure on the very first connect isn't
reported, since the panes are making their first reads then anyway, and the
join that succeeds after it reads again.

### One cooldown for all of them

The triggers share one cooldown, `fallbackCooldown`, of 30 seconds. At most
one refetch of everything runs per cooldown, from any of them. If one is asked
for again inside it, one more runs when it ends, because the last focus or
join inside the cooldown is exactly the one no refetch has covered yet. A
reconnect whose first join failed and whose retry got through five seconds
later is that case: the failure reads at once, and the join's read, which may
see changes the first could not, runs when the cooldown ends. Deferred, never
dropped.

The first version throttled only the reconnect. It sent focus through the pane
debounce, which folds a flurry of focus changes into one refetch but does
nothing about focus changes a minute apart. On web and desktop, focus is every
alt-tab and every click back into the window. A trainer moving between the
console and their inbox many times an hour paid for every visible pane, then
the roster and KPI aggregates, each time. That is the load
`docs/trainer-console-loading.md` works to keep down. A cooldown costs one
thing: a change missed by the event and made within 30 seconds of the last
refetch is seen when the cooldown ends, not at the moment of focus.

### A socket that gave up stayed down

SignalR's automatic reconnect tries at 0, 2, 10 and 30 seconds, and then
closes the connection. The first version's `onclose` only reported
`disconnected`, and left the dead connection in `_connection`. `connect()`
returns early when `_connection` is set, so once the retries ran out nothing
ever opened a new socket. A laptop waking from sleep, on Wi-Fi that took more
than about 42 seconds to come back, lost every `ClientDataChanged` and every
chat send for the rest of the session, with nothing to tell the trainer. The
comment on `reconnectsOf` (since replaced, §50) described "a fresh start after
a close", and no code path made one; the only thing still refreshing the
console was focus.

`SignalRHubChatClient._onClosed` now lets go of the connection, reports
`disconnected`, and schedules a fresh start (`_scheduleRestart`):

- **when:** after 5 seconds, then doubling up to a minute (`restartDelayFor`).
  That picks up where SignalR's own attempts leave off, and keeps a console
  left open through a long outage at one handshake a minute;
- **after a failure:** a start that fails schedules the next;
- **sooner:** a `connect()` while one is waiting starts it at once, because
  someone needs the connection now;
- **never behind the caller's back:** `disconnect()` and `dispose()` stop the
  retries, so a connection closed on purpose stays closed.

A fresh start that succeeds is reported as a reconnect. The status goes
`disconnected` → `connected`, and `onReconnected` fires, which chat replays its
outbox on. Its groups are then joined again (§50), each conversation is read
again, and once the trainer group is joined, the console refetches. From
outside it is indistinguishable from SignalR's own reconnect, which is the
point.

The first version of this section went on to say that everything that already
knew how to recover from SignalR's reconnect now recovered from a fresh start
too. That was not true of incoming chat. Neither path had ever joined the
conversation groups again, so neither recovered them, and the fresh start only
added a second way to lose them (§50 has the fix). "Behaves exactly like X" is
a claim about X as well, and X is worth checking before it is copied.

The lesson is about what a nullable field means. `_connection != null` stood
for "connected" to every method that read it, and nothing wrote "closed" back
into it. A field that caches a live resource has to be cleared by the event
that ends the resource, or it goes on meaning something that stopped being
true.

---

## 56. The phone's half: `sync_requested`

When someone other than a row's owner changes it — a trainer editing a
client's workout — the server sends the client's devices a data-only FCM
message, `{type: "sync_requested"}`, with a collapse key, so a burst of edits
reaches a phone as one message.

**In the foreground it pulls, now.** `handleForegroundPush`
(`lib/core/services/push_messages.dart`) routes it to
`PushService.requestSync`, and `HomeScreen` — which owns the pull — hears it on
`onSyncRequested` and runs `ForegroundPull.run(requested: true)`
(`lib/core/sync/foreground_pull.dart`). It's a stream rather than a call
because `HomeScreen` may not be mounted; a request nobody hears is dropped, and
the next launch or resume pulls anyway.

**It skips the interval.** A launch or resume pulls at most every two minutes
(§42). That interval exists to stop pulls nobody asked for — a resume after a
permission dialog, a glance at the notification shade. A `sync_requested` is
the server saying there is something to fetch, which is the one case the
interval was never meant for.

**It does not skip the lease.** It goes through `pullAll`, which takes the
lease (§8) and joins a pull already running in this isolate. Everything the
lease protects — a push and a pull interleaving, the background task running
alongside — is as true for a pull the server asked for as for any other.

**But it doesn't join a pull already running.** It first waits for this
isolate's runs to finish (`SyncService.whenIdle`), then pulls. A pull already
in flight may have asked the server before the announced change was committed;
joining it would answer the request with the older answer, and the change
would wait for the next resume, which could be hours. Waiting costs the rest
of that run. It is still never two pulls at once: the second starts after the
first ends, and a pull that starts in between is one that asked after the
message, which it then joins.

**In the background it does nothing** — no notification, and no pull. Both
paths go through the same decision by type, `PushMessageType.of`, and
`handleBackgroundPush` passes on only chat. A pull in the FCM background
isolate would have to build everything the WorkManager task builds — locator,
database connection, API client — inside a handler the OS gives a short
window it doesn't promise to keep; one killed halfway leaves the lease held
until it expires, and the app's own sync then waits behind it on the next
launch. And nothing would be gained: the app pulls when it next comes to the
front, and the daily background task pulls too. The message exists to save a
wait while someone is looking.

**Chat is unchanged.** Chat push was already data-only, and the device writes
the notification (`docs/push-notifications.md`, `docs/chat-encryption.md`).
That made "does a new type show a notification?" a question the device
answers, and before this part it answered it with a `type != 'chat_message'`
check repeated in two places in `main.dart`. The check is now one function per
path, beside the enum, where a test can hold it; `main.dart` only supplies what
"show a chat notification" means in each isolate.

---

## 57. Why nothing caught it

Most of this part adds behaviour rather than fixing a bug, but each rule above
is one the code would have broken silently if written the obvious way.

- **The compiler couldn't tell a refresh from a load.** Both are
  `Future<void> load(String clientId)`. A refresh written as a second call to
  the existing loader type-checks, runs, and flashes the skeleton, clears the
  data on failure, and lets an older answer win — three regressions no type
  describes.
- **The fakes answer at once.** `FakeTrainerConsoleRepository` returns
  synchronously unless a test holds it, so "the refresh is in flight" is a
  state no existing test ever drew. The tests for §52 hold the fake open with a
  gate, and flip it to failing after the first load, to draw the states a real
  network produces.
- **A missed event looks like nothing.** No test can observe an event that
  was never sent. The fallback is pinned by its triggers — focus, reconnect —
  not by an event going missing.
- **A notification is decided by type, and types are strings.** A new push
  type fell through the existing checks only because both happened to test for
  `chat_message` exactly. A check written as `type != 'sync_requested'` in one
  place would have drawn an empty notification for every future type.
- **"Joins a pull in flight" reads as a safety property.** It is, for
  concurrency. It is also a way to answer a request with an answer from before
  it, and no test about duplicates would notice.

Review of the first version found six more, and none of them could have
failed a build or a test that existed:

- **A group belongs to a connection id (§50).** Nothing in the type of
  `HubConnection` says its groups don't survive a reconnect. A join after the
  first connect passes every test that never drops the connection.
- **A closed connection looked open (§55).** `_connection != null` meant
  "connected" to `connect()`, and nothing wrote "closed" back into it. The one
  state that needed a test, SignalR's retries running out, takes 42 seconds of
  real time and a hub that can be told to give up.
- **Every test's burst ended (§51).** The debounce was tested with one client
  at a time, so the quiet it waits for always came. A stream that never goes
  quiet is the normal state of a busy console, and only a test with events
  from another client arriving throughout draws it.
- **Two versioning schemes, and a missing line (§52).** Neither `_request` nor
  `_epoch` fails to compile when it is forgotten, and the builder's never
  ordered its own refreshes against each other. Overlapping refreshes go wrong
  only when the older answer arrives last, and the fakes answered in the order
  they were asked. The ordering tests hold each read and release them in the
  wrong order (`_HeldRepository`).
- **State read off the screen is gone when the screen is cleared (§52).** The
  pin guard worked for every read that found a summary on screen, and every
  pin test had one there. The day switch that empties it first was the case
  that needed the guard.
- **A flag with no reader (§52).** A refresh that set nothing on failure was
  invisible by construction; there was nothing for a test, or a trainer, to
  see. The fix gave the failure a flag first, and then a screen to show it.

The second review found six more, and again none of them could have failed a
build or a test that existed:

- **A rule applied only to the group it was written for (§50).** The
  connection-id rule was written for the trainer group, and its tests checked
  the trainer group. Chat's own groups had been lost on every SignalR
  reconnect since chat was built. `ChatRepository`'s tests run over a fake
  transport that has no connection ids to lose, so only a test that joins a
  conversation over the real transport and then reconnects draws it.
- **An ordering that protected one reader taxed every other (§50).** Joining
  before reporting `connected` was right for the console's refetch, and
  invisible to tests whose fake hub answers at once. What it cost was a round
  trip on every chat call, and no test measures latency.
- **"Supersede" meant two things (§53).** `PaneReads` supersedes a read the
  same way whichever read it is. The builder's two loads clear different
  things, and the tests of a refresh during a read only ever held a `load`,
  never a `loadDays` with an edited day open.
- **A write's answer had no owner (§53).** The fakes answer at once, so no test
  switched client while a write was in flight, and every write type-checks
  against whichever client it lands on.
- **"Before" looked like server state (§52).** One failing toggle restores the
  right set, and the tests had one failing toggle. Two in flight that both
  fail is the case where the set on screen at send time is one the server
  never held.
- **A copy doesn't fail (§52).** Two copies of the tint formula agree until
  one of them is edited. The notice's test now compares what the notice paints
  with what a warn badge paints, rather than checking either against numbers.

The third review found ten more. Most are the same shape as before: a state
the fakes could not be put in, or a sequence nobody ran.

- **An error with two meanings (§50).** `JoinClientGroup` refused by
  throwing, and a throw also meant "try again". Every test of the retry used a
  passing failure, and the fake hub had no way to refuse, so the refusal and
  the retry were never told apart.
- **A set that held the wrong thing (§50).** "Joined" and "wanted" are the
  same set until a join is asked for while the connection is down. The tests
  joined with the connection up; the fake hub couldn't be caught mid-reconnect,
  the one state in which SignalR keeps its connection object and throws on
  every call.
- **"Waits for nothing" held on one side of the wire (§50).** The tests
  checked that `connect()` resolved without waiting for a join. The server runs
  one call per connection at a time, and no client-side test sees a server's
  queue. The fake hub now records the order calls arrive in, which is the order
  the server runs them in.
- **A join is not a read (§50).** Every rejoin test checked that the group was
  joined again, and none sent a message while it wasn't. The fake transport
  delivers every message to every listener, so "sent to nobody" was a state no
  chat test could draw.
- **The first read, on the wrong side of the first join (§55).** The first
  join was left out because the panes read anyway, and no test put a change
  between a pane's first read and that join.
- **A retry with nothing beside it (§55).** The trainer-group join was tested
  to succeed eventually. What the console showed while it kept failing was
  never asked.
- **An id that comes back (§53).** A → B was tested, and A → B → A, where the
  id matches again, wasn't. Both type-check.
- **A read that returned without ending (§53).** Returning early is right for
  a superseded read's answer, and wrong for the loading state it raised. The
  tests of supersession only ever superseded a load with a load, which raises
  its own.
- **A load applied across a save (§53).** `PaneReads` applies loads across
  writes by design, and the builder's days read looked like a load to it.
- **"Last" meant last to answer (§52).** Every pin test that settled two
  writes had one of them fail. Two successes answering in the wrong order was
  the case nobody drew, and one write at a time makes it impossible rather
  than tested.

---

## 58. What the tests pin (device and console)

In `test/trainer_console/live_updates_test.dart` (26 tests),
`test/trainer_console/pane_reads_test.dart` (20),
`test/trainer_console/refresh_ordering_test.dart` (37),
`test/trainer_console/refresh_failed_notice_test.dart` (7),
`test/chat/signalr_hub_chat_client_test.dart` (31), the "catching up after a
join" group of `test/chat/chat_repository_test.dart` (11) and the "after a
join" group of `test/chat/chat_provider_test.dart` (5), two in
`test/core/contrast_test.dart`, `test/push/push_messages_test.dart` (6) and
`test/sync/foreground_pull_test.dart` (3). Each was run with the rule it pins
taken out, and failed there; the few that held before a fix too say so.

The events, the debounce and the fallback:

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *an event for the active client refetches its pane once for a burst* | §51 | the pane debounce removed; the pane ignoring refreshes |
| *… in a steady stream still refetches, within a ceiling* | §51: the ceiling | the ceiling timer removed |
| *… for another client refreshes only the roster* | §50, §54: a pane refreshes for its own client | the client id not compared |
| *… for an area the pane does not show leaves it alone* | §54's table | the pane's area filter widened to every area |
| *… for a section nobody is looking at waits until it is shown* | §54 | the visibility check removed |
| *… refetches a client detail opened from the roster* | §54: the route is handed the source | the route's `Provider` removed |
| *a refresh keeps what is shown on screen while it reads* | §52 | `keepShown` ignored |
| *… that fails keeps what is shown instead of an error* | §52, for a pane and for the roster | the pane's failure setting its error; the roster's |
| *the fallback refetches when the window comes back into focus* | §55 | the lifecycle listener removed |
| *… refetches on focus at most once a cooldown* / *… shares one cooldown between focus and a join* | §55 | focus sent straight to the debounce, outside the cooldown |
| *… when the socket joins its group, at most once a cooldown* | §55 | the cooldown removed; the trailing refetch removed |
| *the trainer group join refetches only once the socket is back in the trainer group* | §50, §55: the refetch waits for the join | the join announced on the status coming back |
| *… refetches after the first join, not before it* | §55: the first join too | the first connect's join not announced, as it was |
| *… refetches when a reconnect's join fails, and again when it succeeds* | §55: a join that keeps failing; §50: the retry | the failure not announced; every failed attempt announced; the console not listening for it |
| *the fallback defers the join after a failed one to the end of the cooldown* | §55: deferred, never dropped | the console not listening for the failure; the run asked for in the cooldown dropped |
| *the event drops an area this build does not know, and keeps the rest* / *… with no client … is ignored* | §50 | an unknown area throwing |

The connection (`signalr_hub_chat_client_test.dart`, against a fake
`HubConnection` that can be told to reconnect or give up, and to hold or fail
a hub call):

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *the trainer group is joined once the connection is up* / *… on the fresh connection after a close* / *… again after SignalR reconnects* | §50 | the join removed; the join on reconnect removed |
| *… is never joined by a connection that is not the console's* | §50: only the console opts in | `joinTrainerGroup` ignored |
| *… is announced as joined on every connect, the first included* | §55 | the first connect's join left out, as it was |
| *… is announced as joined only once the join has succeeded* | §50 | the join announced when the connection came back |
| *… whose first join fails after a reconnect says so once, then announces the join* / *… whose first join fails on the first connect does not say so* | §55 | the failure not announced; announced for every attempt; announced on the first connect too |
| *chat does not wait for the trainer group to be joined* / *… says it is back after a reconnect without waiting for the join* | §50: chat waits for nothing | the joins awaited before `connected`, as the first version did |
| *a conversation group is joined again after SignalR reconnects* / *… on the fresh connection after a close* | §50: every group | the conversations left out of the joins after a connect |
| *… that was left is not joined again* | §50 | a left conversation still wanted; the leave not sent |
| *a join that fails is tried again until it succeeds, and then announced* / *… the whole batch, for the conversations* | §50: the retry | the retry removed; a failed join forgetting the conversation |
| *… is not tried again once its connection has closed* / *… after a disconnect* | §50 | the round not ended on a close; on a disconnect |
| *after automatic reconnect gives up, a fresh connection is started, and counts as a reconnect* | §55 | the restart not scheduled; `_connection` not cleared on close |
| *a failing fresh start backs off and tries again* / *the backoff starts at five seconds and is capped at a minute* | §55: the backoff | a failed start not scheduling the next; the attempt count not reset once up; the cap raised |
| *dispose stops the retries* / *a disconnect is not undone behind the caller's back* | §55 | the waiting restart not cancelled; a disconnect that lets go of the connection only after `stop()`, with `_stopped` removed as well (either guard alone holds it) |
| *the joins go out after a send that was waiting for the connection* | §50: the joins go out after the sends | the joins sent the moment the connection is up; the trainer group sent before the conversations |
| *… go out after the outbox replay, with every conversation in one call and the trainer group last* | §50 | the joins not waiting for the replay; the trainer group first |
| *a conversation group asked for while SignalR is reconnecting is joined when it is back* / *… asked for before the connection is up is joined once it is* | §50: what the client wants | a join asked for while the connection isn't up dropped |
| *… asked for one after another go out in one call* | §50 | a `JoinConversations` per `joinGroup` |
| *… asked for twice at once, with a join that fails, stays joined* | §50 | a failed join forgetting the conversation |
| *… the server refuses is dropped, and never asked about again* | §50: a refused conversation | a refusal taken as a join; refused ids compared with case |
| *… is reported joined, and the refused one is not, after every connect* | §50: a join is followed by a read | the join not reported; a refused id reported as joined |
| *… is read again once it is joined again after a reconnect* | §50 | no catch-up after a join |

Chat's catch-up after a join (`chat_repository_test.dart`,
`chat_provider_test.dart`, over the fake transport, whose `fireJoined` says
what the real one says once `JoinConversations` answers):

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *delivers, decrypted, what was sent while the group was not joined* | §50: a join is followed by a read | no catch-up after a join; the list not moving the mark |
| *reads only the list when nothing is newer than what is held* | §50: one list read for the batch | the history read whatever the list says |
| *delivers a message that arrived live and is read again only once* | §50: once each | live and read not de-duplicated |
| *a live message does not hide what was missed before it* | §50: the mark moves only with reading | a live message moving the mark |
| *reads further back when a whole page is newer than what is held* | §50 | no second, longer read |
| *with nothing held, reads the latest page* / *delivers to the open thread what was sent between its history and its join* | §50 | no catch-up after a join |
| *finds a conversation whose id is written in another case* | §50 | ids compared with case |
| *a read that fails is tried again* / *a read owed after a failure is taken over by the next join* / *reads nothing once disposed* | §50 | no retry; the owed read not taken over by the join; the retry not cancelled by `dispose` |
| *after a join counts each missed message as unread once, however often it is read* | §50 | live and read not de-duplicated; the list not moving the mark |
| *… a message read in its thread before the join is not counted again* | §50 | a thread's history not moving the mark |
| *… a list loaded while a catch-up reads counts nothing twice* | §50: the mark read again at the answer | the mark read only when the read starts |
| *… a missed message read after a live one keeps the live one last* | §50: in the order it was sent | the thread appending at the end; an older message becoming the preview; a live message moving the mark |
| *… a message typed on a device whose clock is behind still goes last* | §50 | an unsent message placed by the device's time |

The order of reads, the plan and the pins (`pane_reads_test.dart`,
`refresh_ordering_test.dart`):

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *PaneReads applies only the latest read* / *the Workout Builder orders its reads: two refreshes in flight, the later answer stands* | §52 | the latest-read check; on the old builder, the older answer won |
| *PaneReads tells a load a write overlapped it, and one that did not* | §52: the reading the pins use | `overlappedWrite` missing a write started after the read |
| *… makes a refresh during a load a load of its own* / *a refresh during a read reads again instead of being dropped* | §52 | `!_loading` in `start`; on the old builder, the refresh returned early |
| *… makes a refresh with nothing of its own on screen a load* | §52 | the `shown` check |
| *… marks a failed refresh, and clears it on the next success* / *… clears a failed refresh as soon as a load starts* / *… leaves a failed load to the pane's own error* | §52: said, not hidden | each assignment in `start` and `settle` |
| *… drops a refresh a write overlapped, and owes it once the write settles* / *… owes a refresh asked for during a write* / *… lets a load run across a write* | §52: `write` | the overlap check; `_startedDuringWrite`; owing at once; the `keep` in the overlap check |
| *a refresh that started before a save never puts the old day back* | §53 | `saveDraft` not wrapped in `write`. It held before too, by the `_epoch` the rule replaces |
| *a refresh a failed save overlapped is read again after it* / *a refresh asked for during a save runs once the save settles* | §52: owed, not just dropped | the owed refresh; on the old builder, both were dropped |
| *a failed refresh is said, not hidden, by* the roster, the KPIs, Session Review, Nutrition, Client Detail and the Workout Builder / *… nobody while the pane shows its own error* | §52 | each provider's `refreshFailed`; its `_error == null` |
| *clears the error of a Client Detail whose first load failed a section* | §52 | the error left set |
| *a plan that appears ends the create flow, as a load would* | §53 | `isNew` left alone; the first day not opened |
| *a first load that failed recovers on a refresh* | §53 | the error not cleared; the templates not read |
| *days that failed to load recover on a refresh, on the first day* | §53 | the first day not opened |
| *a new plan opens a day that is in it* | §53 | the open day measured against every workout |
| *a new plan leaves a day with unsaved edits open* / *a create flow the trainer opened stays open* | §53: the exceptions | the dirty hold; the trainer's create flow ended. Both held before too |
| *a refresh that overtakes a days read keeps a day with unsaved edits, and shows no skeleton* | §53 | the refresh running `load`'s body, as it did; the days' loading state left up |
| *… lands on the first day, as the days read would have* / *… fails the way the days read would have* | §53: it finishes the job | the first day not opened; the days error not set |
| *a Workout Builder write that answers after a client switch*: *a plan delete leaves the new client's plan alone*, *a saved day stays out of the new client's editor*, *a created plan reads no days over the new client*, *a created exercise stays out of the new client's library* | §53 | the answer applied to whichever client is loaded |
| *… a plan delete that fails says nothing on the new client* | §53 | the error applied to whichever client is loaded |
| *… a plan created for A, answered after switching to B and back to A, leaves no skeleton* | §53: the visit, not the id | the client id compared, as it was |
| *… a write in flight for A shows no spinner on B* / *… A's plan error is not shown on B* | §53: a switch clears them | the busy flags not reset on a switch; the plan error not reset |
| *… a write for A that settles leaves B's own write busy* | §53 | a write whose visit has passed clearing its busy flag |
| *a load a write's days read took over still ends its loading state* | §53: every load that starts ends | the superseded load leaving its loading state up |
| *a days read a write overlapped is read again, not applied* / *… taken over by a refresh never puts the pre-save day back* / *… that fails when read again fails the way the days read would have* | §53 | the days read, or the read that took it over, applied across the write; `readAgainAfterWrites` doing nothing; the days left loading on a failure; the notice shown beside the days error |
| *a client switch doesn't make the new client's days wait on the last one's write* | §53 | `forgetWrites` not called on a switch |
| *PaneReads reads again for a load the pane won't apply, once writes settle* / *… forgets the writes the pane moved on from* | §52 | `readAgainAfterWrites` doing nothing; a forgotten write still counted, still counted down when it settles, or still owed a read |
| *a nutrient pin being saved stays pinned when the day changes and the read answers after the write* / *… and the read answers first* | §52: the pins | the overlay; a success not recorded as confirmed. On the provider before part four's first review, both lost the pin |
| *… a refresh it overlapped is read again once it settles* | §52: pin writes through `PaneReads.write` | the owed refresh not run. Held before too, when the refresh was applied with the pins laid over it |
| *… toggled again while a write is in flight, from no pins: only one write is in flight, and the toggle is sent next* | §52: one pin write at a time | each toggle writing at once; a toggle made during the write dropped |
| *… a failure followed by the queued toggle says nothing, and the toggle saves* | §52: a failure stands only for the last write | a superseded write's failure reported |
| *… a failure followed by the queued toggle failing too: nothing stays pinned* / *… the last write failing puts back the set the first one saved* | §52: what a failed write puts back | nothing put back on the last failure; a success not recorded as confirmed |
| *… toggled back to the set in flight, nothing more is sent, and its failure stands* | §52 | the same set sent again; nothing put back |
| *… toggled for two clients during a write, each is sent in turn* | §52 | one wanted set for every client |

The notice (`refresh_failed_notice_test.dart`, the "says so" group in
`live_updates_test.dart`, `contrast_test.dart`):

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *a refresh that fails says so, and Retry reads again, on* Nutrition, Session Review, the Workout Builder, Client Detail, and the Dashboard for the roster and for the KPIs | §52 | the notice on each screen; the roster's and Client Detail's Retry doing nothing |
| *says nothing while the last refresh succeeded* / *says it in words and an icon, not a tint alone* | §52 | shown regardless; the icon |
| *tells a screen reader what it means, and announces it* | §52 | the label; the live region |
| *wears a warn badge's wash and icon colour (light, dark)* | §52: one tint | the notice working out a wash of its own while the badge's is retuned; the icon's colour before this review, in the dark theme |
| *is a 44×44 target on a phone* / *is at least 32×32 on a desktop* | §52 | a 32 target on a phone |
| *the refresh-failed notice reads on its tint (light, dark)* | §52 | amber words, at 4.35 and 4.42:1 |

The phone's half:

| Test | Pins | Taken out, it failed with |
|---|---|---|
| *a sync_requested in the foreground asks for a pull and shows nothing* | §56 | the request not made; a notification drawn as well |
| *… in the background shows nothing* | §56 | the type check removed |
| *a chat message, as before, in the foreground is shown, and asks for no pull* / *… in the background is shown* | §56: chat unchanged | chat not shown |
| *a type this build does not know does nothing anywhere* | §56 | an unknown type shown as chat |
| *PushService hands a requested pull to whoever is listening* | §56 | `requestSync` emitting nothing |
| *a resume inside the interval does not pull* / *a sync_requested pulls even inside the interval* | §56 | `requested` not skipping the interval |
| *a sync_requested during a pull already running waits for it, then pulls again* | §56 | `whenIdle` removed — the request joins the older pull, and the trainer's row never arrives |

The fakes grew these seams:

- `FakeTrainerConsoleRepository` holds a changeable server. Its nutrition
  fixture and workout summary can be changed after the first load, and every
  `throwOn…` flag but the exercise library's can be flipped either way, to
  fail a refresh of something on screen or let one succeed after a load that
  failed. Its `gate` holds reads open, `pinGate` holds pin writes open, and it
  counts calls per endpoint.
- `_HeldRepository` (`refresh_ordering_test.dart`) answers each held workouts
  read with what the server held when the request arrived, released one by
  one, so a test can make the older answer arrive last. `_PinWrites` settles
  each pin write on its own.
- `SignalRHubChatClient` takes `buildConnection` and `restartDelay`
  (`@visibleForTesting`). `FakeHubConnection` (`test/chat/fakes.dart`, shared
  so the console's tests can drive the real transport too) stands in for a
  `HubConnection` that can reconnect, give up or fail to start, and
  `FakeHubServer` holds or fails any hub method by name.
- `FakeTrainerConsoleRepository`'s `writeGate` holds every Workout Builder
  write until it completes, or fails them all when it completes with an error.
  `_SavesPins` (`refresh_ordering_test.dart`) keeps the pins a write saves, so
  a read made after it carries them.
- `FakeApiClient`'s `holdChanges` answers a changes request with what the
  server held when the request arrived, but only once released — a pull whose
  answer is still on its way back when the change it should have carried is
  committed.
- `FakeHubConnection` answers `JoinConversations` with the ids
  `FakeHubServer.refuse` names, as data, and throws for a passing failure
  (`failNext`); it acks `SendMessageV2`, records every call in the order it
  arrives, and can be caught mid-reconnect (`startReconnecting`,
  `finishReconnecting`), when every call throws, as SignalR's does.
- `FakeChatSignalRClient.fireJoined` reports a join, and `fireReconnected`
  runs the replay handed to `beforeRejoining`.
- `FakeChatApi` answers the latest *N* messages, oldest first, as the history
  endpoint does, and ignores an id's case, as its route does. It counts its
  reads, fails history reads on demand (`failHistoryTimes`) and holds them
  alone (`historyGate`). A test keeps the history and the conversation rows it
  hands in, and adds to them to store a message the device isn't there to hear.

---

## 59. The rules part four leaves behind (device and console)

- **An event says only "go and look".** It never carries data; the console
  reads through the endpoints that check access and fold duplicates. A new
  kind of live update gets an area name, not a payload.
- **Only the console's socket hears it, and every group is joined again on
  every connect.** A group belongs to a connection id, so the trainer group,
  the console's alone, and every conversation group are joined after the first
  connect, after SignalR's own reconnect and after a fresh start. A group a
  layer above joined once is the transport's to keep joined, and the transport
  keeps what the client *wants*: an id goes in when it is asked for, whatever
  the connection is doing, and comes out only on a leave or a refusal.
- **Chat waits for no join, on either side of the wire.** `connected` is
  reported when the handshake succeeds. The joins go out after the sends: a
  turn after the connection is up and, on a reconnect, after the outbox replay,
  every conversation in one `JoinConversations`, then the trainer group. A
  reader that needs a group joined waits for the join (`trainerGroupJoined`,
  `conversationsJoined`), never for the status. A join that throws is tried
  again with backoff until it succeeds or its connection id has gone; a
  conversation the server refuses is dropped and never asked about again.
- **A group join is followed by a read**, because anything committed before
  the join can only arrive by reading. Every conversation join, the first
  included, is followed by a catch-up read of that conversation
  (`ChatRepository._catchUp`), and every trainer-group join by a refetch of
  everything shown. What the device holds moves only with what it reads,
  never with a live message, and a message that arrives both ways is
  delivered once, in the order it was sent.
- **A connection that closes is started again.** A field caching a live
  connection is cleared by the event that ends it; a fresh start backs off to
  a minute, counts as a reconnect, and is stopped only by the caller.
- **A debounce fed by many sources has a ceiling.** Quiet is a property of
  everything that restarts the timer; without `maxWait`, a busy console never
  refetches.
- **A refresh is a load that keeps what is shown** — `keepShown`, on the one
  loader, never a second fetch path. It raises no loading state, keeps the data
  and sets no error on failure. A refresh during a load becomes a load.
- **Every console read goes through `PaneReads`, and every write through
  `PaneReads.write`**, the nutrition pins included. No provider keeps a
  counter of its own. A refresh a write overlapped is read again once the
  write settles, never just dropped, and so is a builder read of the days its
  own writes change.
- **A write's answer is applied to the visit it was made in, or dropped.**
  The builder's writes go through `_write`, which compares the load's
  generation, not the client id, and a new write goes through it too. A switch
  clears the last client's busy flags and errors, and a load that starts always
  ends its loading state, whatever a write does.
- **A read that takes over another finishes its job.** It never clears more
  than the read it superseded had cleared.
- **A refresh that fails says so.** `refreshFailed`, shown by the one
  `RefreshFailedNotice` beside the data it kept, never by an error or an empty
  state. A new pane shows it too. The notice's tone comes from `StatusBadge`
  (`tintOf`, `foregroundOf`), and so does any other surface toned like a badge.
- **A read that overlaps a write of the same thing keeps what the write set,
  from a field of its own** — never read off what is on screen, which the
  read's own preparation may have cleared. **A failed write restores what the
  server was known to hold**, never the set on screen when it was sent.
  **Writes that each carry the whole state go one at a time**, so the last
  answer is the answer to the last write sent.
- **An open draft with unsaved edits is the trainer's.** Only a clean one takes
  the server's copy, and an editor built from a draft once is keyed on its
  revision. A refresh that finds the plan changed lands where `load` would,
  around that draft.
- **A pane nobody can see doesn't fetch; it catches up when shown.** New panes
  mix in `LiveRefreshPane`, and a pushed route is handed the source.
- **An event can be missed, so it is never the only trigger.** Focus, every
  trainer-group join and a reconnect's failed first join read everything shown
  again, sharing one cooldown with a trailing run: throttled, never dropped.
- **Whether a push draws anything is decided by type, on the device, in one
  place per path** (`push_messages.dart`). An unknown type draws nothing and
  does nothing.
- **`sync_requested` bypasses the interval, never the lease.** It waits for a
  run in flight and then pulls, rather than joining an answer that may predate
  it. In the background it does nothing.

### What this half deliberately leaves out

- **Push to the console when it isn't open.** The console is a browser app, and
  web push needs a service worker and a VAPID key (`docs/push-notifications.md`).
  A trainer who opens the console reads everything fresh anyway.
- **A pull in the background on `sync_requested`**, for the reasons in §56.
- **Refetching only the changed section of a pane.** Every pane reads its one
  endpoint whole; Client Detail reads its three. Finer would need the event to
  say more, which §50 argues against.
- **A "messages since" endpoint.** The catch-up after a join reads the
  conversation list, then the latest page of each conversation with anything
  new, 200 messages at most (§50). An endpoint that took a time per
  conversation would make it one exact request. Nobody has shown a client
  writing more than 200 messages to one trainer during one outage.
- **Joining again a conversation refused earlier in the session.** The
  transport drops a refused conversation, and `ChatRepository` still counts it
  as watched, so a relationship that becomes Active again while the console is
  open is joined when the console next opens.
- **The name typed into the create-plan form, when a plan appears.** The
  form's fields belong to the screen, not the provider, so a refresh can't
  tell a half-typed name from an empty form. A plan made on the phone while
  the trainer types one ends the create flow, as `load` would. Two people
  creating a first plan for the same client in the same minute is rare, and
  the trainer sees the plan that was made.

---

## What is deliberately not here yet

- **A SignalR backplane** (§48). An event reaches only the sockets on the
  instance that sent it. The console's refetch on focus and on reconnect covers
  what a missed one costs. A backplane is worth its fixed cost only once
  someone measures trainers waiting on it.
- **Telling a user's other devices about their own change** (§46). The server
  can't tell which of the owner's devices made a request, so a push for the
  owner's own write would wake the phone that made it. Their other devices see
  it on their next pull, as before.
- **`sync_requested` on iOS** (§46). The collapse header is set. What else a
  data-only message needs to reach an iOS app belongs to building iOS at all
  (`docs/push-notifications.md`).
- **Anything finer than last-writer-wins for a plan's workouts or a row's
  fields.** A plan's list is replaced as a whole (§18), and part three keeps the
  same rule for whole aggregates. Merging concurrent edits needs a version on
  every row.
- **Tombstones for workout exercises.** They are the one other child a device
  creates by id and someone else — a trainer's Workout Builder — can remove
  (§29). A removed entry with history is retired, not deleted, and its workout is re-sent
  whole; one without history is deleted and leaves no record, so a device that
  hasn't pulled the removal could create it again under its id. Closing it is
  the meal-food treatment — a tombstone and the 410 — if it is ever seen.
- **Pruning tombstones** (§29), **paging the feed**, and **a snapshot-consistent
  feed** (§31). Each is a cost nobody has yet shown is worth paying.
- **Removing the dedup folds.** They heal what earlier builds left on devices
  and on the server (§22), and go when that data does.
- **Foreign-key enforcement** on the device — see §6 for why not.
- **A weight's date round trip.** The push sends local wall-clock time with no
  offset and the server stamps it UTC, so the pull can't write the date it
  echoes over a record logged here (§35). Sending the date as an instant, as
  meals and sessions do, is the fix — on both sides, since shipped apps send
  the other form.
- **Anything to bound a held cursor.** A row the server keeps refusing holds
  the cursor until it is fixed, and each answer until then repeats the last
  (§37). Nobody has yet shown one that does.
