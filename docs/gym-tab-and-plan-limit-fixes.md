# Gym tab and plan-limit fixes (issues #155, #154, #153, #24, #23, #146)

> **Note (2026-11-16):** `completed_workout_view_scroll_test`, `edit_single_workout_test` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

Six open issues were worked through in November 2026. Two were bugs in the
trainee app and are fixed here. One asked for a gate on something that turned out
not to exist. Two were eight months old: one of those was fixed long ago and now
has a test, the other can't be reproduced. The last was a feature request that had
already been delivered. Each has its own section, with what was checked.

Line numbers refer to the commit that adds this document.

| Issue | Outcome |
| --- | --- |
| #155 plan editor's add button skips the one-plan limit | Fixed (§1) |
| #154 CSV import skips the one-plan limit | No import makes a plan; pinned by a test (§2) |
| #153 kept sessions hidden on the Gym tab | Fixed (§3) |
| #24 "+1 set" hits every exercise | Already fixed in March/April; test added (§4) |
| #23 completed view scrolls down on app switch | Not reproducible; test pins today's behaviour (§5) |
| #146 trainer sets the plan's dates | Already delivered by plan schedules (§6) |

## 1. #155: three buttons made a plan, one of them asked first

A free account may keep one plan of its own. A plan a trainer assigned doesn't
count (`docs/trainer-plan-schedules.md` §9). The rule was written inline in the
workouts list's Import Options sheet, as `!hasPremium && planCount >= 1`, four
times in one method: for the icon colour, the lock, the subtitle and the tap.

Two other buttons make a plan and asked nothing:

- the plan editor's floating add button (`edit_view.dart`, `_createNewWorkoutPlan`),
  which the issue names. It is only shown when the editor lists every plan, and
  today that only happens when the plan it was opened for has gone;
- the Gym tab's own add button, whose **New workout** entry opens the same
  `CreateWorkoutView` as the gated entry in the list
  (`scheduled_workouts_view.dart:365`). The issue doesn't mention it. It was found
  by searching for every caller of `CreateWorkoutView` and every insert into
  `workout_plan_table`, which is the search to run when a rule guards an action
  and not a screen. This was the easy way round the limit: it is the first button
  on the tab.

The rule now lives in `lib/feature/premium/plan_limit.dart`, in two parts.
`freePlanLimitReached` is the rule itself, a pure function of "has Premium" and
"how many plans of their own". `mayCreatePlan(context)` is what a button calls
before it opens anything: it counts the user's own plans, and at the limit it
opens the paywall through the existing `openPaywall` and answers false. The list's
sheet still needs the rule synchronously to draw its lock, so it calls
`freePlanLimitReached` for that and `mayCreatePlan` for the tap.

`mayCreatePlan` counts from the database and not from `WorkoutProvider.plans`. The
provider's list is only as fresh as the last screen that loaded it, and on the Gym
tab nothing has to have loaded it at all. An empty list would have read as "no
plans yet" and let the user through. A guard that reads a cache is only as good as
the cache's worst moment.

**Why nothing caught it.** No type connects "this button inserts a plan" to "this
rule must be asked first". Each screen compiled and worked. The existing test
(`coach_plan_screens_test.dart`) checked the one entry that had the rule. A limit
checked at one entry point is a property of that entry point, not of the action.

**Tests.** `the one-plan limit` group in `test/gym/coach_plan_screens_test.dart`:
the editor's add button shows the paywall at the limit, a trainer's plan doesn't
use the limit up, Premium has none. The Gym tab entry calls the same function and
has no widget test of its own.

**Not done.** The check sits in the UI, like the one it copies. The API has no
one-plan limit, so a modified client can still make two. That was true before and
is a separate decision.

## 2. #154: the import that doesn't make a plan

The issue says the CSV import in the same sheet lets a free account "import a
second plan", and asks for the same gate or a decision that import is exempt.

The sheet has two import entries. Neither makes a plan:

| Entry | Runs | Writes |
| --- | --- | --- |
| Import FitNotes | `WorkoutDao.importFitNotesCsv` | exercises, workouts, completed sessions and their sets. No `workout_plan_table` row. |
| Import options (CSV) | `CsvWorkoutImporter.importExercises` | exercises only. |

There is a third piece of code, `WorkoutDao.importCsvWorkouts(createPlan: true)`,
which does insert a plan. Nothing calls it: `grep -rn "importCsvWorkouts(" lib
test` finds only its definition. The issue was most likely written from reading
that method, not from pressing the button.

So there is nothing to gate. Putting the paywall in front of the imports would
have taken a free feature away to close a hole that isn't there. Nothing in the
import path changed. A test (`neither import in the sheet makes a plan`) runs both
imports and expects the plan table to stay empty. If an import ever starts making
plans, that test fails, and its comment says what to do: ask `mayCreatePlan`.
`importCsvWorkouts` was left alone; removing dead code was not part of this work.

The lesson is about reading an issue: **"the same gate on the import path" is a
proposed fix, and the bug behind it has to be confirmed first.** Here the bug was
a method name.

## 3. #153: a trained session disappeared with its plan

Deleting a plan keeps every session the user trained
(`WorkoutPlanDao.deletePlanKeepingHistory`). The Gym tab then stopped showing
them. The data was intact, and the dashboard, Progress and the trainer's console
all still counted the session. Only the place the user looks for it by date had
lost it.

Two filters did it, both in Dart, both after the query had already returned the
row:

- the day list: `ScheduleWorkoutProvider` kept only sessions whose
  `workoutPlanId` equalled the active plan's id;
- the calendar: `getWorkoutColorSummariesForMonth` skipped every row whose plan
  wasn't the active one.

A kept session points at a plan marked for deletion until the delete is pushed,
and at no plan afterwards. Neither is the active plan. The same filter hid the
history of a plan the user had simply switched away from, which the issue doesn't
mention and which is the same bug.

The app already had the right rule, and had it twice. The server's
`ScheduledWorkoutRepository.InCurrentProgramme` and the device's
`_trainingSessions` both say a session belongs to the current programme when it
has no plan, or its plan is active, or the user did something with it (completed,
skipped, logged a set). The Gym tab was a third reader with a rule of its own.

The fix moves that rule into one SQL fragment in `ScheduledWorkoutDao`,
`_inCurrentProgramme` (line 86), and uses it in three queries: the training-day
query it was lifted from, the calendar, and the day list. The two Dart filters
are gone.

Three decisions aren't visible in the diff.

**The training-day rule did not change.** `_trainingSessions` uses the fragment
it used to spell out, and `test/nutrition/training_day_test.dart` passes
untouched. What counts as a training day is mirrored by the server
(`docs/trainer-nutrition-targets.md` §4), so changing it here would have moved a
disagreement to phone versus console.

**"No active plan shows everything" was kept.** Before, with no active plan, the
Gym tab listed every session. The current-programme rule alone would hide the
untrained sessions of inactive plans in that state. That may even be right, but
nobody asked for it, so the Gym tab's fragment, `_onGymTab`, is the
current-programme rule *or* "no plan is active". The fix adds rows that were
wrongly hidden and takes none away.

**A skipped session of a plan the user left now shows too.** That follows from
using the shared rule, where a skip is something the user did. It was accepted
over writing a fourth variant.

A narrower fix was possible: let through sessions whose plan id is null. It would
have missed the session between the delete and its push, when the plan row still
exists, and it would have been a third rule.

**Why nothing caught it.** Each query was correct for what it asked. The filter
was applied after the query, in a `.then` on another query, in a provider with no
test. And the feature that broke it, keeping history when a plan is deleted, was
added later and tested on its own terms: the rows survive. Nobody asked whether
the screens that list those rows still could. **When a write starts keeping rows
it used to delete, every reader that filtered them out by accident needs a
look.**

**Tests.** `test/gym/gym_tab_sessions_test.dart`, against the two DAO reads the
tab uses: a trained session stays listed before and after the plan's delete is
pushed; a trained session of a plan the user left stays; an untrained one stays
hidden; the active plan's and the no-active-plan cases are as before.

## 4. #24: "+1 set" applied to every exercise (already fixed)

A tester reported on 30 March 2026 that while editing a training day ("Lower 2"),
adding a set to one exercise added it to all, and that removing a set or an
exercise did the same.

The screen is the day editor, `EditSingleWorkoutView`
(`edit_single_view.dart`). It edits a copy of the workout in memory and writes it
on Save. On 23 March its three handlers matched by id:

```dart
if (e.id == exercise.id) { … }                       // add a set
exercises.where((e) => e.id != exercise.id)          // remove the exercise
exercise.sets.any((s) => s.id == set.id)             // remove a set
```

An exercise picked from the sheet has no id until the day is saved, and neither
does a set added on this screen. `null == null` is true, so each handler matched
every exercise, or every set, added since the last save. That fits the report
exactly: "I can pick the exercises normally. As soon as I tap +1 set…"

It was fixed in two commits, neither of which mentions the issue:

| Commit | Date | Change |
| --- | --- | --- |
| `1bbb20e` | 2026-03-29 | remove-set matches with `identical(s, set)` |
| `3cbb696` | 2026-04-26 | add-set and remove-exercise match with `identical(e, exercise)` |

Today's code is at `edit_single_view.dart:322`, `:339` and `:353`. Identity is
the right key here because the screen holds the only copy of these objects and
passes the same instance to the handler that it drew.

`edit_view.dart` still has id-matching handlers (`_addSetToExercise` and its
neighbours). They are unreachable: the analyzer reports `_buildExerciseTile`, the
only widget that calls them, as unreferenced. They also only ever saw rows loaded
from the database, which have ids. They were left alone.

**Evidence that it is fixed.** `test/gym/edit_single_workout_test.dart` picks two
exercises from the real sheet, so neither has an id, then adds a set to one,
removes a set from one, and removes one exercise, checking the other each time.
With `identical(e, exercise)` put back to `e.id == exercise.id` the test fails at
its first check ("1 Sets" not found on the second exercise). With today's code it
passes.

The lesson is the one `docs/sync-architecture.md` states for the sync: **a row
that hasn't been saved has no id, and "no id" is not an identity.** Comparing two
nullable ids with `==` is a comparison that is true for every new row at once.

## 5. #23: the completed view scrolled down on app switch (not reproduced)

The same tester, the same day: after finishing a workout and pressing "Ansicht"
(View), the screen scrolled to the bottom by itself when they switched apps by
swiping up.

**The path today.** "View" is `l10n.viewLabel` on a completed session's card
(`scheduled_workouts_view.dart:657`). It calls `_viewCompletedWorkout` (`:871`),
which pushes `ActiveWorkoutScreen(isReadOnly: true)`. That builds
`_buildWorkoutOverview` (`active_workout_view.dart:1113`): a
`SingleChildScrollView` of cards holding `Text` only.

**What was checked on that screen.**

- No `ScrollController`, `animateTo`, `jumpTo` or `ensureVisible` anywhere in the
  file.
- `didChangeAppLifecycleState` (`:145`) does nothing when `isReadOnly`.
- The overview has no text field, so nothing can hold focus and be scrolled into
  view when the insets change. That is the usual cause of a scroll on app switch:
  a focused field calls `showOnScreen` when the view's metrics change.
- `_loadWorkoutData` is called once, from `initState`. The overview watches no
  provider, so the sync that `HomeScreen` starts on resume (`main.dart:912`)
  doesn't rebuild it, and no key on it changes.

**What was checked in history.** The file as it was on 23 March (`e8f28c2`) and
on 30 March (`5eb87ac`) already had the same static overview, under a comment
"FIX #2: Show overview for read-only (completed) workouts". That number comes
from an older list, not from this issue, but it shows that the read-only view had
once been the set-by-set screen, which does have text fields. No commit message
between March and now mentions this scroll (`git log -i --grep=scroll`,
`--grep="read-only"`, `--grep=overview` were read). So one of two things is true,
and the evidence doesn't say which: the tester's build was older than the
overview and the bug was the focused-field scroll, fixed before the repository's
history begins; or the cause is something a widget test can't show, such as the
OS restoring the activity.

**What was added.** `test/gym/completed_workout_view_scroll_test.dart` opens the
read-only view on a workout long enough to scroll, scrolls to 120 px, drives the
lifecycle through inactive, hidden, paused and back to resumed, changes the bottom
inset and restores it, and expects the offset to be 120 and no text field to hold
focus. It passes. It pins what the screen does now and would catch a text field
or a resume handler added to the overview later.

**What this is not.** It is not proof on a phone. The test can't swipe up on a
real Android device, and nobody has. The issue should be closed only after
someone tries it on a current build.

## 6. #146: the trainer sets the plan's dates (already delivered)

The request: when a trainer creates a workout for a client, from the library or
for that one client, they should be able to set the order of the workouts on
dates, or let the client choose their training days.

Plan schedules deliver this (`docs/trainer-plan-schedules.md`). "Let the client
choose" is **Free choice**; "set the order on dates" is a **Cycle**: a repeating
list of slots, each one of the plan's days or a rest day, laid from a start date
for a number of weeks.

| Part of the request | Where |
| --- | --- |
| Free choice or Cycle, one editor | `plan_schedule_editor.dart:262` (`SegmentedButton`), start day `:277`, weeks `:312` |
| At assign from the library, per client | `assign_programme_sheet.dart:84` opens the editor per client, `:96` copies one schedule to the other ticked clients; `AssignProgrammeRequestDto.Schedule` (`TrainerProgrammeDtos.cs:99`, null = Free choice); the sessions are laid in the copy's own save (`TrainerProgrammeService.LayCycle`, `:251`) |
| From a programme inside the Workout Builder | `workout_builder_screen.dart:368` |
| At custom plan create | `workout_builder_screen.dart:455` (mode, start, length in `_CreatePlanForm`); `WorkoutBuilderProvider.createPlan(schedule:)` (`:831`) |
| Changing it later | `workout_builder_screen.dart:1294` (`_change`), `PUT {clientId}/workout-plans/{planId}/schedule` (`TrainerConsoleController.cs:307`), `WorkoutPlanRepository.SetScheduleAsync` (`:113`); Extend at `TrainerConsoleController.cs:317` |
| The client can't undo it | the phone's push never writes a trainer plan's schedule fields (`WorkoutPlanRepository.cs:324`), and the trainee's editor hides the Free-choice switch (`edit_view.dart:342`) |

One thing behaves differently from what the request might assume. A custom plan
has no days when it is created, so its Cycle can't be laid out in the create
form. It is stored as a Cycle with no slots and its card offers **Set cycle** once
days exist (`docs/trainer-plan-schedules.md` §2). That is a consequence of the
order the plan is built in, and nothing is missing. No code changed for this
issue.

## 7. What the six have in common

Three of the six issues described code that had moved on: #154 a method nobody
calls, #24 a comparison replaced seven months earlier, #146 a feature built since.
The cheap part of each was the fix. The expensive part was finding out whether
there was anything to fix, and the tools for that were plain: search for every
caller, read the file as it was on the day the issue was written, and put the old
line back to see a test fail.

The two real bugs share a shape as well. In both, a rule existed and was correct,
and a second place did the same job without it: a second button that makes a plan,
a second reader that decides which sessions are current. Neither needed a new
rule. Both needed the existing one to be reachable from one name.
