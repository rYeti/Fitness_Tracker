# Six findings from a test phone, and what each was really about

> **Note (2026-11-16):** `contrast_test`, `food_row_tap_target_test`, `test-phone-findings.spec.ts`, `seed-review-data.mjs` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A test-phone pass in October 2026 turned up six small-looking problems.
Checking the fixes in a browser turned up a seventh (§7), and six smaller
ones besides (§8). The six:

1. Some German exercise descriptions read like machine translations.
2. The test data's workouts showed with no exercise names.
3. In the dark theme, white text on the orange buttons looked thin.
4. The Food tab's rows had tap targets measuring 48×40, under the 44 px minimum.
5. The German plan name read "Tarif Free".
6. An active workout's weight field showed "0.0", not empty and not a German "0,0".

None of them was what it looked like. Two came from data the code trusted
without checking. Two were caused by a layer the fix had never looked at. One
was a test that measured the wrong pair of colours. The last was a number
printed by a function that was never meant for display. This document covers
each one, then the shape they share.

Line references are to the commit that introduced this document.

---

## 1. The German catalogue had never been translated

### What was there

The built-in exercise catalogue is 873 exercises, bundled with the app
(`lib/core/seed_exercises_data.dart`, generated from
`exercises/exercises.csv` by `tool/generate_seeds.py`). It looked translated:
every exercise had a `nameDe`, 868 had a `descriptionDe`, and the German text
was full of German words. Here is the bench press:

> Lie Rücken on a Flachbank Bank. Using a medium width grip … between the
> Unterarme and the Oberer arms), lift the Stange from the Ständer…

That isn't a bad translation. Nothing was translated at all. The text came
from `tool/translate_local.py`, which advertised "no API key required". It ran
the English text through a find-and-replace dictionary of gym nouns:
back → Rücken, flat → Flachbank, bar → Stange. The sentences, their grammar
and their word order stayed English. Because the dictionary matched words,
not meanings, it also swapped English *verbs* for German *nouns*:

| English in context | Became | Because |
|---|---|---|
| "**Lie back** on a flat bench" | "Lie **Rücken** on a **Flachbank** Bank" | back (the body part) → Rücken; flat (as in flat bench) → Flachbank |
| "**lower** yourself downward" | "**Unterer** yourself downward" | lower (as in lower back) → Unterer |
| "**step** under the bar" | "**Stufe** under the Stange" | step (as in step platform) → Stufe |
| "**press** your upper body" | "**Drücken** your Oberer body" | press (the lift) → Drücken |

The names had the same problem in a milder form: "Fortgeschritten Kettlebell
Windmühle" (the adjective has no ending), "Langhantel Curls Liegend Against An
Schrägbank" (half English). The repo also had a real translation script,
`tool/translate_exercises.py`, which calls the Claude API. It never ran
usefully, because it skips every exercise already in its cache, and the
word-swap script had filled that cache.

### Why nothing caught it

Every check you could reasonably write passed:

- **Every field was present.** `nameDe` was non-null for all 873.
- **The text was German-ish.** Any heuristic that looks for umlauts or German
  nouns finds plenty.
- **The pipeline looked complete.** CSV → JSON cache → generated Dart. Each
  step did exactly what its code said.

The only test for "is this German?" is a German reader, and the first one was
a person holding the test phone.

### What changed

- **The catalogue is translated.** All 873 names and 868 descriptions were
  translated in this change, batch by batch. Translators used standard German
  gym vocabulary (Langhantel, Kurzhantel, Kniebeuge, Kreuzheben, Klimmzug,
  Faszienrolle for the SMR exercises) and the "du" form the app uses
  everywhere else. Imperial measurements became metric ("18–24 inches" →
  "45–60 cm"). Each description keeps the trailing "…" where the English
  source is cut off at 400 characters. The result is
  `tool/translations_de.json`, and `generate_seeds.py` turned it into seed
  v2.
- **Installed devices get it too.** That needs its own section (below).
- **`translate_local.py` is deleted** so nobody can regenerate the word swap.
  `translate_exercises.py` takes `--force` to retranslate cached entries,
  and its prompt now asks for "du" and for the trailing "…" to be kept.
- **Two exercises shared a German name.** "Decline Smith Press" and "Smith
  Machine Decline Press" are the same movement in the source data. The first
  now reads "… (weiter Griff)", which matches its description.
  `exercise_seed_test.dart` now asserts that every bundled exercise has a
  German name and that no two are the same.

### Why "only fill in what's missing" stopped being right

`seed_exercises.dart` runs once per `kExerciseSeedVersion`. On a device that
already had exercises, it called `_backfillTranslations`, which updated a
built-in row only if its `nameDe`, `descriptionDe` or `description` was
**null**. That was correct while a new seed could only *add* translations
nobody had yet. It is wrong the first time a seed *corrects* one: every phone
that had run v1 held non-null word-swap German, so a fill-in-the-blanks pass
would have sent the fix to new installs only. The people who reported the
problem would never have seen it fixed.

`_refreshTranslations` (`seed_exercises.dart:106`) treats a version bump as
"the bundled text changed". It updates every built-in row, matched by English
name, whose text differs from the seed. That is safe for two reasons. It runs
only when the version advances. And built-in rows have no sync trigger
(`sync_triggers.dart` dirties `exercise_table` only `WHEN is_custom = 1`), so
rewriting them marks nothing to push. Custom exercises are never touched,
even one whose name matches a built-in. The new test in
`exercise_seed_test.dart` pins both halves.

---

## 2. A blank name was an empty string, not a missing one

### What the phone showed

The review seed (`e2e/tools/seed-review-data.mjs`) creates eight exercises
for its trainee, including "Back Squat" and "Bench Press", and builds two
workouts from them. On a German phone, those workouts listed their exercises
with no names at all.

### The chain

1. The seeder sent each exercise without a `nameDe`.
2. The API's `ExerciseRequestDto.NameDe` defaults to `""`, so the server
   stored an empty string.
3. The pull wrote `e['nameDe'] as String?` into the device's column. That is
   still `""`.
4. Both copies of the display rule said:
   ```dart
   languageCode == 'de' && nameDe != null ? nameDe! : name
   ```
   `""` is not null, so a German phone showed `""`.

Every screen that names an exercise goes through that rule: the active
workout, the editors, the exercise list. The fallback that does exist,
`?? l10n.unknownExercise`, only fires when the *exercise* is missing, never
when its name is empty.

The test data only made this visible. Real users already had it.
App-created custom exercises are uploaded with `'nameDe': e.nameDe ?? ''`, and
trainer-created ones with `'nameDe': ''`. So on any second device, after a
reinstall, or for any exercise a trainer gave a client, a German phone showed
no name.

### Why nothing caught it

`String?` lets the compiler tell "no value" from "a value". It has no way to
know that this API uses `""` to mean "no value". The null check was a correct
answer to the wrong question. Nobody spotted it because built-in exercises
always have a real German name, and that is all anyone tested with.

### What changed

There is now one rule, `localizedExerciseText` (`exercise.dart:34`), and both
`Exercise.localizedName` and the `ExerciseTableData` extension in
`exercise_dao.dart` go through it. It treats empty and blank text exactly as
it treats null. The two copies had been identical by coincidence; now they are
identical by construction.

### The second bug on the same path

The seeder's `targetMuscleGroups` were names (`'Quads, Glutes'`), and the
trainer path sends `''`. The device stores muscle groups as comma-separated
`MuscleGroup` indices, and `ExerciseDao.entityToModel` ran `int.parse` on each
part. That throws on both inputs. Every workout is built through
`entityToModel`, so one such exercise took down its whole workout's detail
screen and the exercise list. The active workout reads raw rows and survived,
which is why the phone showed nameless exercises rather than a crash.

`parseMuscleGroups` (`exercise.dart:51`) now keeps every part it can read and
drops the rest. A muscle group is a label, and losing one is better than
losing the screen. `Exercise.fromMap` and the DAO's muscle-group filter use
it too. The seeder now sends indices (`'5'`, `'0,4'`) and a real German name
and description for each of its eight exercises.

---

## 3. The test measured a pair the screen never drew

### What was there

The dark theme filled every `FilledButton` and the FAB with the raw brand
orange #FF6B3E, under white text. That pair is **2.83:1**. Button labels are
16 px w600, which is not "large text" under WCAG, so they need 4.5:1, and
2.83:1 fails even the 3:1 large-text bar.

This was not an unknown problem. `design_tokens.dart` already explained that
white on #FF6B3E fails, and the light theme had moved to `forgeOrangeOnLight`
(#B24B2B, 5.32:1) because of it. The same comment also said:

> Dark surfaces keep [forgeOrange]: it measures 4.94:1 on [cardDark] and
> 5.89:1 on [surfaceDark], so darkening there would cost brand fidelity for
> no accessibility gain.

That sentence is true about **orange text on a dark card**. A button is
**white text on an orange fill**. That pair doesn't involve the card at all,
and it is 2.83:1 in either theme. The design review's "dark theme verified"
pass (`frontend-design-review.md` §9e) measured orange against dark surfaces
and concluded the dark theme needed nothing. `contrast_test.dart` checked
`onPrimary` against `primary`, but only for `lightTheme`.

### What changed

- **`ForgeColors.forgeOrangeFill`** (`design_tokens.dart:43`) is the orange to
  fill a surface with when white sits on it, in either theme. It has the same
  value as `forgeOrangeOnLight`. A second name for the same colour is
  deliberate: the old name says "for light surfaces", and the dark theme's
  buttons need it for a reason that has nothing to do with the surface.
- **The dark theme's `FilledButton` and FAB** use it. `colorScheme.primary`
  stays #FF6B3E, because as *text and icons* on dark cards it passes, and
  that is most of what `primary` draws.
- **The same pair was hard-coded in about ten other places**, outside the
  button theme, in both themes. The sent chat bubble was white on #FF6B3E in
  the *light* theme too. So were the unread badge, the chat send button,
  Session Review's selected session chip, the paywall's buy button and icon,
  and the Pro banner button in Settings. Each now uses `forgeOrangeFill`.
  The dashboard FAB, two buttons on scheduled workouts, the join-a-trainer
  button and the meal-template log button set their own fill to `primary`
  or `forgeOrange`. That is what the theme gives them anyway, or should.
  In dark mode it meant the raw orange, so the override is deleted and they
  take the theme's fill.
- **The test reads the colours back from the rendered styles.** The new case
  in `contrast_test.dart` resolves `filledButtonTheme.style`'s background and
  foreground, and the FAB theme's, in both themes. It checks what the button
  will actually draw, not a token pair that is supposed to describe it.

### The general point

A contrast ratio belongs to a pair. Every pair in a UI has a foreground
*role* and a background *role*, and a token is only safe in the role it was
measured in. "Orange passes on dark" and "white passes on orange" are
different claims, and only the first had ever been checked.

---

## 4. The button was fine; the slot it sat in was 40 px tall

### The symptom

The Food tab's per-food edit and delete buttons measured 48×40 in a browser
at phone width. `frontend-design-review.md` §12e had already recorded this as
open: "the three theme fixes in §12c moved every other screen and did not
move these, so something else in that row is binding."

### The first wrong answer, and how it was caught

The first explanation was that `ListTile` wraps its trailing slot in an
`IconButtonTheme` of its own that hides the app's 44×44 `iconButtonTheme`.
That is the kind of thing that happens in Flutter, and it read like the cause.
The fix seemed simple: give each button the app theme's style explicitly. The
test was written to prove the fix by asserting that *without* the style, the
buttons were under 44.

That assertion failed. Without the fix, the buttons measured 44. The guessed
cause was wrong, and only a test that also asserted the broken state could
have shown it. A test that only checks "with the fix, ≥ 44" would have passed
against the wrong fix and gone green.

### The real cause

The test was also wrong in a subtle way. It built the theme in `setUp`.
`ThemeData` reads the platform **when it is constructed**, and Flutter tests
run as Android, so that theme's `visualDensity` was standard. In the browser,
the platform is desktop and the adaptive density is compact. Building the
theme *after* `debugDefaultTargetPlatformOverride = TargetPlatform.linux`
reproduced 48×40 exactly.

Then the Flutter source showed what was binding. `ListTile` caps its leading
and trailing slots:

```dart
// flutter/lib/src/material/list_tile.dart
BoxConstraints get maxIconHeightConstraint => BoxConstraints(
  maxHeight: (isDense ? 48.0 : 56.0) + visualDensity.baseSizeAdjustment.dy,
);
```

A dense tile with compact density (−8) gives the trailing slot at most
**40 px** of height, whatever the button inside is themed to be. The Food
rows are `ListTile(dense: true, …)`. The icon-button theme's 44×44 minimum was
being honoured and then overruled by the slot.

### What changed

`theme_provider.dart:184` (and `:403` for dark) sets
`listTileTheme: ListTileThemeData(visualDensity: VisualDensity.standard)`.
That puts the dense slot's cap at 48, and the 44 fits. It is a theme change,
not a fix on one screen, because the weight log's rows are the same shape (a
dense tile with trailing `IconButton`s) and would have been the next report.
On a real phone the platform density is already standard, so this changes
nothing there. On web and desktop, list tiles grow by up to 8 px.

`test/nutrition/food_row_tap_target_test.dart` builds the Food row's exact
shape on Linux, Windows, macOS and Android, in both themes. It builds the
theme after the platform override and measures the `IconButton`'s own size,
not its tooltip. Without the theme line it fails six times (every desktop
case); with it, all eight cases pass.

---

## 5. "Tarif Free"

The tier labels are looked up properly (`LicenceTier.localizedLabel`), but
`intl_de.arb` had `"licenceTierFree": "Free"`. The same screen's footnote
already said "Der kostenlose Tarif", so the screen contradicted itself.
Solo, Pro and Studio are product names that read the same in German. "Free"
is an English adjective doing a product name's job.

The German label is now **"Kostenlos"**. The templates that put a tier name
into a sentence now set it off: `tierPlanTitle` is "Tarif: {tier}",
`seatChipSemantics` reads "… Tarif: {tier}. …", and `licenceFullBanner` reads
"… deines Tarifs ({tier}) …". With that, every tier reads naturally ("Tarif:
Solo", "Tarif: Kostenlos") without a separate sentence per tier. English is
unchanged.

---

## 6. `toString()` is not a display format

The active workout's weight field had a hard-coded hint, `'0.0'`. When a set
was already logged, the field was filled in with
`existing.weight.toString()`. Dart's `double.toString()` always writes a
point and always writes a fraction. So a German lifter saw "80.0" in a field
whose keyboard types a comma, and a logged zero came back as "0.0". The
"Last time" card did the same and also said "reps" in English.

`lib/core/utils/weight_format.dart` has two functions:

- `formatWeight(w, locale)` uses `NumberFormat('0.##', locale)`: "82,5" in
  German, "82.5" in English, "80" rather than "80.0". It deliberately leaves
  out the grouping separator, because "1.250" in a German weight field reads
  as one and a quarter.
- `weightHint(locale)` returns "0,0" in German and "0.0" in English, so even
  the empty field's hint shows the separator the keyboard will type.

The field's starting text (`_weightText`, `active_workout_view.dart:170`), its
hint, and the "Last time" card use them, and the card's "reps" is now
`l10n.reps`. The save path already accepted a comma
(`replaceAll(',', '.')`), so a value written in German reads back unchanged.
`weight_format_test.dart` pins that round trip.

---

## 7. Checking the six in a browser found a seventh: the web app never synced

### How it surfaced

After the six fixes, every one of them was checked in a real browser:
`e2e/tests/test-phone-findings.spec.ts` runs the release web bundle against a
local API seeded by `tools/seed-review-data.mjs`, with a German browser. The
first sign-in went wrong in a way that had nothing to do with the six. The
dashboard showed the defaults (0 of 2,000 kcal, 85.0 kg), the Food tab was
empty, and the Gym tab said no workouts were planned. The API's log showed
the login, the trainer-link check and the chat key, and **no sync request at
all**. Neither `PUT` nor `GET api/Sync/changes` was made, in either language,
and waiting a minute didn't change that.

### The cause

`SyncLease` (`lib/core/sync/sync_lease.dart`) gives each run a token:

```dart
'${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}'
```

On the Dart VM, which runs phones and every test, an `int` is 64-bit and
`1 << 32` is 4,294,967,296. On the web, an `int` is a JavaScript number, and
Dart's shift operators work on 32 bits there, so **`1 << 32` is 0**.
`Random().nextInt(0)` throws a `RangeError`. Compiled with `dart compile js`,
the same two lines print:

| | `1 << 32` | `Random().nextInt(1 << 32)` |
|---|---|---|
| Dart VM | 4294967296 | a number |
| JavaScript | 0 | `RangeError: max must be in range 0 < max ≤ 2^32, was 0` |

The token is made in the lease's constructor, so every sync a browser started
threw before it sent anything. Both callers catch everything on purpose:
`SyncScheduler.pushNow` retries later, and `ForegroundPull.run` treats a
throw as "offline, try next time". So the exception never surfaced anywhere.
The line arrived with the sync rework on 2026-09-24 (`06ebdbd`), and from then
on the trainee app in a browser never pushed or pulled anything. The Trainer
Console was unaffected, because it reads the API directly and never goes
through `SyncService`.

### Why nothing caught it

The type system has nothing to say: `1 << 32` is a perfectly good `int` on
both platforms. `flutter test` runs on the VM, so all 157 sync tests,
including the lease's own, passed with the bug in place. `flutter analyze`
has no rule for "a shift that means something else on the web". The
existing Playwright suite booted the app but stayed on screens that never
needed synced data. And the silent `catch` in the callers, correct for an
offline phone, was exactly what turned a crash into nothing at all.

### What changed

The range is `0x7fffffff` (`sync_lease.dart`): any non-zero bound up to
2^32 works for a token, and this one means the same on both platforms. Check
7 in the new spec signs in and fails unless `GET api/Sync/changes` answers
and the seeded diary appears. With the old line put back and the bundle
rebuilt, it failed: no `Sync/changes` request in 90 seconds. With the fix,
it passes. That is the only test in the repo that can see this bug, because
it is the only one that runs compiled JavaScript.

`lib/` has no other shift of 32 or more.

### The general point

An `int` is not one type across Flutter's targets. Anything that depends on
64-bit integer behaviour (a shift past 31, a bit mask over 32 bits, an exact
integer above 2^53) is a platform question, and only a test on that
platform answers it. A swallowing `catch` makes the question worse: it
turns "throws on web" into "quietly does nothing on web".

### What the browser check also turned up

Six more things, outside the original six. Five were real and are fixed;
one was the test's own doing. §8 takes them one at a time, including how
the first two were described here wrongly at first (§8.1, §8.2).

## 8. What the browser check also turned up, and how each was fixed

The run in §7 was meant to confirm six fixes. Once the browser could sync,
it also walked through screens nobody had looked at in German at phone width,
and six more things showed. Five were real. One, 8.2, was the test's own
doing, and how that came out is the most useful part of this section. Each
is taken the way the first seven were: what was really wrong, why nothing
flagged it, and what changed. `e2e/tests/test-phone-findings.spec.ts` checks 3, 6, 8 and 9 are the
browser's half of the proof; the unit and widget tests named below are the
VM's.

| # | What showed | What was actually wrong |
|---|---|---|
| 8.1 | A first sign-in turned the account's dark theme light, and the dashboard said 2,000 kcal | Settings had no sync status, the pull skipped the theme, and the pull's own write woke a push that sent the defaults back |
| 8.2 | Reps typed just before "Nächster Satz" arrived empty | Not a lost save: the test typed into a field Flutter never opened. A smaller real gap sat on the same path |
| 8.3 | "Set 1", "Rest Timer", "Start", "8 reps" in a German workout | A wrong German string, a literal, and the wrong keys |
| 8.4 | "Lebensmittel zu Breakfast hinzufügen" | The stored category key went into the sentence instead of its label |
| 8.5 | "85.0 kg", "8.4%" | `toStringAsFixed`, which has no locale |
| 8.6 | 40 px buttons on the Gym tab | Each button asked for compact density on its own, under the theme's 44 px |

### 8.1 The settings: a theme overwritten by its own pull

**What §7 first said, and why it was wrong.** §7's first draft blamed a
fresh install for making a local settings row with defaults *before* its
first pull, so that its first push sent them over the server's. That is not
what happens. On a fresh install there is no row at all until something
writes one, so the first push (`syncUserSettings`) found nothing and sent
nothing. The real order was:

1. The first pull (`_pullUserSettings`) saw no local row and made one from
   the server's answer. It copied every field *except `themeMode`*, which it
   had never been taught. The row got the column default, `light`.
2. That insert was an ordinary write, so `SyncScheduler`, which listens on
   `user_settings`, set its `_settingsChanged` flag and scheduled a push ten
   seconds later.
3. The push compared the row with `SyncService._lastSentSettings`, a static
   that starts empty in every new process, found it different, and PUT the
   whole row, `themeMode: light` included. The server took it, because the
   endpoint is an upsert.

Separately, nothing re-read the settings after a pull. `UserGoalsProvider`
and `ThemeProvider` load them once, at launch, so even a correct pull left
the dashboard on the 2,000 kcal default until the next start.

**Why nothing flagged it.** Settings were the one synced table the push and
the pull couldn't reason about. Every other table has a `sync_status`, and
`docs/sync-architecture.md` builds its rules on it: a dirty row is the
push's, a clean row takes the server's copy. Settings had none, so both sides
fell back on guesses. The pull guessed "a row exists, so it might hold an
unsent edit, so leave it", which meant a server-side change never reached a
device that had any row. The push guessed "different from what this process
sent last", which in a new process means "always". The two guesses met on a
fresh install and the push won. No test covered a pull into an empty
database followed by the push it wakes. The sync tests stub settings as
`null`, and the architecture doc had already listed "settings taking the
server's copy on pull" as an open item and moved on.

**What changed.** Settings are now synced like everything else (schema 46):

| Piece | Before | After |
|---|---|---|
| `user_settings` | no sync columns | `sync_status` (default `pending`) and `local_rev`, as every synced table (`food_tables.dart`) |
| Marking it dirty | `_settingsChanged` in the scheduler, `_lastSentSettings` in the service | the database's own trigger, from one more `_Entity` in `sync_triggers.dart` listing the ten pushed columns |
| Push | whenever it differed from this process's last send | only when not `synced`; marked synced afterwards only if `local_rev` is unchanged (`_markSettingsSent`) |
| Pull | fill an empty device, never the theme | take the server's copy, theme included, over a missing or clean row, under `AppDatabase.untracked` and marked synced; keep a dirty row |
| Screen | read at launch only | `main.dart` `_pull()` and Settings → "Restore from server" call `UserGoalsProvider.reload()` and the new `ThemeProvider.reload()`, and `_pull()` does so even when its screen is gone (below) |
| Migration | — | `if (from < 46)` adds the columns and marks an existing row `pendingUpdate`, since nothing recorded whether it was sent; that costs one PUT, which is what every launch used to cost |

Two smaller decisions follow from the table. The DAO stopped writing the row
back whole (`update(...).replace(settings.copyWith(...))`) and now writes only
the fields it changes. A whole-row write puts `sync_status` and `local_rev`
back to whatever they were when the row was read, so a push that marked the
row synced in between would have been undone, or, worse, a dirty status
overwritten with a stale clean one. And the scheduler no longer needs its
flag: `countUnsyncedChanges` counts a dirty settings row like any other, so
the sign-out warning now also knows about an unsent calorie goal.

The pull writes through `untracked` for the reason every other apply does.
The triggers see the write as the sync engine's, not the user's, so it
leaves the row clean, and the scheduler's push finds nothing to send. That
second part is what closes the loop in step 3. A write that wakes a push
which sends the write back is the bug in its smallest form.

**The reload that needed a browser to find.** With all of that in place, the
first browser run still showed 2,000 kcal and the light theme, while the API
held 2,900 and dark, and a pull run by hand on the Dart VM against the same
API stored both. The data was right and the screen was stale. On a first
sign-in, `ProfileSetupGate` builds `HomeScreen` while the account's role is
still being resolved, so `HomeScreen.initState` starts the push and the
pull. Once the role arrives, the gate swaps `HomeScreen` for the profile
questionnaire, which disposes it mid-pull. `_pull()` ended with
`if (!mounted) return;` before touching any provider, so the reload went
with the screen. "Später einrichten" then mounts a fresh `HomeScreen`, whose
pull [`ForegroundPull`] skips because one finished seconds ago. Nothing
reloaded the providers, and they kept what they had read at launch, before
anyone was signed in.

The providers live above every screen, so their reload doesn't depend on
which screen asked for it. `_pull()` now reads them before the pull starts,
while its context is valid, and reloads them whatever happened to the
screen in between. Only the two per-tab reloads, which go through global
keys to widgets that may no longer exist, still wait for `mounted`. The
general point is about `if (!mounted) return;`. It is right before using a
`BuildContext` and wrong as a blanket exit, because it also skips work that
never needed the widget.

`test/sync/settings_sync_test.dart` pins it: a pull into an empty database
takes `dark` and 2,900 and the following push sends nothing; a clean row
takes a newer server copy; a dirty row survives a pull and is then pushed; an
edit made while the PUT is in flight stays dirty; a failed PUT leaves the row
pending; and a version-45 database upgrades with its row pending and the
trigger live. In the browser, check 3 no longer flips the theme switch. The
seeded dark theme has to arrive by itself, and the API must still hold
`dark` and 2,900 fifteen seconds later.

### 8.2 Reps typed just before "Nächster Satz": a finding that wasn't

This one is worth reading for how it was wrong. The first browser run saw
set 1 reach the server as 82.5 kg with no reps, and §7 recorded it as "reps
typed just before Nächster Satz were not saved". A plausible cause was right
there in the code, and it was fixed first (below). The browser kept sending
`"reps": null`. Following the value step by step showed where it really
went:

| Probe | What it showed |
|---|---|
| Log the request bodies | The device itself sent `"reps": null`; the server stored what it was given |
| Read the DOM field before the tap | `8` |
| Type, then wait 16 s without tapping | The debounced save also read `""`, so the tap had nothing to do with it |
| Type reps before weight | Still `""`, so it wasn't the second field typed |
| `print` in the field's `onChanged` (it reaches the console in release builds) | Never fired for reps; it did for weight |
| Dump both `<input>`s | The weight input carried what the web engine sets when an editing session opens (`placeholder`, `autocorrect="on"`); the reps input had DOM focus and the `8`, and none of that |
| Same flow with accessibility off, by pointer and keyboard only | `onChanged "8"`, and the save on "Nächster Satz" stored `r="8"` |

So the text never reached Flutter at all. The test finds fields through the
semantics tree, which needs accessibility switched on. At the screen's
first scroll position on a 390 × 844 phone, the reps field sits under the
bottom action panel with only its top edge showing (its semantics box was
30 px tall). Clicking that node gave the DOM input focus, and the keystrokes
landed in it, but Flutter never opened an editing session for it, so the
typing went nowhere. With the field scrolled clear, the same check stores
82.5 × 8. Check 6 now scrolls first, as a user would, and says why.

**The gap that was real.** The active workout draws one weight field and one
reps field and points them at the current set's controllers, so moving to
another set rebuilds the same two `TextField`s with the next set's
controllers. Every way out of a set (next or previous exercise, either step
of a superset, finishing) first called `_saveCurrentExercise(flushIme: true)`,
which takes focus away *before its first await* and saves once the frame has
settled. Two didn't: the plain next-set step in `_nextSet()`, and a tap on
another set's row. They left the save to the 800 ms debounce, and swapped
controllers under a focused field. That is the case `flushIme` exists for,
where text an Android keyboard is still composing has to be committed to the
controller it was typed into. It cost nothing in this browser, but it was the
one exit that didn't do what the others do. The fix, `_saveBeforeLeavingSet()`,
cancels the debounce and starts the flushing save, and both paths call it
before their `setState`, so the unfocus happens before the rebuild that
swaps the controllers.

`test/gym/next_set_saves_test.dart` builds the real screen over an in-memory
database, types 82.5 and 8, taps "Next Set" and reads the database 150 ms
later, well inside the debounce. Without the fix it finds no set. It pins the
rule: leaving a set saves it now.

**What this one teaches.** The probe that settled it was the cheapest one:
a `print` in `onChanged`. Every earlier step reasoned from what the test did
to what the app must have done. One line in the app showed the app never
heard it. When a browser test and the app disagree, ask the app first. And
a test that reaches the UI through the accessibility tree is driving a
different input path from a finger. It is the right path to test, since a
screen-reader user takes it, but a result from it says "with semantics on"
until shown otherwise. Whether a screen reader focusing a half-covered field
has the same trouble is open. The field sitting under the action panel at
the first scroll position is a layout question of its own, and neither is
changed here.

### 8.3 to 8.5 Strings and numbers with no locale

These are the same mistake as §5 and §6, in places those fixes didn't reach.

- **"Set 1".** The German ARB had `"setLabel": "Set"`. It is "Satz" now. The
  compiler can't tell an untranslated value from a translated one, since both
  are strings, and the ARB key was present in both files, so the l10n
  generator was satisfied too.
- **"Rest Timer", "Start", "Stop".** `reset_timer_widget.dart` had the title
  as a literal and used the generic `start`/`pause`/`stop` keys, whose German
  values are the English words (correct for, say, a "Start" button on a
  stopwatch, wrong in a sentence-case sheet beside "Zurücksetzen"). The
  purpose-made keys `restTimer`, `startTimer`, `pauseTimer`, `stopTimer` and
  `resetTimer` already existed with German values; nothing used them.
- **"8 reps".** Two literals in `active_workout_view.dart` (the overview row
  and the set list) now go through `_repsLabel`, which uses `repsCount`.
- **"Lebensmittel zu Breakfast hinzufügen".** The "+" button's tooltip passed
  the stored category key, `Breakfast`, to `addFoodToCategory`. The same file
  already had `_localizedMealLabel` for the headings. The stored value is an
  identity (`docs/trainer-nutrition-duplicate-meals.md`) and must stay
  English; only what is shown is translated.
- **"85.0 kg" and "8.4%".** `toStringAsFixed` writes a point whatever the
  locale. The weight card's current weight and change now use
  `formatWeightFixed` (one decimal, the locale's separator), and its start
  and goal use `formatWeight`, which also stops `toStringAsFixed(0)` turning
  a goal of 82.5 into "83". The macro split uses `NumberFormat('0.0', locale)`.
- **The Gym calendar's weekdays and month** were a hard-coded English list
  ("Mo Tu We …", "October 2026"). They now come from `DateFormat` in the
  app's locale. Nobody had reported this one; it was found while removing the
  compact density two lines away (8.6).

None of these is visible to a test that runs in English, which is all of
them except the ones written for this document. Check 9 in the browser runs
in German and looks for "Lebensmittel zu Frühstück hinzufügen", a comma in
the macro split and the dashboard weight, and the seeded 2,900 kcal goal.

### 8.6 Compact density on single buttons

§4 fixed a slot that squeezed a well-sized button. This is the other way
round: the theme gives every button a 44 px minimum, and individual buttons
took it away. `visualDensity: VisualDensity.compact` subtracts 8 px from a
button's minimum size, so the day switcher on the Gym tab ("Vorheriger Tag",
"Heute", "Nächster Tag"), the calendar's month header, and the edit button
in the exercise list came out 40 px tall. Each override had been added to
fit a row more tightly, and each was correct for its own row. Together they
undid the rule.

They are gone, and the month header's three icon buttons gained the tooltips
they lacked ("Vorheriger Monat", "Nächster Monat", "Aktualisieren"), which a
screen reader needs as their label. Check 8 measures the day buttons and
"Übung bearbeiten" in the browser.

### The general point

8.1 is the one worth remembering in the code, and 8.2 in the method. The
rest are instances of rules this document had already written down. Settings were the exception the sync
rules were written around: "no sync status, so ...". An exception like that
doesn't stay contained. Every later rule had to carry a clause for it, and
the clause that went wrong (the pull fills in, the push sends whole) was
written to be safe. Each half was safe on its own. Together they made a
loop: the pull's write looked like a user's edit to the push. Once a table
is synced, it should be synced the same way as the others. A cheaper special
case is only cheaper until it meets the general mechanism, and here it met it
on every first sign-in.

## The shape they share

| # | What looked wrong | What was actually wrong | Why nothing flagged it |
|---|---|---|---|
| 1 | Bad German | No German at all, and a refresh that only filled gaps | Every field was present and every pipeline step did its job |
| 2 | Missing names | `""` meaning "none", compared against `null` | `String?` can't see what a value *means* |
| 3 | Low contrast | A token measured in one role, used in another | The test checked the token pair, not the drawn button |
| 4 | Small buttons | The parent's slot, not the button | The test built its theme on the wrong platform |
| 5 | English word | An adjective standing in for a product name | Strings are opaque to the compiler |
| 6 | "0.0" | A debugging representation shown to users | `toString()` always returns *something* |
| 7 | (found while checking) No sync in a browser | `1 << 32` is 0 in JavaScript | Every test runs on the VM, and a silent `catch` hid the throw |
| 8.1 | (found while checking) A new device reset the account's theme | A table synced by special case, whose pull's write woke a push of itself | No test pulled into an empty database and watched what the pull woke |

Most of these are a check that looked at the right *thing* in the wrong
*context*. Contrast was measured on the wrong background. The tap target was
measured on the wrong platform. Missing data was checked with the wrong kind
of "missing". The translation was refreshed with the wrong idea of "stale".
In each case the fix that seemed obvious would have passed its own test.

The habit that caught two of them is to make a test fail first. Assert the
broken state before asserting the fix: the tap-target test only became
trustworthy once it could fail, and the contrast test only once it read back
what the button actually draws.
