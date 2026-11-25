# The shape of the codebase, October 2026

> **Note (2026-11-16):** `active_workout_layout_test`, `EverySyncRootIsDeletedInTheTestAboveOrNamedAsAnException` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

An architecture review of both halves of ForgeForm (the ASP.NET Core API and the
Flutter client) and the seam between them. It asks whether the code is in the right
place and what it would cost to move it, not whether it is correct. Every finding
starts from a measurement, and every recommendation says how many files it touches.

Nothing here has been refactored. This is the map, the findings and a plan, written
to be read on its own. Line references are to the commit that introduces this
document.

---

## 1. How it was measured

Opinions about architecture are cheap. The numbers below were taken with `wc`,
`grep` and `git log` over the tree, and the commands are simple enough to re-run
next quarter and compare.

| | API (`FitTracker.Api/`) | Client (`fittnes_tracker/lib/`) |
|---|---|---|
| Source files (generated code, migrations and l10n excluded) | 284 | 327 |
| Lines | 24,649 | 92,402 (7,875 of them seed data) |
| Largest file | `Services/TrainerConsoleService.cs`, 1,574 | `gym_tracking/…/active_workout_view.dart`, 3,335 |
| Tests | 56 files, 33 on a real SQLite `DbFixture` | 134 `_test.dart` files |

The ten largest client files are screens: the active workout (3,335), the trainee's
create and edit workout views (2,032 and 1,727), the Progress screen (1,680), Settings
(1,570), the console's Workout Builder (1,546) and the food add screen (1,495). On the
API, nothing else comes within a factor of two of `TrainerConsoleService`. The next
largest service, `AuthService`, is 413 lines.

---

## 2. The current shape

### The API is layered by kind

```
Controllers/ (27) ──► Services/ (48 + 31 interfaces) ──► Repositories/ (31 + 26 interfaces) ──► Data/AppDbContext
      │                    │                                   │
      └──── DTOs/ (63) ◄───┴───────────────────────────────────┘        Models/ (45)
                                                       Filters/ Hubs/ Nutrition/ CheckIns/ Eums/
```

The layering holds in the direction that matters. No controller touches
`AppDbContext`. Three take a repository directly: `TrainerClientController`,
`DeviceTokenController` and `ChatKeyController`. Controllers are thin: the console's
has 28 actions in 375 lines, about thirteen lines each. Nothing in `Repositories/`
or `Models/` imports a controller. The one backwards arrow is from repositories to
DTOs. Thirteen `Update…Async` methods take the request DTO they apply, and two
repositories return response DTOs: `ChatRepository.GetConversationsAsync` and
`ExerciseMediaRepository.GetForClientAsync`. §7 explains why that stays.

Because the API is layered by kind rather than by feature, every feature is spread
across the layers. The body-measurement work touched 20 directories across both
sides, and the weekly check-in 28. That is the price of horizontal layering, and it
is paid knowingly. Two vertical folders have grown anyway: `Nutrition/` and
`CheckIns/`. Each holds domain logic that both a service and a DTO need.

### The client is layered by feature, with a `core/` underneath

```
main.dart ── composition root, PostAuthHome, ProfileSetupGate, HomeScreen (the trainee shell)
   │
   ├── lib/feature/<name>/{data,domain,presentation/{providers,view,widgets}}
   │        17 features; 4 have no inner structure (onboarding, premium, settings, dashboard)
   │        plus one loose file: feature/progress_dashboard_view.dart
   │
   └── lib/core/  database (drift), sync, network, widgets, providers, services, utils
```

State runs on three mechanisms:

| Mechanism | Files | What it holds |
|---|---|---|
| `provider` + `ChangeNotifier` | 59 | Everything except auth |
| `flutter_riverpod` | 11 | Auth only: `authProvider`, `authRepositoryProvider`, `serverUrlProvider` |
| `get_it` (`sl`) | 28 | `AppDatabase` (50 call sites), the two `ApiClient`s, push and notification services |

The two state systems meet through one global: `late final ProviderContainer
rootContainer` (`main.dart:81`). Non-Riverpod code asks it whether anyone is signed in
(`main.dart:536`).

**The active client lives where CLAUDE.md says it should.** There is one
`ActiveClientProvider`. It is created in `trainer_console_home.dart:156` and provided
at `:346`. Roster, Messages, Builder, Session Review and Nutrition all read it. None
of them keeps a selection of its own. This was checked first, because a duplicated
selection would have been the worst finding possible on the console. There isn't
one.

---

## 3. Findings, worst structural debt first

| # | Finding | Evidence | Cost of leaving it | Blast radius to fix |
|---|---|---|---|---|
| 1 | `TrainerConsoleService` is five services in one class | 1,574 lines; 13 constructor dependencies; 24 public methods spanning roster and KPIs, weight and measurements, training history, nutrition, and programme writes. Its 11 test constructions pass `null!` for 5 to 11 of the 13 arguments. The controller already routes around it (`TrainerConsoleController.cs:59-62`). | Every console feature edits it, plus about 11 test files. A method that starts using a dependency a test nulled fails at runtime, not at compile time. It also hosts one unguarded method, §4.1. | 1 service becomes 4, plus interfaces, `Program.cs` DI, the console controller's and `CheckInService`'s constructors, and 11 test files, which get simpler. No route change, no migration. Covered by `Trainer*Tests`. |
| 2 | The active workout's persistence lives in the widget | `active_workout_view.dart` has 16 raw drift `select`/`update`/`delete`/`transaction` sites (`:203-538`, `:733-1092`) and 30 `setState`. Its save path is what `docs/sync-concurrent-runs.md` and `docs/test-phone-findings-2026-10.md` §8 were about. | The code with the most sync post-mortems can only be tested by pumping a 3,335-line widget (`test/gym/active_workout_harness.dart`). Rules the DAOs keep, such as "status 3 is hidden", are re-typed or missing here. | 1 view, plus `ScheduledWorkoutDao`/`WorkoutDao` methods. Existing tests: `next_set_saves_test`, `active_workout_layout_test`, `active_workout_demo_test`. No migration. |
| 3 | A new synced table needs 16 hand-listed places | `docs/trainer-body-measurements.md` §6. On the device, `_deletionPath` is an exhaustive enum switch (`sync_service.dart:439`), but its two siblings `_tombstoneTypeOf` (`:326`) and `_goneElsewhere` (`:368`) switch on strings. On the API, `DeletingEachRootWritesItsTombstone` lists the roots by hand. | Each forgotten place compiles and passes the suite that existed before it. The cost is a silent sync defect on real phones, which is the history of this repo. | `sync_service.dart` and one API test. No migration, no wire change. |
| 4 | `core/` depends on features | 16 `core/` files import from `feature/`. 12 of those imports are DAOs and sync importing `workout_planning/data/models`, a "feature" with no screens. App-wide constants (`serverUrlDefault`, `serverUrlPrefsKey`, `lastPullPrefsKey`) live in auth's *presentation* provider (`auth_provider.dart:254-284`) and are imported from there by `core/sync`, `core/di`, `chat/data` and `trainer/`. | `core` cannot be read, reused or tested without dragging features in. Sync knows auth's UI layer exists. | Imports only. The `workout_planning` models have 31 importers; the constants are used in 9 files. |
| 5 | The design system has two homes, which creates import cycles | `StatTile`, `StatusBadge` and `MacroSummary` sit in `trainer_console/presentation/widgets/`, while `ClientAvatar` and `ProgressBar` sit in `core/widgets/`. Trainee features import the console's widgets in 5 places (check-in, food, weight, dashboard). `PaneReads`, a generic utility, sits in `trainer_console/providers` and is used by `progress_photos`. Result: cycles between check_in and trainer_console (2 imports one way, 13 the other), auth and chat, and auth and onboarding. | The trainee app depends on the console feature. A new screen can't tell where a shared widget lives, which is exactly how parallel copies start. | Imports only, about 30 files. |
| 6 | About 990 lines of dead code | 13 files nothing imports (§4.5). | Readers maintain it, grep finds it, and two of the files define a class whose name matches a different class elsewhere. | Deletion. `flutter analyze` and `flutter test` are the check. |
| 7 | Two ways to read an API refusal on the client, and two ways to write one on the server | Client: `core/errors/failure.dart` has no importers. The `error` code is pulled out of `DioException.response.data` in 8 places, two of them in screens (`food_tracking_screen.dart:345`, `settings_screen.dart:243`). Server: `{ error: "snake_code" }` (about 40 codes) sits beside plain-string bodies (`NotFound("Workout not found")` ×40, `BadRequest("…")` ×11) in 10 controllers, sometimes the same controller. | Transport details leak into screens. Each new refusal invents its own parsing. | Client: one helper and 8 call sites. Server: §6.3 says why not. |
| 8 | Naming drift | `Eums/` declares `namespace FitTracker.Api.Enums`. `auth/data/Models/` is capitalised. There are PascalCase and camelCase Dart files (`ScheduledWorkoutExerciseRepository.dart`, `chatOutbox_dao.dart`). `core/dao/meal_template_dao.dart` is a SharedPreferences store named like a drift DAO and kept outside `core/database/daos/`. `feature/trainer/` holds the trainee's "join a trainer" screen. The Progress screen sits loose in `feature/` while `feature/progress/domain/` exists. | A small reading tax, every time. | Renames, mostly import-only. |

---

## 4. The findings, explained

### 4.1 One service, five jobs, and the tests are the evidence

`TrainerConsoleService` began as "everything the console reads about a client". That
was one job when the console had a roster and a weight chart. It now covers:

| Lines | Concern | Dependencies it actually uses |
|---|---|---|
| 1–147 | Roster and KPIs (the trainer's own) | `ITrainerClientService`, plans, sessions |
| 148–188 | Weight and measurements | weight, measurements, `IRevenueCatService` |
| 189–912 | Training: summary, session history, strength, check-in week | plans, sessions, workouts, exercises |
| 913–1135 | Nutrition: summary, pins, targets, sending a meal | meals, foods, settings, pins, meal templates |
| 1136–1574 | Programme writes: plans, workouts, exercises, scheduling | plans, workouts, exercises, sessions |

The class does not tell you this, but the tests do. Here is
`TrainerDashboardKpiTests.cs:25-40`:

```csharp
_console = new TrainerConsoleService(
    new TrainerClientService(…),
    null!,
    new WorkoutPlanService(…),
    new ScheduledWorkoutService(…),
    null!, null!, null!, null!, null!, null!, null!, null!, null!, null!);
```

Ten of thirteen arguments are `null!`. Every test of this class says the same thing:
the method under test uses a small, specific slice of the dependencies. Across the 11
test constructions, 5 to 11 arguments are null. When a test has to pass null for most
of a constructor, the class is several classes, and the test seam is pointing at the
cut lines.

**Why neither the compiler nor the tests object.** `null!` is the C# way of telling
the compiler to stop checking, and it complies. A test that nulls a dependency stays
green until the method it tests starts using that dependency. Then it fails with a
`NullReferenceException` inside the service, which reads like a bug in the service,
not like a test that needs a new argument. Adding a constructor parameter breaks all
11 sites positionally. That is why the controller now takes `IProgressPhotoService`
by `[FromServices]` with the comment "whose constructor thirteen test files build by
hand". Routing around a class to avoid its tests is the clearest sign there is that
the class is too big.

**The one unguarded method.** Twenty-one of the 24 public methods begin with
`IsActiveTrainerOfAsync`. Of the other three, two are the trainer's own roster and
KPIs, which need no relationship check. The third is `ComputeCheckInWeekAsync(clientId, …)`,
documented as "No access check: for callers that have already made one"
(`ITrainerConsoleService.cs:125-128`). Its only caller, `CheckInService`, does check.
Still, it is a method on a guarded interface that reads any client's data, and the
only thing guarding it is a doc comment. It is safe today. It is one careless
injection away from not being safe.

**The split it suggests.** Cut along the lines the tests already draw: roster/KPIs,
client training reads, client nutrition (reads and writes), and programme writes.
`ComputeCheckInWeekAsync` then becomes an internal composition of the training and
nutrition folds, and leaves the public interface. One invariant must survive the
split. `docs/trainer-weekly-check-in.md` requires the check-in to reuse the nutrition
pane's per-day fold and the attendance chart's count rather than traverse again, so
those folds move with their concern and are called, never copied.

### 4.2 The active workout saves itself

The trainee's active workout is the screen that writes the most important rows in the
app (logged sets) under the hardest conditions (two quick taps, an app suspended
mid-save, a background isolate syncing). That write sits in a `State` object. It
includes `db.transaction` at `:733`, a delete-then-insert of an exercise's sets at
`:790`, and the previous-session lookup's own queries at `:428-538`.

Two consequences follow, and neither shows up in a test run:

* **The only test seam is the whole widget.** `next_set_saves_test.dart`, which pins
  the double-tap fix from `docs/test-phone-findings-2026-10.md` §8, has to pump the
  screen through a harness to test what is really a DAO transaction. A test that must
  build the UI to check a write is slower and more brittle, and so fewer such tests
  get written.
* **The DAOs' rules don't reach it.** `ScheduledWorkoutDao.getForDate` excludes
  `sync_status = 3` and says why. The view's previous-session query
  (`:428-443`) is a fresh `db.select(db.scheduledWorkoutTable)` with no such filter.
  Today that is harmless, because nothing marks a session 3 any more. That is luck,
  not design: the rule exists in one copy of the query and not in the other.

The fix does not need a new layer. The DAOs already exist (step 2 of the ladder:
use what the codebase has). Move "load the previous log for this exercise" and "save
this exercise's log" into `ScheduledWorkoutDao`/`WorkoutDao`, called from the view,
with `_saveQueue` kept where it is. The behaviour and the tests stay, and the
transaction gains a test that needs no widget.

`create_view.dart` and `edit_view.dart` were checked for the same pattern. They go
through DAOs (6 and 20 references) with few raw queries (7 and 4). They are large,
but large is not the same as misplaced.

### 4.3 Sixteen places, two of which could be the compiler's job

`docs/trainer-body-measurements.md` §6 lists every place a new synced table must be
added, with what forgetting each one looks like. It is a good document. It is also a
list of sixteen ways to ship a silent sync bug, and this repo's history shows that a
checklist in a document gets followed only most of the time.

Most of the sixteen are inherent: a migration, a pull step, a DI registration. But
look at the device's three deletion switches in `sync_service.dart`:

```dart
static String? _tombstoneTypeOf(TableInfo table) =>        // :326, String → String
    switch (table.actualTableName) { 'exercise_table' => 'exercise', … _ => null };

Future<void> _goneElsewhere(String entityType, …)            // :368, switch on a String
    … default: _logger.w('Unknown deletion type …');

String? _deletionPath(SyncDeletionData d) {                  // :439, switch on an enum
  final kind = SyncDeletionKind.values.asNameMap()[d.kind];
  switch (kind) { case SyncDeletionKind.exercise: … case null: … }
```

The third one is already right. It turns the stored string into an enum once, at the
boundary, keeps a `null` arm for a newer build's names, and lets Dart 3's
exhaustiveness check do the rest. Add a value to `SyncDeletionKind` and
`_deletionPath` stops compiling until it handles it. The other two take the same kind
of wire name and match it as a raw string with a `default`, so a missing case there
is a log line on a phone.

Applying the `_deletionPath` pattern to `_goneElsewhere` (one enum for the feed's
tombstone types, parsed once with `asNameMap()`, unknown names still logged and
ignored) turns one row of the §6 table into a compile error. `_tombstoneTypeOf`
stays a match on table names, which no enum can make exhaustive, but its return
type becomes that enum, so a typo stops compiling.

On the API, `DeletingEachRootWritesItsTombstone` is hand-listed, and it is the only
test that exercises `SyncChangeInterceptor.BuryAsync`'s per-type cases. Every root
already implements `ISyncRoot`. Have the test assert that its covered set equals the
`ISyncRoot` types found by reflection, minus a named exception list. A new root then
fails that test until someone writes its case. Two "remember to" rows become two
"cannot forget" rows, for about forty changed lines and no wire change.

### 4.4 `core` that isn't

Sixteen files under `lib/core/` import from `lib/feature/`. They are not all the same
problem:

| Kind | Files | Verdict |
|---|---|---|
| Composition roots: `app_router.dart`, `di/service_locator.dart` | 2 | Fine. A router has to know its screens. They are only misfiled in `core`. |
| DAOs, sync, seed and export importing `feature/workout_planning/data/models` | 8 (12 imports) | A real inversion. `workout_planning` has models and two repositories (both dead, §4.5) and no screens. It is not a feature but the gym domain's model layer, and it belongs in `core`. |
| `core/sync/foreground_pull.dart` and `push_pending.dart` importing auth's provider for `lastPullPrefsKey` and the server URL; `core/network/token_refresh_service.dart` importing auth's repository. (`service_locator.dart`, counted above, imports `serverUrlDefault` the same way.) | 3 | A real inversion. App-wide configuration lives in a UI file, so the sync engine knows the login layer exists. |
| `core/services/chat_push_decoder.dart` importing four chat internals | 1 | Misplaced. This is chat's code, and it should move into `feature/chat`. |
| `core/widgets/forge_nav_bar.dart` reading `UnreadBadge`'s colour constants | 1 | Minor. The constants belong in `design_tokens.dart`. |
| `core/providers/user_goals_provider.dart` importing food's and weight's repositories | 1 | Minor. This is a cross-feature provider placed in `core` to avoid a cycle. |

**Why nothing complained.** Dart has no module boundaries inside a package. Any file
can import any other, and the analyzer has no notion of "core may not import
feature". The only thing enforcing the layering is the folder names, and a folder name
is a promise nothing checks.

### 4.5 Dead code the analyzer cannot see

`dart analyze` reports unused imports, private members and locals. It does not report
a file nobody imports. These 13 are imported by nothing in `lib/` or `test/`.
Conditional `_io`/`_web` imports were checked and excluded.

| File | Lines | What it was |
|---|---|---|
| `feature/food_tracking/presentation/widgets/food_search_screen.dart` | 465 | A food search screen superseded by `food_add_screen` |
| `feature/gym_tracking/presentation/view/workouts/date_selection_sheet.dart` | 129 | Unused sheet |
| `feature/workout_planning/data/repositories/workout_repository.dart` | 126 | A repository over the DAOs nobody calls |
| `feature/gym_tracking/presentation/view/workouts/schedule_view.dart` | 60 | Unused view |
| `feature/workout_planning/data/repositories/ScheduledWorkoutExerciseRepository.dart` | 45 | Unused repository |
| `core/network/services/{nutrition,user,workout}_api_service.dart` | 111 | Three API wrappers from before `SyncService` |
| `feature/gym_tracking/data/models/ScheduledWorkoutWithDetails.dart` | 33 | Defines `ScheduledWorkoutUi`; the real `ScheduledWorkoutWithDetails` is in `scheduled_workout_dao.dart:8` |
| `feature/food_tracking/data/models/user_settings_model.dart` | 13 | Defines a `UserSettings` class with the same name as the drift table class (`food_tables.dart:36`) |
| `core/errors/failure.dart` | 4 | A `Failure` class no one throws |
| `feature/gym_tracking/data/models/ScheduledWorkoutExerciseUi.dart` | 1 | `// TODO Implement this library.` |
| `feature/food_tracking/network/api_client.dart` | 1 | `// TODO Implement this library.` |

The two models that share names with live classes are the expensive ones. A reader
who greps for `ScheduledWorkoutWithDetails` finds a file of that name first, and that
file contains something else.

### 4.6 The design system in two places

CLAUDE.md asks for one shared widget per repeated pattern, and the repo mostly has
that. What it lacks is one *place* for those widgets. `ClientAvatar` and
`ProgressBar` live in `core/widgets/`. `StatTile`, `StatusBadge` and `MacroSummary`
live in `trainer_console/presentation/widgets/`, because the console built them
first. When the trainee's check-in card, food detail, weight card and dashboard
greeting needed a status badge or a stat tile, they imported the console. That was
the right call (better than copying), but it made the trainee app depend on the
trainer console, and it closed a loop: `check_in` imports `trainer_console`, which
imports `check_in` thirteen times.

`PaneReads`, the "latest read wins" sequencer that CLAUDE.md says every pane must
use, is the same story. It is a generic utility, and `progress_photos` reaches into
`trainer_console/providers` to get it.

Moving four files into `core/` fixes this and changes no behaviour.

### 4.7 Errors: many dialects, no shared parser

On the client, `lib/core/errors/` holds one unused three-line class. Each feature
maps its own failures, with `AuthFailure`, `ConsoleError`, `InviteFailure`,
`DemoFailure`, `CheckInSubmitError` and `WorkoutSaveFailure`. That is the right
shape: a refusal means different things to different screens, and one global enum
would be worse. What is missing is the step before that mapping. Reading the
server's `error` code out of a `DioException` is written out 8 times. Two of those
are in screens, where a widget's `catch` unwraps `e.response!.data as Map`. One
`String? apiErrorCode(DioException e)` in `core/network`, used by the repositories,
is the whole fix, and the screens then catch their feature's own failure type.

On the server, the newer endpoints answer a refusal the client must tell apart with
`{ error: "snake_code" }`. The older CRUD endpoints answer with English strings no
client reads (`NotFound("Workout not found")`). Both are internally consistent. The
rule worth writing down is the one the newer code already follows: **a refusal a
client must distinguish carries `{ error: code }`; anything else is a bare status.**

---

## 5. Duplication that was measured and rejected

Similar names are a hypothesis, not evidence. These were checked, and they stay
apart. Recording that here should stop the same merge being proposed next quarter.

| Pair | Measurement | Verdict |
|---|---|---|
| `create_view.dart` / `edit_view.dart` (trainee workouts) | 3 method names in common, all framework (`build`, `createState`, `didChangeDependencies`). 121 of about 1,700 distinct non-trivial lines are shared. | Two different screens with similar titles. Do not merge. |
| `create_view.dart` / `edit_single_view.dart` | 7 common methods (`_addExercise`, `_removeSet`, `_saveWorkout`…), 122 shared lines | Shared vocabulary, not shared logic. Do not merge. |
| `create_view.dart` / console `day_editor.dart` | 4 common methods, all framework | Trainee and trainer day editors are different products. Do not merge. |
| `workout_builder_screen.dart` / `programmes_screen.dart` | 9 common methods, 200 shared lines | Already share `DayDraftEditor`, `DayCardList` and `confirmDiscardIfDirty`. What is left is about 20 lines of open-a-day-on-a-phone guarding (`workout_builder_screen.dart:1217-1239`, `programmes_screen.dart:365-383`). The providers each one carries to its pushed page differ on purpose: a programme day has no demo videos (`programme_library_provider.dart:62` returns null). Leave it. |
| The active-client follow in Session Review, Builder and Nutrition | Three identical `_syncToActiveClient` methods, each re-scheduled after every build | Identical and tested (`route_sync_test`). Extract when a fourth pane needs it, not before. |

---

## 6. The plan

Every step leaves the tree green and ships on its own. Each one is checked with
`flutter analyze && flutter test` (client) or `dotnet test` (API) before the next.

### 6.1 Now: cheap, contained, and making later steps easier

1. **Delete the 13 dead files** (§4.5, about 990 lines). Do this first, because it
   shrinks the import counts in steps 2 and 3.
2. **Move the server-URL and pref-key constants** out of `auth_provider.dart` into
   `core/network/` (9 files). Sync then no longer imports a UI file.
3. **Move `workout_planning/data/models/` into `core/`** (31 importers, imports only).
   That removes 12 of the 16 core→feature imports. `workout_planning/` then disappears.
4. **Move `StatTile`, `StatusBadge`, `MacroSummary` into `core/widgets/` and
   `PaneReads` into `core/`** (about 30 files, imports only). That breaks the
   check_in↔trainer_console cycle.
5. **Move `progress_dashboard_view.dart` into `feature/progress/presentation/view/`**
   (3 importers and 1 test).
6. **Make the device's tombstone types an enum** and switch on it exhaustively in
   `_goneElsewhere`. **Derive `DeletingEachRootWritesItsTombstone`'s expected set
   from `ISyncRoot`** (§4.3).
7. **Rename `Eums/` to `Enums/`.** The namespace is already right, and the SDK-style
   project globs the folder, so no code changes.

### 6.2 Next: worth doing, each in a change of its own

1. **Split `TrainerConsoleService`** along the four seams in §4.1, keeping the routes
   and the check-in folds' reuse. Take `ComputeCheckInWeekAsync` off the public
   interface. The test constructors shrink from 13 arguments to 3 to 5.
   **Done: see §9.**
2. **Move the active workout's queries and save transaction into the DAOs** (§4.2).
   Keep `_saveQueue`, and add a DAO-level test for the replace-the-log transaction.
   **Done: see §10.**
3. **One `apiErrorCode` reader in `core/network`.** Take the two screens' `catch`
   blocks back through their repositories.
   **Done, with the screens kept on the helper rather than behind typed failures: see §11.**
4. **Move `chat_push_decoder.dart` into `feature/chat`** and `UnreadBadge`'s colours
   into `design_tokens.dart`.
   **Done, with the whole badge widget moved instead of only its colours: see §12.**
5. **File-name cleanup** (`data/Models`, PascalCase and camelCase Dart files), done
   when the folder is next touched rather than as a sweep.
   **Done: see §13.**

### 6.3 Not worth it

Each of these is a real problem whose fix costs more than it buys:

* **Migrating auth off Riverpod.** Two state systems is a reading tax, but the
  Riverpod part is one feature with one bridge (`rootContainer`). Moving it touches
  the session-expiry latch from `docs/auth-session-expiry.md`, which exists because of
  a real incident. The rule that costs nothing: **new state uses `provider` and
  `ChangeNotifier`; no second Riverpod island.**
* **Unifying route casing** (`api/Workout`, `api/exercise-media`, `api/chat`). ASP.NET
  matches routes case-insensitively, and renaming breaks every shipped app.
* **Rewriting plain-string refusals as `{ error: code }`.** Nobody parses those
  strings. Apply the rule in §4.7 to new endpoints only.
* **Removing the 26 repository interfaces.** The tests fake exactly one of them
  (`FailingLicences`). The house style is integration over a SQLite `DbFixture`, so
  the interfaces are ceremony rather than seams. Deleting them would touch every DI
  registration and constructor for no change in behaviour.
* **Taking request DTOs out of repository signatures.** Thirteen `Update…Async`
  methods apply the request they are given. Mapping to a parameter object first would
  add a type per method and move nothing.
* **Reorganising the API into vertical slices**, or splitting `Services/` into
  domain and infrastructure. Every feature pays the cost of the horizontal layers,
  but a reshuffle pays it all at once, on every file, for navigation that `grep`
  already provides.
* **Splitting `main.dart`.** At 1,026 lines it holds the composition root and the
  three gates. CLAUDE.md names `PostAuthHome` there as the *single* place routing is
  decided, and keeping the gates together is the point.

---

## 7. What is deliberately not changing

* **Authorization stays inside each console service method.** It is a per-method
  `IsActiveTrainerOfAsync`, not a filter. A filter would separate the check from the
  query it protects, and the check reads the relationship at the moment of the read,
  which is the guarantee CLAUDE.md asks for.
* **The `trainer:{id}` live-update group joined on a licence** (CLAUDE.md, the one
  reasoned exception) and the 154 `Unauthorized()` answers that follow `TryGetUserId`. Both are
  pinned by tests and both exist because of incidents.
* **Repositories returning answer-shaped results** (`ChatConversationDto`,
  `ClientExerciseMediaDto`). The conversation list is one query with correlated
  subqueries (`ChatRepository.cs:60-80`), so a trainer with thirty clients costs one
  database call. Returning entities and mapping in the service would cost a query per
  row.
* **`AuthService` reading `AppDbContext` beside `IUserRepository`.** It is the one
  service that queries tables with no repository of their own: refresh tokens, reset
  tokens, and the attachment keys account deletion collects. A repository per table
  would add three interfaces for no seam, because its tests run against a real
  database either way. Not a pattern to copy into other services, though.
* **The composition roots in `core/`** (`app_router.dart`, `service_locator.dart`).
  A router has to import screens. Moving the files would satisfy a folder rule
  without changing a single dependency.

---

## 8. The lessons that outlive this review

**Architectural debt is the kind the toolchain cannot see.** Every finding above
compiles, passes its tests and runs correctly. A file nobody imports, a `core` that
imports a feature, a 13-argument constructor, a query typed into a widget, a switch
on a string: none of these is an error to `dart analyze` or to `dotnet build`, and
none fails a test. That is the whole reason they accumulate. Each one was the
smallest correct change on the day it was made, and nothing forced anyone to look at
the shape afterwards.

**Let the test seams tell you where the cuts are.** The clearest evidence in this
review came from the tests, not the code. When ten of thirteen constructor arguments
are `null!`, the class is several classes. When a DAO transaction can only be tested
by pumping a screen, the transaction is in the wrong place. When a controller routes
around a service to avoid its tests, the service is too big. Read the friction in the
test setup before reading the production class.

**Move a rule from the checklist to the compiler wherever the language allows it.**
This repo is unusually good at writing down what not to forget, and §6 of the
measurements doc is a model of that. But `_deletionPath` shows the stronger move:
turn the string into an enum once, at the boundary, and a forgotten case becomes a
build failure instead of a post-mortem. Where the compiler can't help, a test that
derives its expectations by reflection beats one that lists them by hand, because the
hand-listed test is just the checklist again.

**Similar names are a hypothesis.** `create_view` and `edit_view` share a suffix and
three framework method names. Merging them would have produced one larger screen
that does two jobs. Measure before you unify, and write down the rejections, because
the same refactor will be proposed again.

---

## 8a. What was done from §6.1, and what to learn from it

Steps 1–4, 6 and 7 were done in one change; step 5 (moving the Progress screen) was not.
Step 5 was done afterwards, in the changes described from §9 on (`feature/progress/presentation/view/`).

**Dead files.** Each of the 13 was grepped by file name across `lib/` and `test/` before
it was removed. The two `failure.dart`/`api_client.dart` hits were different files that
only share a suffix, which is the same trap §4.5 describes in the other direction.

**Moves are import rewrites, and the compiler is the only check.** Nothing about a move
shows up in a test; a missed importer is a build error. So the rewrite was done by exact
package path and then re-grepped for any survivor of the old path. The constants
file keeps `serverUrlProvider` in `auth_provider.dart`, because that is a provider (UI
state), while the three constants are configuration the sync engine needs. `PaneReads`
went to `core/utils/`, not `core/widgets/`, because it is a sequencer with no widget in it.

**`TombstoneType`.** The enum is declared in apply order, so its index is the rank that
`_applyTombstones` used to keep in a separate string list: two lists that had to agree
became one. An unknown name from a newer server is parsed once, logged and dropped
before ordering, as before. `_goneElsewhere` has no `default`, so a new value stops
compiling until it has a case. The string arm of the wire (`entityType`) is converted
at the boundary and nowhere else.

**The self-checking test.** `EverySyncRootIsDeletedInTheTestAboveOrNamedAsAnException`
compares the `ISyncRoot` types found by reflection with the roots the delete test
covers, plus one named exception (`UserSettings`, one row per user, never deleted alone).
The covered list is still written by hand, but it is now checked against the model, so
a new root can no longer be forgotten silently. It does not prove the delete test
*asserts* the new root's tombstone; adding it to the list is a promise a reviewer checks.

**Not verified.** The session had no Flutter or .NET SDK. `flutter analyze`,
`flutter test` and `dotnet test` have not been run; run them before merging.

**Verified since.** The work in §9 to §14 was built on top of this change with both SDKs
installed. On the combined result `flutter analyze` reports no errors (118 issues, all
pre-existing infos and warnings), `flutter test` passes 1,577 and `dotnet test` passes
750, which includes the reflection test above. So the moves in this section compile and
break nothing the suites cover. The two things a suite cannot show are unchanged: the
web build and the Playwright run, which CI does.
## 9. Splitting `TrainerConsoleService`

§4.1 diagnosed the class; this section records the change, written for someone who
has to add the next console feature and wants to know where it goes and why the code
is shaped the way it is.

### 9.1 Where everything went

| Was | Now | Constructor |
|---|---|---|
| `GetRosterAsync`, `GetDashboardKpisAsync` | `TrainerRosterService` | 3 services |
| `GetClientWeightHistoryAsync`, `GetClientMeasurementsAsync`, `GetClientWorkoutSummaryAsync`, `GetClientWorkoutHistoryAsync`, `GetClientSessionHistoryAsync` | `TrainerClientProgressService` | 8 |
| `GetClientNutritionSummaryAsync`, `SetClientNutrientPinsAsync`, `SetClientNutritionTargetsAsync`, `ClearClientNutritionTargetsAsync`, `SendMealTemplateAsync` | `TrainerClientNutritionService` | 7 |
| the plan, workout, exercise-library and scheduling writes, and the prescription diff | `TrainerWorkoutBuilderService` | 5 |
| `ComputeCheckInWeekAsync` | `CheckInWeekCalculator.ComputeAsync` | 6 |
| `WeekStartFor`, `FilterToCurrentProgramme`, `SessionsBetween` | `ClientTrainingFolds` (internal static) | none |
| `LoadIntakeAsync`, `FoodsEaten`, `FoodsInCategory`, `CollapseRepushedMeals` | `ClientIntakeFolds` (internal static) | none |

`ITrainerConsoleService` and `TrainerConsoleService` no longer exist. Each new service
has its own interface in `Services/Interfaces/`, `TrainerConsoleController` takes the
four it uses, and `CheckInService` takes `ICheckInWeekCalculator`. The routes, DTOs and
status codes are unchanged, so no client notices.

Older documents in `docs/` still say `TrainerConsoleService` where they describe what
was true when they were written. Read the name as the row above: roster and KPIs are
the roster service, session review and the attendance chart the progress service, the
Nutrition pane the nutrition service, and the Workout Builder the builder service.
`FilterToCurrentProgramme` and `CollapseRepushedMeals` kept their names.

### 9.2 What was wrong, and why nothing said so

The class had grown by accretion. Each console feature was "a read about a client", so
it went into the class that already did those, and each one needed a service the class
did not yet hold, so the constructor grew a parameter. At thirteen it was a list of
everything the console touched. Nothing is wrong with any one method. The defect was
in the class: its parts shared a file, a constructor and a name, and nothing else.

Neither the compiler nor the suite could object, for the same reason. The compiler
checks that each call matches a signature, and every call did. The tests passed
because each construction supplied exactly the dependencies its one method happened
to use, and `null!` for the rest, which the compiler accepts without comment. That is
what turned the tests into the measuring instrument: the number of `null!` in a
construction is the number of dependencies the method under test does *not* use. Five
to eleven of thirteen, in every file, says the class is several classes. The controller
had already started working around it (`[FromServices] IProgressPhotoService` on one
action, with a comment about thirteen test files), which is the same observation made
the other way round.

### 9.3 Decisions that are not obvious from the diff

**The code moved verbatim.** The temptation in a split is to tidy as you go, and every
tidy-up is an unreviewable behaviour change hiding in a move. The 21 repeated
`IsActiveTrainerOfAsync` guards are still 21 repeated guards. The only lines that
changed are the ones the move forces: a signature, a qualified call to a shared fold,
a constructor. This was checked rather than asserted. The old file's non-blank lines
were counted as a multiset against the union of the seven new files, and the whole
difference was those forced edits, nothing missing. If you move code again, do this:
a line-multiset diff is thirty lines of script and proves what a review cannot.

**Shared rules stayed single-sourced.** The roster, the attendance chart and the
weekly check-in all count sessions, and `docs/trainer-console-loading.md` says the
current-programme predicate exists in exactly one place. Splitting the class could
have made three copies by copying the helper into each. Instead the helpers moved to
`ClientTrainingFolds` and `ClientIntakeFolds`, and each consumer calls them. These are
`internal static`, not injected. They hold no state and no dependencies; making them
services would add an interface and a registration to express nothing.
`LoadIntakeAsync` was the one exception that had used the class's fields: it now takes
`IMealService` and `IFoodItemService` as parameters, and both callers pass their own.
The SQL half of the rule in `ScheduledWorkoutRepository` is still told, in its comment,
to change together with `ClientTrainingFolds.FilterToCurrentProgramme`.

**The check-in figures got a home instead of a place on a public interface.**
`ComputeCheckInWeekAsync` was the one method on `ITrainerConsoleService` with no
relationship check ("for callers that have already made one"), sitting on an interface
whose contract says every method has one. It uses weights, plans, sessions, settings and
the meal fold, which no other single concern holds. Putting it in `CheckInService` would
have given that class six unrelated dependencies; leaving it on a console service would
have kept the hole. `CheckInWeekCalculator` is its own small class that only
`CheckInService` takes, and no controller can reach it. It is the same computation the
client's preview, the frozen copy and the trainer's live view already shared.

**Four services, not eight.** The line between "progress", "nutrition" and "builder" is drawn where the dependency
lists stop overlapping, not where method names do. Weight history and measurements sit
with the training reads rather than in a service of their own, because they use the same
relationship check and one more dependency each, and a class of two methods would be a
file without a reason to exist.

**Rejected: `partial class`.** Splitting the file and keeping the class would have made
the file sizes look right and changed nothing else: the same thirteen-argument
constructor, the same nulls. It treats the symptom the eye sees.

### 9.4 What it bought

| | Before | After |
|---|---|---|
| Largest console service | 1,574 lines, 13 dependencies | 568 lines (progress), 8 dependencies |
| A roster test's construction | 13 arguments, 10 of them `null!` | 3 arguments, none null |
| A nutrition-pin test's construction | 13 arguments, 11 of them `null!` | 7 arguments, 5 `null!` |
| Test files edited to add one dependency to the class | every file that builds it | only the files that build the service that takes it |
| Public methods with no access check on a gated interface | 1 | 0 |
| API tests | 749 passing | 749 passing |

Some `null!` remain, and that is information too. The progress service still has eight
dependencies because the workout summary, the session history and the measurements read
share a class but not their needs. If that class becomes the next one to grow, that is
where to cut again.

### 9.5 The lesson

**A constructor is a statement of what a class is for, and a test that has to pass
`null!` is a reader of that statement telling you it is wrong.** Dependency lists are
cheap to extend and expensive to read, so classes drift toward "everything this area
touches". The corrective is not a rule about size. Count, in your own tests, how many
arguments they do not need.

**A move can be proved, so prove it.** Most refactors are argued from a diff and
trusted. A pure move can be checked mechanically, and doing so is what lets the change
be large without being risky.

---

## 10. Moving the active workout's persistence into the DAOs

§4.2 found the trainee's most sync-sensitive write sitting in a `State` object. This
section records moving it, for whoever next has to change how a workout is saved.

### 10.1 What moved

| Was in `active_workout_view.dart` | Now |
|---|---|
| The session row read for its notes | `ScheduledWorkoutDao.getById` |
| Finding this session's entry for an exercise; reading its logged sets | `ScheduledWorkoutExerciseDao.findForSession`, `.loggedSetsOf` |
| The previous-session lookup with its three fallbacks (about 150 lines) | `ScheduledWorkoutExerciseDao.previousLoggedSets` |
| Update-or-insert the entry, delete the sets, insert them again, in a transaction | `ScheduledWorkoutExerciseDao.saveLoggedExercise` |
| Swapping an exercise for the day | `ScheduledWorkoutExerciseDao.swapExercise` |
| Marking the session done with its notes | `ScheduledWorkoutDao.completeSession` |

The screen went from 3,335 to 3,106 lines and from 16 raw `select`/`update`/`delete`/
`into`/`transaction` calls to none; its `drift` import is gone. The DAOs are the ones
the sync engine already calls, `AppDatabase` already exposes both, and the new methods
need no code generation: the generated mixins already expose the tables they read, and
the sets table is reached through `attachedDatabase`.

**What stayed in the screen, on purpose.** Everything about the *widget*: reading the
text fields (`_setsToStore`), the comma-for-point handling, the rule that a set exists
when a weight or reps were typed, the 6 to 10 RPE window, the 800 ms debounce, the
focus handling that makes "leave a set saves it now" true (`flushIme`,
`_saveBeforeLeavingSet`), and `_saveQueue`. These are input rules and timing, and the
two widget tests that pin them (`next_set_saves_test.dart`) still pass untouched. The
DAO takes values, already parsed, as `LoggedSetInput`s, so it stores what it is given
and has no opinion about what a keyboard produced. The same split the API rules use:
a range belongs where the request is built.

### 10.2 Two behaviours that changed, and one that did not

**The swap now looks for the slot's entry before inserting one.** `_saveCurrentExercise`
has always guarded against two saves that both start from "no entry yet" by looking
first. `_replaceCurrentExercise` had no such guard: handed no id, it inserted. A save
that had committed its entry but not yet reported the id back to the screen (the id is
stored only after the commit) could therefore be followed by a swap that added a second
entry for the same slot. Both now go through the same find-or-create, so there is one
place that can be wrong. This is a fix to a path nothing exercised, not a feature, and
a test pins it.

**The fields are read in one pass before the transaction, not between its awaits.**
The old code read each controller's text inside the transaction, after earlier awaits,
so a long exercise could be saved from values that changed while it was saving. It is
now a snapshot. No test could tell the two apart; the second is simply the one that
cannot produce a log that never existed on screen.

**The lookup still ignores a session's sync status, as before.** `getForDate` hides
`pendingDelete` sessions and the previous-session lookup does not. That looked like a
rule held in only one of two copies. Checking it: a session is hard-deleted today
(`removeScheduled`), and `markScheduledWorkoutPendingDelete` had no callers (it has
since been deleted, §14), so no session is ever `pendingDelete` and the difference
cannot show. Behaviour is unchanged. If that status comes back for sessions, the
filter belongs in `previousLoggedSets`, now the only place to put it.

### 10.3 Why nothing said it was in the wrong place

The compiler had no objection: a widget may call a database. The tests passed, because
the one that covered the save was a widget test, and a widget test of a database write
passes whether the write lives in the widget or in a DAO. What made the placement
expensive was not any failure but what it ruled out. The code with the most sync
post-mortems (`docs/sync-concurrent-runs.md`, `docs/test-phone-findings-2026-10.md` §8)
could only be tested by building 3,000 lines of screen around it, and so the invariants
those documents state in prose (the replace is atomic, a first save makes one entry, a
write to a synced row marks it for pushing) were written down and never asserted.

`test/gym/active_workout_dao_test.dart` asserts them, in sixteen tests with no widget:
the replace is atomic (a trigger refuses the second insert and the first log survives),
two first saves made together make one entry, replacing a synced entry's log re-queues
it, a swap finds the slot's entry, the previous-session lookup's fallbacks each find
what they should and nothing they should not, and completing a session re-queues it.
They were checked by breaking the code: removing the transaction fails two of them,
and so does removing the find-before-insert.

### 10.4 What a reader should know

* **A new write the active workout needs goes in `ScheduledWorkoutExerciseDao` or
  `ScheduledWorkoutDao`, taking values.** Writing columns only is the rule. The
  database marks a synced row for pushing by itself (`sync_triggers.dart`); a method
  that sets `sync_status` by hand overwrites states like `pendingDelete`, which is the
  bug the comment above `skipWorkout` records.
* **Replacing a log re-queues the owning entry on purpose.** `workout_set_table` is an
  owned list, so any change to its rows marks the entry, because the push sends an
  exercise's whole log whenever any set in it is new. A test that expects a re-save of
  unchanged values to leave a synced entry synced is wrong (mine was, first).
* **Two methods nobody called were left here and removed afterwards (§14).**
  `WorkoutDao.getPreviousWorkoutSetsForExercise` was an older, different previous-sets
  lookup (it passed a workout-exercise id where a scheduled-exercise id belongs), and
  `markScheduledWorkoutPendingDelete` had no callers.

### 10.5 The lesson

**Where a write lives decides what you can prove about it.** The save logic was
correct, and had been made correct by hand through several incidents. But code that can
only be reached through a widget can only be argued for in prose, and prose is not
checked when someone edits the code. Moving persistence below the widget did not change
a line of what the app does for the trainee; it changed what can be asserted about it.
That is the test for whether something belongs in a DAO: could you state its invariant
in a one-line test, if only you could call it?

---

## 11. One reader for the API's error code

§4.7 found the server's `error` code read out of a `DioException` at eight places in
six files, two of them screens. This section records replacing that with one function.

### 11.1 What changed

`apiErrorCode(Object? error)` in `lib/core/network/api_error.dart` returns the string in
`{ "error": "…" }` on a refusal's body, or null for anything else: not a Dio error, no
answer at all (offline, timed out), a body that isn't a JSON object, an `error` that
isn't a string. All six files use it:

| File | Was |
|---|---|
| `auth/data/Models/auth_failure.dart` | three `data is Map<String, dynamic> && data['error'] == …` tests |
| `exercise_demo/data/exercise_demo_api.dart` | `data is Map ? data['error'] as String? : null` |
| `trainer_console/data/trainer_licence_api.dart` | the same `is Map` test for `not_a_trainer` |
| `trainer_console/data/trainer_licence_repository.dart` | `codes[data['error'] as String?]` |
| `food_tracking/presentation/view/food_tracking_screen.dart` | `e is DioException && e.response?.data is Map ? (e.response!.data as Map)['error'] : null` |
| `settings/settings_screen.dart` | the same, spelled for `subscription_not_cancelled` |

Both screens stopped importing `dio`: the analyzer reported the import unused, which
is the check that they no longer unwrap a transport type. The licence repository still
reads `message`, `seatsUsed` and `seatLimit` from the body itself, because those are
payload and not the code; only the code moved. The console repository's
`unknownExerciseIds` and the sync service's `id`/`ids` are other keys, so they were left.

**Two behaviour differences, both toward safer.** A body whose `error` is not a string
(a number, say) used to throw a cast error in the demo and licence code and now reads
as "no code". And two sites required the map to be a `Map<String, dynamic>`; the helper
accepts any `Map`, which a decoded JSON object always satisfies.

### 11.2 A revision to the plan

§6.2 said the two screens should go "back through their repositories", so that they
would catch their feature's own failure type. That was not done, and on looking at the
two screens it should not be. Account deletion needs one yes/no (was the subscription
the reason?) and the tracked-nutrients screen maps two codes to two sentences. A typed
failure for each means a new enum, a new catch in the repository and a new branch in
the screen, to carry one boolean and two cases. What was wrong in those screens was
that they took apart `DioException.response.data`, and the helper ends that. They still
know a code string, as `classifyAuthError` in the data layer does, and if a third code
appears in either, that is the point to give it a type.

### 11.3 Why nothing said it was wrong

All eight reads were correct. The defect was the number of places that each decide what
an unexpected body means, and a wrong decision there shows up only on a body no test
sends: a proxy's HTML error page (`data` is a `String`), a 500 with no body, an `error`
that is a number. The cast in `data['error'] as String?` was the one real hazard, and it
throws a `TypeError` inside a `catch` that was written to handle the error it just
caused. `api_error_test.dart` sends each of those bodies once, to one function.

### 11.4 The lesson

**When several callers each unwrap the same envelope, "what if it is malformed?" has
several answers, and the callers that nobody tests give the wrong ones.** Put the
unwrapping where a single test can reach every shape, and leave the callers with only
the question they are really asking: *which refusal was that?*

---

## 12. The last two `core/` → chat imports

Two `core/` files still reached into the chat feature (§4.4): the push decoder and the
navigation bar's badge. Both are fixed by moving the file to the side of the line it
belongs on.

**`chat_push_decoder.dart` → `feature/chat/data/`.** It decrypts a chat message for a
notification and imported four chat internals (key store, crypto, attachment labels,
body codec), so it was chat's code filed under `core/services/`. Its one importer is
`main.dart`, which already imports chat. Where it lives does not matter to the
background isolate it runs in: that isolate has no service locator and takes what it
needs from the platform keystore either way.

**`UnreadBadge` → `core/widgets/`, whole.** The plan said to move only the colours into
`design_tokens.dart`. The navigation bar borrows three things from the badge, its
background, its text style and the `99+` cap, and the widget's own comment explains why
they sit beside the pill: "a count that renders one way in the inbox and another on the
tab that leads to it is worse than either on its own". Splitting the colour into the
token file and leaving the shape in the widget would have put one rule in two places to
satisfy a folder boundary. Moving the widget keeps the pill, its colour and its cap
together and lets chat, the console shell and the nav bar all import it from `core/`.

Pure moves: six files re-imported, no content changed. After them `core/` files that
import a feature are four: `app_router.dart` and `service_locator.dart` (composition
roots, which §7 keeps), `user_goals_provider.dart` (a provider reading the food and
weight repositories) and `token_refresh_service.dart` (reading the auth repository).
The last two were never on this plan; they are the next place to look if the layering
matters again.

**The lesson is the one from §4.4, one more time:** a folder is a promise nothing checks.
When a file imports only one feature's internals, that feature is where it lives.

---

## 13. File names

§3 listed the naming drift: a `Models/` folder and `chatOutbox_*` files, plus two
PascalCase files and two stubs that earlier steps deleted. Seven files were left:

| Was | Now |
|---|---|
| `feature/auth/data/Models/{auth_failure, auth_response_model, minimum_age, account_type}.dart` | `feature/auth/data/models/…` |
| `core/database/tables/chatOutbox_table.dart` | `chat_outbox_table.dart` |
| `core/database/daos/chatOutbox_dao.dart` and `chatOutbox_dao.g.dart` | `chat_outbox_dao.dart`, `chat_outbox_dao.g.dart` |

The four models were renamed with the same import-rewriting script as §9 and eight
files re-imported. The drift pair needed hand work for a reason worth knowing: the
generated file begins `part of 'chatOutbox_dao.dart';`, a reference to its source by
name that the compiler checks and nothing else does. It could not be regenerated here
(`docs/trainer-body-measurements.md` §10: `build_runner` needs a temporary analyzer
upgrade on this toolchain), so the rename was made with `git mv`, the `part` and
`part of` lines and `app_database.dart`'s four references were edited, and the
chat-outbox tests that use the renamed table passed. Drift names its output after the
source file, so the next regeneration produces `chat_outbox_dao.g.dart`, the same name.

**One thing to do on a Windows or macOS checkout.** `Models` to `models` changes only
the case of a folder name. Git records that as a delete and an add and a pull normally
applies it, but a case-insensitive file system can leave the old name behind. If
`feature/auth/data/Models` is still there after pulling, delete it; nothing refers to
it.

The two `file_names` lints on the old drift names are gone, and no Dart file or folder
under `lib/` or `test/` now has an upper-case letter in its name. The analyzer's `file_names` rule is on in this project and now has nothing to
report, so a new offender will show up as an info as soon as it is written.

---

## 14. The two uncalled methods

§10 found two methods in `WorkoutDao` with no callers and left them for their own change.
This is that change: both deleted, 53 lines, nothing else touched.

| Method | Why it was dead |
|---|---|
| `getPreviousWorkoutSetsForExercise` | A second "previous sets" lookup, beside the one the active workout actually uses. It was also wrong: it took the *workout exercise* ids it found and read sets by them as though they were *scheduled exercise* ids, two different id spaces, so it could only return nothing or the sets of an unrelated entry whose id happened to match. Left in place it was the obvious thing for the next person who wanted previous sets to reuse. |
| `markScheduledWorkoutPendingDelete` | Wrote status 3 on a session. Sessions are hard-deleted (`removeScheduled`), so it was never called and nothing creates the state it names. |

Both were checked for callers in `lib/`, `test/`, `e2e/` and the docs before the delete,
not only by the analyzer, which does not report an unused public method. Removing a
method is the one kind of change where a green test suite proves little (an unused
method has, by definition, no test to fail), so the evidence is the search, and git
keeps the code if a reason to want it back turns up.

**The lesson is §4.5's again, for methods:** an unused file is invisible to the
analyzer, and so is an unused public member, and the cost of leaving one is paid by
whoever finds it and assumes it is the supported way. The wrong one here would have
looked more official than the right one, because it sat in the DAO and the right one
sat in the screen.

---

## 15. November 2026: counting queries is not reading them

A second pass over both halves, a month on, run the same way as §1. It reports only
what changed since October and what October got wrong. Nothing here has been
refactored. Line references are to the commit that adds this section.

### 15.1 What a month changed

| Measure | October | November |
|---|---|---|
| `active_workout_view.dart` | 3,335 lines, 16 raw drift queries | 3,106 lines, **0** raw queries (§10) |
| Largest trainer console service on the API | `TrainerConsoleService`, 1,574 | `TrainerClientProgressService`, 575 (§9) |
| `main.dart` | 1,026 | 1,122. Still only the composition root and the three gates, so §6.3 stands |
| `core/` files that import a feature | 16 | 6. Two are the composition roots §7 keeps, `user_goals_provider` was accepted in §4.4, `token_refresh_service` reads auth's repository, and **two are new**: `core/avatars/` imports chat's data layer (§15.4) |
| API controllers holding an `AppDbContext` | — | 0. Six services hold one, `AuthService` among them (§7) |
| API error bodies | two dialects | still two, but `ApiErrorShape.cs` adds `status`, `message` and `errors` to every one, which settles §4.7 on the server without rewriting a body |
| `sl<AppDatabase>()` in feature code | — | 47, of which **27 are in `edit_view.dart`** |
| Presentation files with raw `select`/`update`/`delete`/`into` | — | 7, five of them in `gym_tracking/presentation/view/workouts/` |
| Folders touched per recent commit | — | 1 to 6. The six-folder commit (`52de45d7`, a session is never both completed and skipped) changes the device, the API and both test suites for one rule. That is what a rule kept on both sides costs, not scatter |
| Active client on the console | — | one `ActiveClientProvider`, built once at `trainer_console_home.dart:160`. Compliant |

`create_view.dart` and `edit_view.dart` were measured again as a merge candidate and
§5's verdict holds: of 28 and 30 methods they share two, `build` and
`didChangeDependencies`, and the lines they share are imports, `l10n` lookups and
`crossAxisAlignment`. One is a wizard and the other manages plans.

So most of October's plan worked. The finding this pass is about a verdict October
reached, not a file it missed.

### 15.2 The verdict that was wrong

§4.2 cleared these two screens with a count: "They go through DAOs (6 and 20
references) with few raw queries (7 and 4). They are large, but large is not the same
as misplaced." That sounds right, and it measured the wrong thing. A count of raw
queries says how much a screen does outside its DAOs. It says nothing about *which
rules* those few queries carry. Four queries are cheap if they read a colour, and
expensive if each one is the only copy of a rule the database depends on.

When the four were read rather than counted, one turned out to be a copy of a rule the
DAO already owns, which had missed the fix the DAO's copy got. Another was one of four
copies of a rule that has no home at all.

### 15.3 The third caller

`WorkoutPlanDao.deletePlanKeepingHistory` (`workout_plan_dao.dart:300-340`) removes a
plan's sessions. It skips completed sessions, skips any session with a logged set,
deletes each remaining session's `scheduledWorkoutExerciseTable` rows before the
session, and does all of it in one transaction. Its doc comment tells the story behind it:

> The workouts list used to mark *every* session of the plan for deletion, logged ones
> included, and the server then deleted that training history for good. The plan
> editor did the opposite and left even the future, never-trained sessions behind on
> the calendar. Both call this now.

Two screens disagreed about one rule, one of them lost training history, and the fix
gave the rule one home with both callers going through it. That was the right fix,
done well.

There was a third caller. Switching a plan to free choice (`edit_view.dart:436-447`)
removes the plan's sessions from tomorrow on, and it does so with its own `delete`:

```dart
await (db.delete(db.scheduledWorkoutTable)..where(
  (t) =>
      t.workoutPlanId.equals(plan.id!) &
      t.scheduledDate.isBiggerOrEqualValue(normalizedToday),
)).go();
```

It checks for no logged sets, deletes no children and uses no transaction. Each of those
gaps has its own consequence:

- **The children are orphaned.** Foreign keys are not enforced on the device
  (`docs/sync-architecture.md`), so the session's exercise rows stay behind,
  pointing at nothing. Confirmed by reading.
- **Logged history can go with the session.** Every step that gets a logged set into
  the window can be reached from the Gym tab. The active workout saves each set as the
  user leaves it, before the session is completed (`_saveBeforeLeavingSet`). A session
  that isn't completed offers *Postpone* (`scheduled_workouts_view.dart:526-600`), and
  `postponeWorkout` (`scheduled_workout_dao.dart:173`) has no guard. So: start a
  session, log two sets, leave it, postpone it to tomorrow, and switch the plan to free
  choice. The device deletes the session. The trigger records a server DELETE for it, as
  it should for any row with an id, and the API removes it without a guard
  (`ScheduledWorkoutRepository.cs:343-348`). This is the same history loss the DAO
  comment describes. Every step has been checked by reading the code. It has not been
  reproduced on a phone.

#### Why nothing said so

Every layer did its job. The triggers recorded the deletion correctly, because a
deleted synced row with an id *should* produce a server DELETE. The sync pushed it
correctly. The API did what it was asked. None of that is an error to the analyzer, and
no test exercises the free-choice toggle: the tests of the DAO's rule go through
`deletePlanKeepingHistory`, which this path never calls. The fix that gave the rule one
home was tested, and its test passes, because it tests the home rather than whether
everyone moved in.

### 15.4 The findings, ranked

| # | Finding | Evidence | Cost of leaving it | Blast radius to fix |
|---|---|---|---|---|
| 1 | The free-choice toggle bypasses `deletePlanKeepingHistory` (§15.3) | `edit_view.dart:436-447` against `workout_plan_dao.dart:300-340` | A path, reachable from the UI, to losing logged history on device and server, plus orphaned rows | 1 view, 1 DAO method (the existing loop, taking a from-date), 1 DAO test. No migration, no change on the wire |
| 2 | "One plan is active" exists in four copies and none of them is in the DAO | Deactivate all, then activate one: `create_view.dart:277-296`, `edit_view.dart:226-236`, `workouts_list_view.dart:46-52`, and the CSV import in `workout_dao.dart:970-972`. None runs in a transaction. `WorkoutPlanDao` has `getActivePlans`, plural, and no setter | The next caller (a restore, a plan from a trainer) writes a fifth copy. A crash between the two writes leaves no plan active, and the triggers push the half-done state as separate updates | `WorkoutPlanDao.setActivePlan(int id)` in a transaction, 4 call sites, 1 DAO test |
| 3 | `core/avatars/` depends on chat's data layer | `avatar_provider.dart:4-5` imports `chat/data/chat_attachment_file.dart` and `image_downscale.dart`. `avatar_repository.dart:5` imports `chat_attachment_transfer.dart` | `core` again can't be read or tested without a feature, the §4.4 problem coming back one import at a time. Chat's attachment rules (`docs/chat-attachments.md`) apply to avatars without anyone having decided they should | About 5 files, imports only. Which way the files move depends on what the three helpers contain, so read them first: generic helpers go to `core/`, and if they carry chat rules, avatars moves into a feature |
| 4 | API `Repositories/` holds files that aren't repositories | `ClientDayWindow.cs`, `CycleCalendar.cs`, `MealCategory.cs`, `ClientTrainingStats.cs`, `DbContextExtensions.cs` | A small reading tax. `ClientDayWindow` is the rule CLAUDE.md sends readers to, and it is filed as data access | See §15.5, not worth it |

Finding 2 is finding 1 caught before it went wrong. Nothing has gone wrong with it
yet, and it is exactly the state the session rule was in before its incident: one rule
in several hand-typed copies, with nothing to make them agree. The time to give it a
home is before the copies disagree, not after.

### 15.5 The plan

**Now**, each step a change of its own, checked with `flutter analyze && flutter test`:

1. **Route the free-choice toggle through the DAO.** Split the loop in
   `deletePlanKeepingHistory` into a private helper that takes an optional from-date,
   and expose "remove this plan's unlogged sessions from date D". The toggle calls it.
   The test that earns its place under `docs/testing-guidelines.md` §2 tests the rule,
   not the toggle: *a plan's sessions are removed only while nothing is logged on them*.
   Give a future session a logged set, call the method, and the session and its set
   survive.
   **Done: see §15.7.**
2. **`WorkoutPlanDao.setActivePlan(int id)`**, deactivate-then-activate inside one
   transaction, called from all four places. Test: after any call, exactly one plan is
   active, and it is the one asked for.
   **Done: see §15.8.**

**Next:**

3. Finding 3, after reading the three chat helpers.
   **Done: see §15.9.**
4. The rest of `edit_view.dart`'s 27 `sl<AppDatabase>()` calls, each moved behind a DAO
   method when the screen is next changed for a feature, one behaviour per change, the
   way §6.2 handled file names. Not as a sweep, because most of those calls are
   reads, and a read in a screen is a tidiness question, not a correctness one.

**Not worth it:**

- **Moving `ClientDayWindow` and its neighbours out of `Repositories/`.** It means
  namespace and `using` churn across most services for the sake of a folder name, and
  `grep` already finds them.
- **Reopening anything in §6.3.** Nothing measured here changes those verdicts.
  `main.dart` grew by 96 lines and still holds only what §6.3 said it should.

**Deliberately not changing:** `ApiErrorShape` (it closes §4.7 on the server without a
breaking change), the single `ActiveClientProvider` with Client Detail's route argument
as the documented exception, the composition roots in `core/` (§7), and keeping
`create_view` and `edit_view` apart (§5).

### 15.6 The lesson

**A rule fixed by unifying its callers is fixed only if you found all the callers.**
The usual way to check is to search for calls to the new method, and that finds exactly
the callers you already moved. The one that matters is the caller you never moved,
because it doesn't call the method. You find it by searching for *the rule's
shape*: a `delete` on `scheduledWorkoutTable` with a `workoutPlanId` predicate, or an
`update` that writes `isActive`. Searched that way today, the session delete turns up
in the DAOs and in the free-choice toggle, which is how this one was found.

**Count to find where to look, then read.** §4.2 was a reasonable measurement turned
into a verdict one step too early. Line counts, query counts and import counts are good
at pointing to where to look, and they can't tell a raw query that reads a colour from
one that is the only copy of a rule about deleting history. A low number clears nothing
until someone has read what it counts.

**A correct layer underneath doesn't make the caller correct.** The triggers, the
sync and the API each did exactly what they were built to do, and together they carried
a wrong deletion all the way to the server faithfully. That is what makes this kind of
defect expensive: the better the machinery under a screen, the more reliably it carries
out the screen's mistake.

### 15.7 Step 1, done

The loop that decides which of a plan's sessions may go was lifted out of
`deletePlanKeepingHistory` into a private `_removeUntrainedSessions(planId, {from})`,
unchanged except for the optional lower bound on `scheduledDate`. Two public methods
call it: `deletePlanKeepingHistory`, which wraps it in a transaction with
`markPlanPendingDelete` exactly as before, and the new
`removeUntrainedSessions(planId, from:)`, which wraps it in a transaction of its own.
The free-choice toggle in `edit_view.dart` now calls the second and no longer
touches `scheduledWorkoutTable`.

Two decisions deserve a sentence each.

**The rule stayed one loop, not two methods that agree.** The alternative was a
second, date-bounded copy of the loop beside the first. That would have been
correct today, and it is exactly the arrangement this section is about: two copies
of one rule, waiting for someone to change one of them. With the date as a parameter
of the only copy, a change to what "trained" means (a skipped session, say) reaches
both callers or neither.

**"Tomorrow" is a calendar day now.** The toggle used to compute it as local midnight
plus 24 hours, which on the day clocks change is 23:00 or 01:00, not midnight. It now
builds `DateTime(y, m, d + 1)`. A session's `scheduledDate` is the user's local
midnight (`docs/trainer-console-session-dates.md`), so the bound is the same kind of
value it is compared with. This is the only behaviour change besides the fix itself.

**The test** (`gym_tab_sessions_test.dart`, "switching to free choice takes only
untrained sessions from the day on") pins the rule, not the screen, as
`docs/testing-guidelines.md` §2 asks. Today's session, an untrained session tomorrow
and a session tomorrow with one logged set go in. Afterwards today's session and the
logged one are left, only the logged one's exercise row remains, and its set is still
there. To check that the test can fail, the logged-set guard was removed for one run:
the test failed with only today's session left, then the guard was restored.

`flutter analyze` on the three files reports nothing new (two unused private methods
and two infos in `edit_view.dart` were already there). `flutter test` passes
everything except 41 cases in the three `chat/*crypto*`/`chat_key_store` files, which
fail before they start because `flutter pub run webcrypto:setup` has not been run on
the machine. The web build and the Playwright run are CI's.

### 15.8 Step 2, done

`WorkoutPlanDao.setActivePlan(planId)` is now the device's only write of
`isActive`, apart from the sync pull, which copies the server's value over a clean
row and should keep doing so. It runs two updates in one transaction: every *other*
active plan off, then this one on if it isn't already.

The four copies it replaces came in two shapes, and finding that took reading them, not
counting them. The plan editor and the workouts list switch an *existing* plan on. The
plan wizard and the CSV import switched everything off first and then *inserted* the
new plan already active. The second shape doesn't need a method of its own. The new
row is inserted with the column's default, `false`, and handed to `setActivePlan` like
any other plan. The import already ran in a transaction, so its call nests inside it,
and the plan only becomes active once its workouts are in, which is what the old code
did with its final update.

**Why both predicates are narrower than the old writes.** The old "deactivate" matched
every active plan, the one about to be activated included, and the old "activate"
matched the chosen plan whatever its state. So choosing the plan that was already
active wrote it `false` and then `true`. Each write is a change to a pushed column,
so the database marked an already synced plan dirty and the next push sent a plan
that hadn't changed. Excluding the chosen plan from the first update and requiring
`isActive = false` in the second means choosing it again changes no row. That's
the second test in `test/gym/active_plan_test.dart`: two synced plans keep sync
status 1 after the active one is chosen again.

**What the transaction buys.** Between the two writes, the old code had a moment with
no plan active. The Gym tab reads that state, the push could pick it up, and a failure
there left it for good. In one transaction no reader sees it, and the push only ever
sees the before or the after.

One fix came along with it. The plan editor's `_setActivePlan` called `setState`
after its awaits without checking `mounted`, unlike the workouts list's copy. It
checks now. That's what four copies look like after a while: the same code, each
with different small fixes.

The first test sets up the state the old code could leave behind, two plans active
at once, and checks that choosing a third leaves exactly that one active, and
that choosing back works too. With the deactivate write removed for one run, it fails
with all three plans still active. `flutter analyze` over the DAOs and the workout views
reports 29 issues, the same 29 as before the change. `flutter test` passes 1,180, with
the same 41 `webcrypto` cases failing for the same reason as in §15.7.

### 15.9 Finding 3, done: chat's helpers were everyone's

The finding was written as "`core/avatars` borrows chat's data internals", with the
direction of the fix left open until the three files had been read. Reading them
answered it, and so did listing who else imports them:

| File | What it is | Importers outside chat |
|---|---|---|
| `chat_attachment_transfer.dart` | A bare `Dio` that PUTs and GETs bytes against presigned storage URLs, deliberately without `ApiClient`'s JSON content type, bearer header and refresh-on-401 | avatars, progress photos, both exercise-demo providers |
| `image_downscale.dart` | Decode, resize to 1,600 px, re-encode as JPEG, average colour | avatars, progress photos |
| `chat_attachment_file{,_io,_stub}.dart` | Read, write and delete bytes at a path, with a no-op stub on the web, where `dart:io` cannot be compiled | avatars, exercise demos, the catalogue's images |

None of them contains a chat rule. The rules chat has for attachments (the
per-attachment key inside the encrypted envelope, the 45-day retention, the permanent
on-device store) live in `chat_attachment_sender.dart`, `attachment_store.dart` and the
codec, and those stay in chat. What the avatars import was general-purpose code
that chat happened to write first. Four other features had already found it and
were importing it from chat too. Avatars were just the one that lives in `core`,
and `core` is the only folder where importing a feature counts as a fault. So
the finding was the visible end of a wider misplacement, and moving avatars into a
feature (the other direction the plan allowed) would have left the other four
importing chat.

**What moved.** `chat_attachment_transfer.dart` went to `core/network/`, beside
`shared_http_adapter`, because it is an HTTP client. The downscaler and the three file
files went to `core/utils/`, the three together because `chat_attachment_file.dart` is a
conditional export that names its two implementations by relative path. That's five
renames and 21 one-line import rewrites, with no other line changed. `core/` now imports
from a feature in four files, every one of them accepted in §7 or §15.1.

**What did not: the names.** `ChatAttachmentTransfer`, `readAttachmentBytes` and the
rest still say "chat" and "attachment". Renaming them would have doubled the change
(11 Dart files for the class alone) and made the prose in five docs that describe
chat's design under those names wrong. The import path is what fixes the layering.
The name only misleads a reader who stops at the name, and each file's doc comment says
what it does. If one of these is ever changed for a non-chat caller, that is the
moment to rename it, in the same change, as §6.2 handled file names.

**Why nothing said so.** A Dart import is a path, and a path into a feature compiles
exactly like a path into `core`. No lint forbids it, and every test passes either way
because the code is the same code. The only thing that ever reported this was a grep
for `core/` importing `feature/`, run by hand in a review. The lesson is the one under
§4.4, seen from the other side: **shared code gets written inside the first feature
that needs it, and stays there after the second, third and fourth come to use it.**
Nobody decides it belongs to chat. It's just never moved. "Who imports this from
outside its folder?" is the question that finds it, and the answer is usually more
than the caller you came in through.

Checked with `flutter analyze` over the whole project (121 issues before the move, the
same 121 after) and `flutter test` (1,180 passing, the same 41 `webcrypto` cases failing
as in §15.7).
