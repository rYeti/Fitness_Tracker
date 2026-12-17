# Replacing an exercise mid-workout: why "previous data" vanished

A trainee reported that during a Lower B session, an exercise's set card
read "No previous data for this set" even though the same exercise had been
logged in an earlier completed Lower B. The "Best in This Plan" card beside it
showed 129 kg × 3, and reopening the workout made the old numbers come back.
This document explains what was wrong, why nothing flagged it, and the rule the
fix leaves behind.

Line references are to the commit that introduced this document.

---

## 1. Where "previous data" comes from

The active workout (`active_workout_view.dart`) asks
`ScheduledWorkoutExerciseDao.previousLoggedSets` for each exercise **once**,
when the screen loads, and keeps the answer in `_ExerciseWithSets.previousSets`
for the rest of the session. Next, Back and Jump To, adding and removing sets,
and the superset links in the Jump To sheet only move between exercises. None
of them touches that map.

Only three paths replace it:

| Path | What it did to `previousSets` |
|---|---|
| Opening the screen (`_loadWorkoutData`) | Looks it up |
| Adding an exercise from the Jump To sheet | Starts empty (a new slot has no history) |
| The ⇄ button (`_replaceCurrentExercise`) | **Always set it to `const {}`** |

That third row is the bug. Two details made it look random rather than tied to
a button.

- **The icon reads like "skip".** ⇄ sits in the app bar next to the
  progress bar. It means *Replace exercise*, but it is easy to take for "switch
  to the next one", and the selection sheet lets you pick the exercise that is
  already there.
- **Reopening healed it.** The swap stores `overrideExerciseId` on the
  session's entry, and the load path looked previous data up by the
  *planned* exercise (`workoutExercise.exerciseId`). So after a reopen the
  planned exercise's history showed again, beside the swapped-in exercise's
  name. The empty card lived only in memory.

"Best in This Plan" was no evidence of history either. `_planBestSet` folds in
what is being typed right now (`_currentSessionBestSet`), so a card reading
129 × 3 can be nothing more than the trainee's own fields.

## 2. The data-loss half

The swap also built fresh, empty set templates and dropped the old
controllers. The next autosave read those empty fields and called
`saveLoggedExercise` with no sets, which deletes everything logged against the
entry and inserts nothing. Picking the same exercise again therefore threw away
the sets you had just typed. It happened on the next save, not on the tap, so
it never looked like the button's doing.

## 3. Why the compiler and the tests had nothing to say

- **Every piece was individually correct.** `const {}` is a valid
  `Map<int, WorkoutSetTableData>`. An empty previous map is the right answer for
  a slot that has never been done, so the widget's "No previous data" branch
  was right too. What was wrong was *which question was asked*: "what did this
  slot last do?" instead of "what did this exercise last do here?". No type
  expresses that difference.
- **The DAO tests exercised the DAO, and the DAO wasn't called.** The swap
  never asked the DAO anything about history. A test of `previousLoggedSets`
  cannot see a caller that skips it.
- **The loss was delayed.** The delete happened inside the next ordinary save,
  which is tested (`saveLoggedExercise` replaces the log) and behaves exactly
  as specified when handed an empty list.

## 4. The fix

### 4a. One rule for "previous": the exercise actually done

What an entry did that day is `COALESCE(override_exercise_id,
workout_exercise.exercise_id)`. `WorkoutDao` already uses the same expression
for personal bests. `previousLoggedSets` now looks in each earlier session
for an entry whose performed exercise is the one asked about. It prefers the
same slot, then takes any slot. The old "exact slot, then by exercise in the
candidate's workout" pair collapses into that one query.

The caller passes what the slot holds **today**: the swap if there is one,
otherwise the planned exercise. In the load path that means
`resolvedExercise.id`. In the swap it is the newly picked exercise. Both go
through one helper, `_previousFor`, so the two can't drift apart again.

This covers both directions:

| Last session's slot | Today's slot | Shows |
|---|---|---|
| Squat | Squat | Last Squat (unchanged) |
| Squat → Leg Press (swapped) | Squat | That session is skipped; the walk goes on to the last real Squat |
| anything | Squat → Leg Press (swapped today) | Leg Press's last sets in this workout: the same slot if it was swapped there before, else a slot that plans it |

The positional fallback for a slot deleted outright keeps its behaviour, with
one guard: an orphaned entry whose override names a different exercise is not
taken.

Scope is still *this workout* (by `templateWorkoutId`, then `workoutId`). A
swapped-in exercise this workout has never done shows nothing, even if it was
logged elsewhere in the plan. That was a deliberate choice: "previous" on this
screen means "last time you did this workout".

### 4b. The swap itself

- **Same exercise:** returns before anything is written or cleared.
- **Back to the planned exercise:** `swapExercise(overrideExerciseId: null)`
  clears the override instead of storing "Squat replaced by Squat". An entry
  that looks swapped but isn't would be a special case for every reader of
  the column.
- **Typed sets:** a confirmation names the exercise and says its entered sets
  will be discarded. With nothing typed, the swap goes straight through, so
  correcting a mis-tap costs nothing.
- **Deletion is in the swap's transaction.** `swapExercise` deletes the
  entry's logged sets in the same transaction as the override, so the two
  happen together or not at all. The deleted rows get their server DELETEs
  from the database's own triggers (`docs/sync-architecture.md`). Before the
  swap, the screen cancels the pending debounce and waits for `_saveQueue`.
  Otherwise a save queued for the old exercise would write its sets back
  *after* the swap deleted them.

## 5. The lesson

A value that means "no data" is the right answer only to the question it
was computed for. Here, an empty map was set by hand in a place that had a
different question in front of it, and every reader trusted it. When a
screen caches an answer per item, every path that replaces the item has to
ask the question again. A literal "nothing" standing in for the answer is a
claim about history that nobody checked.

The second half is the shape of mistake from `docs/sync-concurrent-runs.md`:
a write that is correct in isolation (replace the log with what the fields
hold) becomes destructive when something else has quietly changed what the
fields hold. When an action invalidates data, it should delete that data
itself, in its own transaction, after asking. It shouldn't leave the next
routine save to discover the loss.

## 6. What is pinned

`test/gym/active_workout_dao_test.dart`:

- `swapExercise` writes the override **and deletes the slot's logged sets**;
  swapping back to the planned exercise clears the override.
- `previousLoggedSets` follows the exercise done, not the slot: a session that
  swapped the exercise out is skipped, and a swapped-in exercise finds its own
  last sets.

The no-op for the same exercise and the confirmation are screen behaviour, so
they are checked by hand on a phone (`docs/testing-guidelines.md`).

## 7. After the fix: the walk could not get past the swapped session

A trainee (Upper B, December 2026) swapped Triceps Pushdown for another
exercise in one session. In the next, Triceps Pushdown said "No previous data"
even though the session before the swap still showed its sets. The trainee
then saw the same after a session where they had *skipped* an exercise.
§4a's table promised the opposite: "that session is skipped; the walk goes on
to the last real Squat". The walk did go on, but there was nothing left in
its list to go on to.

### Where the list came from

`previousLoggedSets` builds its list of earlier sessions in two tries. It
first asks for sessions with the same `templateWorkoutId`. Only if that comes
back empty does it ask by `workoutId`. That was harmless as long as every
session of a workout carried the same template id, and in this trainee's data
they didn't.

The API stores no template id. `ScheduledWorkoutRequestDto` has no field for
it, so the app sends one with every session create and the server drops it.
All 33 of the trainee's Upper B sessions on the server have
`TemplateWorkoutId = null`. A session reaches a phone in one of two ways:

| How the phone has it | `template_workout_id` on the phone |
|---|---|
| Downloaded (sign-in, reinstall, another device) | null: the server has none to send |
| Made on the phone (plan create, Extend, a free-choice pick) | set to the workout's id |

The phone in this report ended up with a mix: older sessions downloaded, the
last two made on the phone. For the session in progress, the template-id
query found exactly one earlier session, the one with the swap. The list wasn't empty, so the
workout-id query never ran. The walk skipped that one session, as designed,
and ran out.

### Why only after a swap or a skip

Before the fix in §4a, the walk almost never had to look past the newest
earlier session. That session nearly always held the slot with sets in it,
and the lookup returned at once. A short list and a complete list gave the
same answer. Two things make the walk go further back:

- **a swap**, which §4a now skips on purpose;
- **a skipped exercise** (an entry with no sets), which the walk has always
  stepped over.

So the bug had been there since the fallback was written. §4a made it show up,
because a swap is the first thing that reliably sends the walk past the
newest session.

### Why the compiler and the tests had nothing to say

The existing tests built every session the same way: all with a template id,
or all without. Each of the two queries was correct on such data. The fallback
test ("finds an earlier session by workoutId when no template id is stored")
gave the template-id query nothing to find, so it took the fallback, the
one case where the fallback works. Nothing exercised a template-id query that
finds *some* sessions but not all. That is the only shape that fails, and it
is the shape a real phone gets into: the API drops the column, and no test of
the app can see that.

### The fix

One query, matching either id:

```dart
templateWorkoutId != null
    ? t.templateWorkoutId.equals(templateWorkoutId) | t.workoutId.equals(workoutId)
    : t.workoutId.equals(workoutId)
```

The walk after it is unchanged. The phone's data needs no repair, because
the list is now complete however each session was stored. Ordering by date,
excluding the session in progress and requiring completion are as before.

Not changed here, both still open:

- **The API still drops the template id.** Storing it needs the field on the
  request DTO and a server change of its own. With the lookup reading both ids
  it no longer decides what "previous" shows.
- **A swap is still not synced.** `override_exercise_id` is neither pushed
  nor pulled, and the API's `OverrideExerciseId` stays null. In the trainee's
  data, the swapped-in exercise's sets sit on the server under Triceps
  Pushdown (65 × 8 against 140 kg the week before). Session Review shows them
  that way, and so will any device that downloads that session.

### The lesson

A fallback that runs only when the first try finds *nothing* assumes the first
try is all or nothing. When the two keys can each cover part of the data, a
partial answer from the first key hides the rest. If either key can name a
row, ask with both at once.

And a fallback is tested on the data where it fires. Its failure is on the
data where it doesn't, so a test for it needs data where the first key
matches some rows and misses others.

### What is pinned

`test/gym/active_workout_dao_test.dart` adds two tests: the earlier session
was downloaded (no template id), and the most recent was made on the phone and either swapped
the exercise out or skipped it. Both find the downloaded session's sets, and
both fail against the two-query lookup.

## 8. The swap reaches the server

§7 ended with the swap never leaving the phone. A trainee who swapped Triceps
Pushdown for another exercise on 9 December had that exercise's sets, 65 × 8,
stored on the server under Triceps Pushdown. Session Review showed them as
the trainee's pushdowns. Any other device that downloaded the session showed
the same. That device would have shown the swapped-in exercise's sets as the
pushdowns' "previous", and the swapped-in exercise as having none.

### Why it never went

Every piece existed except the one that sends it. The phone had
`override_exercise_id` from the first version of the swap. The API had
`ScheduledWorkoutExercise.OverrideExerciseId`, returned it in every session
answer, and Session Review read it (`TrainerClientProgressService`). But
nothing *wrote* it. No request DTO carried it, and on the phone the column
was missing from the pushed columns in `sync_triggers.dart`. So a swap never
marked its entry dirty, the push never sent it, and the pull never read it.
Each side looked finished on its own terms, and the only place the two meet
is a request that didn't exist. `docs/logged-set-sync.md` is the same shape
of mistake (RPE on both sides, sent by neither): a column on both sides of
the API is half the change.

### What was added

| Where | What |
|---|---|
| API | `PUT api/ScheduledWorkout/exercises/{id}/override`, body `{ overrideExerciseId }`, null for the planned exercise |
| Phone, triggers | `override_exercise_id` is a pushed column, so a swap marks its entry `pendingUpdate` by itself |
| Phone, push | a dirty entry sends its note *and* its swap, then its log |
| Phone, link | an entry linked to the server's own (session create, exercise batch, pull) stays dirty when its swap differs, as for its note |
| Phone, pull | a clean entry takes the server's swap; a dirty one is held back; a new one is made with it |
| Phone, schema 52 | entries swapped before this were marked synced without being sent, so they are queued |

**Its own endpoint, not a field on the note's.** A shipped app sends
`{ notes }` on its own. If the swap rode on that request, a missing field and
"back to the planned exercise" would both arrive as null. A shipped app
saving a note would then clear a swap another device had sent. The rule
for an older client's missing field is that null means "leave it"
(`docs/logged-set-sync.md`), and here null already means something. A
separate request makes the absence impossible to misread.

**The exercise it names is checked like a workout's.** The API refuses only
an exercise that exists and belongs to another user, and only when the swap
changes. A built-in, the caller's own exercise, and an id the server doesn't
hold are stored as sent. This is `WorkoutRepository`'s rule, for
`WorkoutRepository`'s reasons (`docs/security-low-findings-data-chat-platform.md`
§2): a push the API refuses never leaves the phone.

**A swap to an exercise the server lacks waits.** A custom exercise made on
the phone and not pushed yet has an id the server doesn't hold. The entry
stays dirty and is skipped until the exercise is on the server
(`_exerciseServerId`). It is never sent as "no swap" in its place
(`docs/sync-architecture.md` §19). Its logged sets wait with it. They
belong to the swapped exercise, and sent without it they would be filed
under the planned one, the bug this section fixes.

**Schema 52 is not optional.** The pull now trusts a clean entry to match the
server. An entry swapped before this release is clean on the phone, swapped
there and unswapped on the server. Without the migration, the first pull would
"correct" it by clearing the swap, and the history in §4 would lose it. The
migration marks every clean, swapped entry `pendingUpdate` by hand, because
`onUpgrade` runs before the triggers are installed. The trainee's 9 December
session is one of these: it goes to the server on the first sync after the
update, and Session Review shows the right exercise from then on.

### What is still left

- A pulled swap that names an exercise this device has never seen (a custom
  exercise from another device that hasn't arrived, a built-in not linked
  yet) is not applied. It arrives with the session's next change. Marked
  `shortcut:` in `_localExerciseId`.
- The API still drops a session's template id (§7). It no longer decides
  anything on the phone.

### Why nothing said anything

The API's column was read and never written, and no test reads a column's
writers. The phone's column was written and never pushed, and before this
change the trigger list had no entry for it to be missing from. A sync gap
lives between a push map, a request DTO and a pull, and no single test of any
one of them can see it. The tests added here go through all three:
`sync_service_test.dart` (a swap made before the session synced is pushed
once it links; one to an unpushed exercise waits; one made elsewhere reaches
a clean entry, and so does going back), and the API's
`ForeignReferenceTests` and `SyncChangeTrackingTests` (another user's
exercise refused, every other reference stored, the session stamped, null
clears it).
