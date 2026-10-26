# How long a sync list may be

The sync pushes several things as lists: an exercise's logged sets, an exercise's
set templates, a workout's new exercises, a session's new exercises, a meal's
foods, and a plan's workouts. Until this change, none of those endpoints asked how
long the list was. The only limit was the size of the request body, and that is a
poor limit, because what costs the server is the number of items, not the number
of bytes.

This document explains what that cost, how the cap was chosen so the app never
runs into it, and why the rest of what the audit suggested was left out.

Line references are to the commit that introduces this document.

---

## 1. What an item costs

There are two kinds of list endpoint here, and they cost different things.

**Replaces.** `POST api/ScheduledWorkout/{id}/exercises/{we}/sets/batch` and
`POST api/Workout/exercises/{we}/sets/batch` delete the exercise's rows and store
the list in their place (`docs/sync-concurrent-runs.md` §3 explains why they have
to replace). One item becomes one stored row, one tracked entity and one response
DTO. The smallest item that binds is `{"setNumber":1}`, about 16 bytes. A 30 MB
body therefore holds close to two million of them. A local measurement stored
every one: 50,000 items took 21 s on in-memory SQLite, stored 50,000 rows, and
allocated about 20 KB per item. That is the amplification the audit (lead L20)
described. A single request could add millions of rows to one exercise, and every
later read of that exercise, including the trainer's Session Review, would have to
carry them.

**Per-item creates.** The workout-exercise batch, the session-exercise batch and
the foods batch run one create per item through `ClientIds.CreateOrResolveAsync`,
and every create saves on its own. The audit (lead L19) expected the number of
statements to grow quadratically. Measured, it doesn't. It is a flat four
statements per item (401 for 100 items, 16,001 for 4,000). The time does grow
faster than linearly, though: 1.9 s for 1,000 items and 23 s for 4,000. The
change tracker keeps every row the batch has made, and each save scans all of
them, so the n-th save scans n entries. The total is quadratic CPU, not
quadratic SQL.

Neither problem shows up in a type check or a test. Every test sends a list of
one to five items, and at that size both kinds of endpoint are cheap. A cost that
grows with input size is only visible to a test that varies the input size.

## 2. The cap, and why the app never reaches it

`BatchLimits.MaxItems` is **500**. Each of the seven list actions checks it right
after the caller is identified and before anything is read
(`WorkoutController`, `ScheduledWorkoutController`, `MealController`,
`WorkoutPlanController`). A longer list is answered
`400 {"error":"batch_too_large","max":500}`, and nothing is stored.

The cap had to be checked against the app before it was set, because a refusal
here does real damage. A dirty row that the API refuses never leaves the phone.
It goes again on every push and is refused every time (`docs/mobile-data-usage.md`).
So the question was: what is the longest list the Flutter sync really sends?

| Endpoint | What the app puts in the list (`lib/core/sync/`) | Largest real list |
|---|---|---|
| logged sets | one exercise's whole log, minus pending deletes (`session_sync.dart`, `_syncNewWorkoutSetsBatch`) | sets of one exercise in one session, tens at most |
| set templates | one exercise's whole prescription (`workout_sync.dart`, `_syncNewSetTemplatesBatch`) | the console caps this at 30 (`ClientWorkoutExerciseRequestDto.TargetReps`) |
| workout exercises | the workout's exercises not yet on the server (`_syncNewWorkoutExercisesBatch`) | the console caps a workout at 60 exercises |
| session exercises | the session's entries not yet on the server (`_syncSessionExercises`) | bounded by the workout's exercises |
| meal foods | the meal's whole food list (`nutrition_sync.dart`, `_upsertMealFoods`) | one meal is one category on one day: a few dozen foods |
| plan workouts (batch and PUT) | the plan's workouts | about a week's worth of days |

Each list belongs to one parent: one exercise, one workout, one meal, one plan.
None of them is a list of a whole account. So the realistic maximum is in the
tens, and the console's own limits (60 and 30) are the highest numbers any
current code path sets. A cap of 500 is about eight times the largest of those.

That made the choice between two options simple: **the cap sits above any real
value, and the app does not chunk.** For the two replace endpoints, chunking
would not even be possible. A replace that arrives in two parts deletes the first
part when the second arrives. For those, the cap is not a hint to split the list;
it is the largest log the server will keep. `AWholeLogOfExactlyTheCapIsStored`
pins that 500 is accepted and stored in full. Shipped builds send the same lists
in the same shape, so they are inside the cap too.

The trainee app sets no limit of its own on sets per exercise or foods per meal.
A user who really logged 501 foods to a single meal would have that meal refused
on every push. What it costs today: since §37 of `docs/sync-architecture.md`, a
dirty row that the pull skips no longer holds back the cursor, so the cost is that
one meal's sync plus a refused request on each push. The rest of the account is
not held back. If that ever becomes real, the fix is to chunk the foods upsert on
the device. That is safe there, because the upsert is idempotent per entry and
deletes nothing. Raising the cap would not fix it.

The tests are in `FitTracker.Api.Tests/BatchLimitTests.cs`.
`EveryBatchRefusesOneItemOverTheCapAndStoresNothing` sends 501 items to every
list action. Before this change it failed on the first one with a 200.

## 3. What was not done, and why

- **One `SaveChanges` per batch instead of one per item** (suggested by L19).
  The per-item save is what lets `ClientIds.CreateOrResolveAsync` catch a
  primary-key race on one item and resolve that item again
  (`docs/sync-architecture.md`, part two). Folding the saves together would mean
  redesigning that, on all three batches, to fix a cost the cap already bounds:
  at 500 items the quadratic term is about a quarter of what it is at 1,000.
- **Passing `RequestAborted` down to EF.** Every service and repository on these
  paths would have to change signature to take the token. With the cap, the
  longest batch runs for about a second, so a cancelled request saves very little.
- **A lower Kestrel body limit for non-upload routes** (suggested by L20). The
  global body limit and `Program.cs` belong to another audit bundle (E). The cap
  here applies after the body has been read and bound, so the bytes it takes to
  deliver 500 items are still bounded only by that limit. The two limits do
  different jobs. The body limit bounds memory spent on parsing. The item cap
  bounds the database work and the rows stored.
- **`[MaxLength]` on the action parameter.** ASP.NET Core does validate
  attributes on top-level parameters, and it would answer with a validation
  problem. The explicit check was chosen instead because the repository tests
  controllers by calling their actions directly, with no MVC pipeline. An
  attribute would be invisible to those tests, and so the test could not show
  the endpoint refusing anything.
- **The nutrient-pin lists** (`PUT …/nutrient-pins`). They also take a
  `List<string>`, but every key is checked against a fixed catalogue, and they
  are not sync batches. They are out of scope here.

## 4. The rule it leaves

> A list endpoint's cost is set by its item count, so its limit is an item count.
> Choose that limit from the largest list a real client builds, not from a round
> number. Then decide in writing whether the client splits its list or the cap
> sits above anything it sends. A replace can't be split, so its cap is the
> largest list the server will keep.

A new list endpoint calls
`if (list.Count > BatchLimits.MaxItems) return BatchLimits.TooLarge();` before
anything else. If its real lists could approach 500, it needs its own number and
its own row in the table in §2.
