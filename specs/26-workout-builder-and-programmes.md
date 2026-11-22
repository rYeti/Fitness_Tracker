# Workout builder & programmes — spec

Prefix `BUILD` · Status: as-built 2026-11-22 · Code: API `Services/{TrainerWorkoutBuilderService,TrainerProgrammeService,ExerciseService,WorkoutPlanService}.cs`, `Controllers/TrainerProgrammeController.cs`, builder actions on `TrainerConsoleController`, `Repositories/{CycleCalendar,WorkoutPlanRepository}.cs`, `Models/WorkoutPlanTemplate*.cs`; app console `view/{workout_builder_screen,programmes_screen,assign_programme_sheet}.dart`, `providers/{workout_builder_provider,workout_draft,day_draft_editor,programme_library_provider,programme_assigner}.dart`, `widgets/{day_editor,plan_schedule_editor,plan_run_out_badge}.dart`, `domain/models/plan_schedule.dart`

## 1. Purpose
A trainer builds a client's training: custom plans and their days for one client, a library of
programmes built once and assigned as copies to many clients, and each plan's schedule.

## 2. Scope
In: client workouts (days) and plans, the trainer's exercise library, programmes (create, edit,
delete, assign), schedules (Free choice / Cycle), Extend, running-out on the trainer side,
activate and delete a plan.
Out: the client's own plans (`GYM`), demo videos (`DEMO`).

## 3. Domain model
- **Programme** = `WorkoutPlanTemplate` with `TrainerId` set → `WorkoutPlanTemplateDay` →
  `WorkoutPlanTemplateExercise (ExerciseId, Position, Notes, SupersetGroupId, TargetReps[])`.
  Built-in templates have `TrainerId == null`.
- **Plan** (client's) = `WorkoutPlan` with `AssignedByTrainerId`; its days are client
  `Workout`s with `AssignedByTrainerId`.
- **Schedule** on the plan: `IsFreeChoice`, `CyclePatternJson` (trainer plan: slot = workout id
  or null for rest), `StartDate`, `DurationDays`.
- A trainer's own exercise reaches a client only as a copy (`SourceExerciseId`).

## 4. Requirements

**Copies, never references**
- BUILD-R1 A client SHALL get an independent copy of a programme; editing or deleting the
  programme SHALL reach no plan already made from it.
- BUILD-R2 A trainer's own exercise SHALL be copied into the client's exercises when given;
  never referenced.
- BUILD-R3 The built-in template list SHALL filter `TrainerId == null`.

**Client workouts**
- BUILD-R4 Every builder read and write SHALL check an Active relationship; writes SHALL carry
  `RequireEntitledLicenceFilter`.
- BUILD-R5 Editing an existing day SHALL match entries by both the `WorkoutExercise` id and the
  exercise id, so a swap retires the old entry instead of disowning logged history.
- BUILD-R6 Deleting a day SHALL be refused while it has a session with logged sets, the guard
  repeated in the delete's predicate (`PLAT-R22`).
- BUILD-R7 Deleting a plan SHALL remove only the plan and its links; sessions keep their history
  (plan id set null).
- BUILD-R8 The sync pull SHALL reconcile a clean local copy of a workout rather than skip it, so a
  trainer's edit reaches a device that already has it.

**Programmes**
- BUILD-R9 A programme SHALL be saved as one document: a day's save sends the whole programme,
  built inside the write from what the server last confirmed, one write at a time; an unedited day
  is sent exactly as stored.
- BUILD-R10 An exercise reference SHALL be checked when introduced: a stored reference the trainer
  later deleted is flagged on read and still saves; a new unknown one is refused (400 with
  `unknownExerciseIds`).
- BUILD-R11 An assign that meets an unknown exercise SHALL create nothing, not even a copy of a
  valid exercise.
- BUILD-R12 An assign SHALL be one `SaveChanges` under a console-minted plan id through
  `ClientIds`, with exercise copies built unsaved (`ResolvePrescriptionAsync(…, unsavedCopies)`)
  and stored in that save; never wrapped in an outer transaction. A plan id the client deleted
  SHALL answer 410.
- BUILD-R13 The programme calls SHALL convert only a 400 carrying `unknownExerciseIds`, rethrowing
  everything else, because whether a request may have reached the server decides whether its id
  is kept.

**Schedules**
- BUILD-R14 The schedule SHALL be the plan's, never the programme's; chosen at custom-plan create,
  at assign (per client) and later.
- BUILD-R15 A day's slot SHALL be `(day − StartDate) mod slotCount`; the server lays a day on its
  UTC midnight, which the phone reads by its fields.
- BUILD-R16 A schedule change SHALL send the end state: keep sessions that match, remove untouched
  mismatches with tombstones, add the missing; "nothing logged" repeated in the delete's predicate.
- BUILD-R17 WHEN the editor moves a Cycle's start forward, it SHALL rotate the slots by the days
  between the starts, so saving unchanged changes nothing.
- BUILD-R18 A trainer's Cycle SHALL be *running out* 7 days before its last scheduled session
  (`planRunOut`); shown to the trainer as a roster/Client Detail badge and builder banner, never to
  the client.
- BUILD-R19 Extend SHALL be free, an absolute target that only adds, never into the past, laid by
  calendar position.
- BUILD-R20 A schedule start SHALL NOT be earlier than yesterday (UTC).
- BUILD-R21 A client's push SHALL never write a trainer plan's four schedule fields
  (`UpdatePlanAsync(…, actingAsTrainer)`).

**Shared editor**
- BUILD-R22 Day editing SHALL use the shared `day_editor.dart`/`DayDraftEditor` for both builder
  and programmes; an unsaved row has no id, so matching is by `identical`.

## 5. Invariants
- BUILD-I1 The client's app can only resolve exercises it owns (`docs/trainer-workout-builder.md`).
- BUILD-I2 On Postgres a failed insert aborts an outer transaction and `ClientIds`' resolve-again
  throws; SQLite can't show this (`docs/trainer-programme-library.md`).
- BUILD-I3 Saving a Cycle unchanged moved every workout by a day (`docs/trainer-plan-schedules.md`
  §13).

## 6. Interfaces
`api/TrainerConsole/{clientId}/`: `workout-plans` (POST), `workout-plans/{planId}` (PUT, DELETE),
`…/activate`, `…/schedule` (PUT), `…/schedule/extend` (POST), `workouts` (GET, POST),
`workouts/{workoutId}` (PUT, DELETE), `exercises` (GET, POST).
`api/TrainerConsole/programmes`: GET, `{id}` GET/PUT/DELETE, POST, `exercises` GET/POST,
`{id}/assign` POST. App: `WorkoutBuilderScreen`, `ProgrammesScreen`, `AssignProgrammeSheet`,
`PlanScheduleEditor`, `WorkoutBuilderProvider`, `ProgrammeLibraryProvider`, `ProgrammeAssigner`.

## 7. Non-functional
- The builder fits a phone: the prescription table is the block that must have room.

## 8. Acceptance criteria
- Given a programme assigned to two clients then edited, neither client's plan changes (BUILD-R1).
- Given an assign whose programme references a deleted exercise, the client has no new plan and
  no new exercise (BUILD-R11).
- Given a Cycle saved unchanged, no session moves (BUILD-R17).
- Given a client edits a trainer plan on the phone, its schedule fields are unchanged on the server
  (BUILD-R21).

## 9. Open questions
- Q-BUILD-1 `trainer-workout-builder.md` §5 lists "deliberately not here yet" items. Which of them
  are still wanted (e.g. per-set prescriptions beyond `TargetReps`, supersets in the UI)?

## 10. Sources
`docs/trainer-workout-builder.md`, `docs/trainer-programme-library.md`,
`docs/trainer-plan-schedules.md`, `docs/trainer-session-review.md`,
`docs/gym-tab-and-plan-limit-fixes.md` §6, `GLOSSARY.md`.
