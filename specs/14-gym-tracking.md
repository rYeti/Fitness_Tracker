# Gym tracking — spec

Prefix `GYM` · Status: as-built 2026-11-22 · Code: app `lib/feature/gym_tracking/`, `lib/core/models/`, `lib/core/workouts/`, `lib/core/seed_exercises*.dart`, `lib/core/database/daos/{exercise,workout,workout_plan,scheduled_workout,scheduled_workout_exercise,workout_set_template}_dao.dart`, `lib/core/services/plan_end_reminder.dart`; API `Controllers/{Exercise,Workout,WorkoutPlan,WorkoutPlanTemplate,ScheduledWorkout}Controller.cs`, `Repositories/CycleCalendar.cs`, `Repositories/{WorkoutPlan,ScheduledWorkout}Repository.cs`

## 1. Purpose
A trainee builds or receives workouts and plans, sees which session is due on which day, logs
sets in an active workout with rest timer and personal bests, and keeps an exercise library.

## 2. Scope
In: the exercise catalogue and custom exercises, workouts (days) and their set templates,
plans and their schedules (trainee side), scheduled sessions, the active workout and logged
sets, personal bests, the CSV/FitNotes import, the plan-running-out banner and reminder.
Out: trainer-built plans and programmes (`BUILD`), demo videos (`DEMO`), charts (`PROG`).

## 3. Domain model
- **Exercise** `(Id, Name, NameDe, Description, DescriptionDe, Type, TargetMuscleGroups,
  ImageUrl, IsCustom, UserId?, SourceExerciseId?)`. Built-ins are seeded
  (`kExerciseSeedVersion`, German from `tool/translations_de.json`); custom ones are synced.
- **Workout** (a training day) `(Name, Description, Difficulty, EstimatedDurationMinutes,
  Color, AssignedByTrainerId)` → **WorkoutExercise** `(ExerciseId, OrderPosition, Notes,
  SupersetGroupId, RemovedAt)` → **WorkoutSetTemplate** `(SetNumber, TargetReps,
  OrderPosition)`. A removed exercise is retired (`RemovedAt`; device `sync_status` 4).
- **WorkoutPlan** `(Name, StartDate, IsActive, CyclePatternJson, IsFreeChoice, DurationDays?,
  AssignedByTrainerId)` ↔ workouts via **WorkoutPlanWorkout**.
- **ScheduledWorkout** (session) `(WorkoutId, WorkoutPlanId?, ScheduledDate, IsCompleted,
  IsSkipped, Notes)` → **ScheduledWorkoutExercise** `(WorkoutExerciseId, IsCompleted, Notes,
  OverrideExerciseId)` → **WorkoutSet** `(SetNumber, Reps, Weight, WeightUnit,
  DurationSeconds, Rpe, SetType: normal|warmup|dropset|failure, Side: both|left|right,
  IsCompleted, Notes)`.
- **Rest day**: a workout with no live (unretired) exercise — never a name.

## 4. Requirements

**Exercises**
- GYM-R1 A new `kExerciseSeedVersion` SHALL replace the text of installed built-ins
  (`_refreshTranslations`), not only fill gaps.
- GYM-R2 The localised name SHALL go through `localizedExerciseText` (blank = missing); a blank
  German name SHALL be pushed as null and stored as null.
- GYM-R3 Muscle groups SHALL be parsed with `parseMuscleGroups`, which never throws.
- GYM-R4 `ImageUrl` SHALL hold a key `catalogue/<id>`; only keys matching
  `^catalogue/[A-Za-z0-9_-]+$` SHALL be fetched, from `FORGE_MEDIA_URL` (empty = no pictures);
  a failed picture collapses its slot silently; device copies SHALL be checked for the JPEG
  end marker.
- GYM-R5 The CSV importer SHALL import exercises only (the Exercise column); it SHALL NOT make a
  plan.

**Workouts and plans**
- GYM-R6 Every plan-creating entry SHALL ask `mayCreatePlan` first (`PREM-R9`); a free user may
  own 1 self-made plan; trainer-assigned plans don't count.
- GYM-R7 A plan's schedule SHALL be Free choice (Pro) or a Cycle; durations 4/8/12 weeks free,
  26/52 weeks Pro.
- GYM-R8 A trainee plan's cycle slots SHALL be workout names in the app's own format (never
  parsed by the console); a day's slot SHALL be `(day − StartDate) mod slotCount`, so a
  postponed session never shifts the pattern.
- GYM-R9 WHILE a plan is a trainer's (`assigned_by_trainer`), the trainee editor SHALL hide the
  Free-choice switch and the delete, and the client's push SHALL NOT write its four schedule
  fields.
- GYM-R10 Saving a workout SHALL promote changed rows `synced → pendingUpdate`, including
  reordered positions; listings order by `orderPosition` then `id`.
- GYM-R11 Swapping an exercise SHALL retire the old `WorkoutExercise` (kept so logged history
  links), never delete it.
- GYM-R12 The workout push body SHALL be `WorkoutLimits.requestBody` (a 0-minute rest day was
  refused on every push).

**Gym tab**
- GYM-R13 The calendar and day list SHALL read sessions through the DAO's `_onGymTab` (the
  current-programme rule, or everything when no plan is active), never a Dart filter after the
  query; the day list's watch SHALL include the set table.
- GYM-R14 A session SHALL be completed, skipped or neither; completed wins, enforced at every
  write on both sides and read completed-first.
- GYM-R15 A session the user trained SHALL survive deleting its plan.

**Active workout**
- GYM-R16 Leaving a set SHALL save it first (`_saveBeforeLeavingSet`), before the inputs
  switch controllers; saves SHALL queue (`_saveQueue`) and replace the exercise's sets inside
  one transaction.
- GYM-R17 Every save SHALL send the exercise's whole log (`SYNC-R11`).
- GYM-R18 Weight, reps and RPE inputs SHALL use numeric keyboards with real-world bounds;
  weight and reps SHALL stay above the action panel on a 390×844 phone.
- GYM-R19 WHERE the user has Pro, the screen SHALL show two separate PBs: the all-time best for
  the exercise (any workout) and the best within the session's plan (null plan = its own
  scope); a weight is tied to its reps (best set, not two `MAX()`s). Free users see neither.
- GYM-R20 The rest timer SHALL be Pro (Settings switch behind `PremiumGate`).
- GYM-R21 A note on a session exercise SHALL sync to the trainer (`notes` is pushed).

**Running out**
- GYM-R22 A user's own Cycle SHALL be *running out* 7 days before its last scheduled session
  (`planRunOut`, calendar days only); the Gym tab SHALL show a banner and one reminder SHALL be
  armed from the database (`armPlanEndReminder`).
- GYM-R23 Extend SHALL be free, an absolute target that only adds, never into the past, laid out
  by calendar position (`DateTime(y, m, d + i)`, never `Duration(days:)`).

## 5. Invariants
- GYM-I1 History tables record what was true then; reading them as the present broke Session
  Review three ways (`docs/trainer-session-review.md`).
- GYM-I2 Two taps of "Next Set" ran two delete-then-inserts and logged each set twice
  (`docs/test-phone-findings-2026-10.md` §8).
- GYM-I3 A reorder that didn't dirty rows was undone by the next pull
  (`docs/workout-exercise-order.md`).

## 6. Interfaces
`api/Exercise` (`AllExercises`, `UserExercise` CRUD), `api/Workout` (CRUD, exercises, set
templates, batches), `api/WorkoutPlan` (CRUD, `{planId}/workouts` add/batch/replace/remove),
`api/WorkoutPlanTemplate` (built-ins, `TrainerId == null`), `api/ScheduledWorkout` (CRUD,
exercise batch, sets, set batch, notes, complete). Screens: `GymTrackingScreen`,
`ScheduledWorkoutsView`, `ActiveWorkoutView`, `CreateView`, `EditView`, `EditSingleView`,
`WorkoutsListView`, `ExerciseManagementScreen`, `CsvImportScreen`, `FitnotesImportView`.

## 7. Non-functional
- Works fully offline; the catalogue fetch follows `SYNC-R22`.

## 8. Acceptance criteria
- Given a Cycle of A/B/Rest starting Monday and Tuesday's session postponed to Wednesday,
  Thursday is still Rest (GYM-R8).
- Given an exercise swapped out of a workout with logged sets, Session Review still shows those
  sets under the old exercise (GYM-R11).
- Given a session marked both completed and skipped by two devices, it reads completed
  (GYM-R14).
- Given rapid double "Next Set", each set is stored once (GYM-R16).

## 9. Open questions
- Q-GYM-1 The CSV importer accepts Week/Day/Workout/Sets/Reps columns but ignores them. Should
  it build workouts (subject to `mayCreatePlan`), or stay exercise-only?
- Q-GYM-2 What does the FitNotes import create — sessions with history? It isn't described in
  any doc; the spec needs its rules.

## 10. Sources
`docs/gym-tab-and-plan-limit-fixes.md`, `docs/trainer-plan-schedules.md`,
`docs/workout-personal-best.md`, `docs/workout-exercise-order.md`,
`docs/trainer-session-review.md`, `docs/logged-set-sync.md`, `docs/trainer-exercise-notes.md`,
`docs/built-in-exercise-images.md`, `docs/implicit-state-machines.md`,
`docs/test-phone-findings-2026-10.md`, `docs/trainee-screens-audit-2026-10.md`.
