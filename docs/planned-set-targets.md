# Planned set targets: a weight in the plan, and a workout that offers the plan without logging it

A walkthrough of issue #256 — "the plan editor has no weight field and the
planned reps are not prefilled in the workout" — what was actually missing,
why the obvious way to prefill would have written a false training log, how a
new column was carried across both sides of the API, and the rules it leaves
behind. Written to be read on its own.

Line references are to the commit that introduced this document.

---

## 1. What was reported

Two testers, one on Android and one on iOS, said the same three things:

1. A set in the plan has only *Target Reps*. There is nowhere to say "60 kg".
2. In the workout, the planned 8 reps are not there. The reps field shows `0`.
3. The weight typed into set 1 is not carried to set 2.

The first is a missing column. The second and third are about what an empty
input in the active workout shows, and that turns out to be the interesting
part, because the obvious fix is wrong in a way that nothing would report.

## 2. What a planned set was

A plan's workout holds exercises (`WorkoutExerciseTable` / `WorkoutExercise`),
and each exercise holds its prescription: one `WorkoutSetTemplate` row per set,
with a set number, a position and `TargetReps`, a string so it can hold "8-12".
That was the whole of a planned set, on the device and on the server alike.

Three screens write it:

| Screen | Where | What it edits |
|---|---|---|
| Plan wizard, a day's exercises | `create_view.dart`, `_ExerciseCard` | one *Target Reps* field per set |
| Editing one workout | `edit_single_view.dart`, `_editSet` | a dialog with *Target Reps* |
| Plan overview | `edit_view.dart`, `_editSet` | a dialog with Reps, Weight and Unit |

The third looks like it already had a weight. It doesn't: `_buildExerciseTile`,
the only thing that opens that dialog, is never called, and if it were, its
values would be dropped, because `WorkoutDao.saveCompleteWorkout` builds the
prescription from `targetReps` alone. It is dead code with a convincing
surface, and it is left as it was (§7).

## 3. Prefilled, but not logged

### 3a. What "done" means in the active workout

The obvious reading of "prefill the planned reps" is to put `8` into the reps
field. Before choosing that, the question is what the active workout takes to
mean that a set was done. The answer is in `_setsToStore`
(`active_workout_view.dart`):

```dart
if (weight != null || reps != null) {
  sets.add(LoggedSetInput(setNumber: template.setNumber, ...));
}
```

**A set whose weight or reps field holds text is a logged set.** There is no
separate "done" tick. And the fields exist for every planned set from the
moment the workout opens: `_loadWorkoutData` creates a controller for each
set's weight, reps and RPE, so the summary can show every exercise after the
app was killed mid-workout. Every save reads all of them — the debounced save
after typing, leaving a set, leaving the app (`didChangeAppLifecycleState`),
and *Finish*, which saves every exercise in turn.

So if the planned values were written into the fields, the first save would
log the whole plan as performed: every set of every exercise, at exactly the
planned reps and weight, whether the user did them or not. A user who stopped
after two exercises would have a complete session in their history. Their
volume chart, their personal bests and their trainer's Session Review would all
read it as real.

Nothing would report that. The values type-check, the save succeeds, and a
test that types into a field and checks what was stored passes either way. The
only symptom is a training log that is wrong in the most plausible-looking way
possible: it matches the plan.

### 3b. A hint, and a tap that takes it

So the plan's values are **offered, never written**:

- An empty field's hint is the plan's value for that set (`_suggestion`). The
  weight field shows `82,5` where it showed `0,0`; the reps field shows `8`, or
  `8 - 12`, where it showed `0`. A hint is grey, and it is not text, so
  `_setsToStore` doesn't see it.
- **A tap on an empty field takes its hint** (`_takeSuggestion`), selected, so
  that typing replaces it. Tapping weight and then reps, then *Next Set*, logs
  the set as planned in three taps without typing. A user who did 6 reps taps
  the field and types 6.
- A rep range is a hint only. "8 - 12" names no one number to take, and the
  reps field accepts digits only.

The tap is the line between "the plan says" and "I did". It is an act on that
set's own input, which a save, a lifecycle event or *Finish* is not.

The rejected alternative was to let *Next Set* log an empty set as planned. That
is how some apps' tick works, but *Next Set* here has always also been how a set
is skipped, and the set rows above it are another way to move. Giving it a
second meaning would turn every skipped set into a logged one for anyone who
learned the app before this change.

### 3c. The weight from the set before

With no planned weight, the hint falls back to what the set before it holds in
this workout: type 100 in set 1, and set 2's empty weight field offers 100. The
same rule applies to reps when the plan names none. It is the same hint, taken
the same way, so it logs nothing either.

It reads what is in the earlier field, not what the database holds, because
that is what the user is looking at and it is never more than a set behind.

### 3d. A review shows what was logged

`ActiveWorkoutScreen(isReadOnly: true)` is how a finished session is reviewed.
It offers nothing: a grey `8` in a set nobody logged would read as a logged 8.

## 4. The column, hop by hop

`docs/logged-set-sync.md` §7 is the rule this follows: *a column on both sides
of the API is half the change*, and the other half is code that nothing asks
for. Here is every hop for `target_weight` / `TargetWeight`:

| Hop | Where |
|---|---|
| Device column | `WorkoutSetTemplateTable.targetWeight`, `REAL`, nullable — schema **54**, `if (from < 54)` |
| Marks the exercise dirty | `sync_triggers.dart`, the set-template `_OwnedList`'s `pushed` list |
| Device → server | `WorkoutLimits.setTemplateBody`, the batch body `_syncNewSetTemplatesBatch` sends |
| Server column | `WorkoutSetTemplate.TargetWeight`, `double?` — migration `WorkoutSetTemplateTargetWeight` |
| Request DTO | `WorkoutSetTemplateRequestDto.TargetWeight`, `[Range(0, 2000)]` |
| Server writes | `WorkoutService.ToSetTemplates` (the batch), `AddSetTemplateAsync`, `WorkoutRepository.UpdateSetTemplateAsync` |
| Server answers | `WorkoutService.ToSetTemplateDto` → `WorkoutSetTemplateResponseDto.TargetWeight` |
| Server → device | `_applyServerWorkout` and `_replaceLocalSetTemplates` in `workout_sync.dart`, both inserts |
| The editors | `TargetWeightField`, in the wizard's `_ExerciseCard` and `edit_single_view`'s dialog |
| The editors' save | `WorkoutSet.targetWeight` → `saveCompleteWorkout`'s prescription |

Two of these are worth a closer look.

**`saveCompleteWorkout` compares before it rewrites.** It rebuilds an
exercise's templates only when the prescription differs from what is stored,
because rewriting them marks the exercise for pushing. The comparison was a
tuple of set number, reps and position. Had the weight been added to the insert
and not to the tuple, changing only a set's weight would compare equal, skip
the rewrite, and the edit would vanish when the screen closed. No error, no
dirty row, nothing to push. It is the shape `docs/workout-exercise-order.md`
recorded for exercise order: a write that decides "nothing changed" by looking
at fewer columns than it stores.

**The schema bump.** A new column on an existing table needs an `ALTER TABLE`,
and `onUpgrade` only runs on an installed app when `schemaVersion` moves. A test
that opens a fresh database takes `onCreate` and has the column either way, so
an unbumped version passes every test and crashes every upgraded phone on the
first query that names the column. There is nothing to heal: no build before
this could set a target, so the server holds none this device missed, and
neither a `sync_refetch` entry nor a re-queue is needed.

The generated code was made as `docs/trainer-body-measurements.md` §10
describes: `build_runner` doesn't run on the locked analyzer, so drift and its
generator were upgraded for one run, only `app_database.g.dart` was kept, and
`pubspec.lock` was restored.

## 5. Null is a value

The first instinct for a field older clients don't send is the one
`docs/logged-set-sync.md` §4a gives: make it nullable on the request and let
null mean "leave it". That doesn't work here, for the reason it didn't work
for RPE: **null is a real answer**. A user who clears a target weight sends
null, and that has to clear it. There is no way to tell "cleared" from "an old
build that has never heard of the field".

So the request's value is stored as sent, and two writers that don't know the
field had to be looked at:

- **An older app.** The set-template batch replaces the exercise's whole
  prescription. An older build that edits a prescription (it only sends one
  when the reps, the count or the order changed) clears that exercise's target
  weights. That is accepted: it takes two devices, one not yet updated, editing
  the same exercise, and it stops when the old one updates. The cost is
  re-typing a weight, and nothing logged is touched.
- **The Trainer Console.** This one is not acceptable, because it isn't rare.
  The Workout Builder saves a client's workout by replacing each kept
  exercise's prescription from its own DTO, which has no weights. Every console
  save of a day would have cleared every weight the client had planned on it.
  `TrainerWorkoutBuilderService.ApplyExercisePrescriptionAsync` now carries the
  stored weights onto a kept entry by set number. A set number is an ordinal —
  two templates numbered 2 are by definition the same set, which is what
  `_collapseDuplicateSetTemplates` already relies on — so this is an identity,
  not a guess. An entry the trainer swapped for another exercise starts
  without weights, as it starts without history.

The general point: **when a field joins a list that is written by replacement,
every writer of that list is now a writer of the field**, including the ones
that have never heard of it. The type system can't help, because "not
assigned" is a legal null.

## 6. Limits

The API takes `[0, 2000]`, the range of a logged set's weight. The editors take
an empty field as "no target" and refuse 0 and anything over 2000 out loud,
under the field, as it is typed (`WorkoutLimits.parseTargetWeight`, one parser
for both editors). The edit dialog's *Save* doesn't close while the field says
no. The wizard has no save of its own for a day — leaving the screen keeps the
day — so there the refused value is simply not a target, and the field goes on
saying so until it is fixed or cleared. The push body clamps into the API's
range as `WorkoutLimits.requestBody` does for a workout, so a value from a
future bug can't be refused on every push for ever
(`docs/mobile-data-usage.md`).

The target is kilograms, because the active workout shows and logs kilograms.

## 7. What is deliberately not here

- **The console doesn't show or edit target weights.** Session Review's
  "prescribed" column and the Workout Builder would each need their own DTO
  field and screen work. The comments that said the schema had no target weight
  (`PrescribedSetsDto`, `trainer_console_models.dart`) now say it isn't sent
  yet. A programme assigned from the library starts without weights, as it is a
  new copy.
- **`edit_view.dart`'s set dialog** (§2) stays dead. Wiring it up is a separate
  change, and deleting it is one too.
- **A "done" tick per set.** It would make "done" explicit and let the plan be
  written into the fields. It is a change to how every set is logged, not to how
  a plan is offered.

## 8. The rules it leaves behind

- **Before you prefill an input, find out what the input's text means.** In the
  active workout, text is the log. A value the user didn't enter goes in the
  hint, and becomes text only by their act on that field.
- **A comparison that decides whether to write must look at every column the
  write stores.** Otherwise an edit to the column it skips is silently dropped.
- **A field in a list written by replacement belongs to every writer of the
  list.** A writer that doesn't know the field clears it, unless it carries
  what is stored.
- And the rule this repeats from `docs/logged-set-sync.md`: a column on both
  sides is a column, a migration, a push, a pull and three server mappings, and
  only the first two fail if you forget them.

## 9. Tests

| Test | Pins |
|---|---|
| `test/gym/planned_set_targets_test.dart` › *a planned set logs nothing until its fields are tapped* | §3a–b: an untouched planned set stores nothing; a tap on each field takes the plan's weight and reps |
| › *with no planned weight, set 2 offers the weight of set 1* | §3c |
| `sync_service_test` › *a planned set's target weight* › *arrives on pull, and an edit to it is pushed* | §4: both directions, and that an edit to the weight alone dirties the exercise |
| `TrainerWorkoutBuilderTests.ATrainersEditKeepsTheTargetWeightsTheClientPlanned` | §5: the console's replace carries the client's weights by set number; a new set has none |

No migration test: the upgrade replays were removed in the November 2026 cut
(`docs/testing-guidelines.md` §3d), and 54 only adds a nullable column.
