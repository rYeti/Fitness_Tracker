# Six findings from a test phone, and what each was really about

A test-phone pass in October 2026 turned up six small-looking problems.
Checking the fixes in a browser turned up a seventh (§7). The six:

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

These are outside the six, not changed here, and recorded so they aren't
rediscovered:

- **A fresh install overwrites the account's theme.** The settings pull
  leaves a device that already has a local settings row alone
  (`_pullUserSettings`: "already populated, let syncUserSettings handle
  updates"), and a fresh install creates one with defaults before its first
  pull. Its first push therefore sent `themeMode: light` over the seeded
  `dark`, and the dashboard kept the default 2,000 kcal goal on screen while
  the server held 2,900. This is the documented rule for settings, which have
  no sync status, but a first sign-in is exactly when the server's copy is
  the right one.
- **Reps typed just before "Nächster Satz" were not saved.** The set's
  weight reached the server (82.5, so the comma was parsed correctly) but
  its reps arrived empty.
- **Untranslated German labels**, all on screens the six checks passed
  through: "Set 1" and the rest timer's "Rest Timer"/"Start" in the active
  workout, "Lebensmittel zu Breakfast hinzufügen" (the meal category is
  English inside the German sentence), "85.0 kg" on the dashboard's weight
  card, and "8.4%" in the Food tab's macro split.
- **Tap targets under 44 px elsewhere:** "Übung bearbeiten" in the exercise
  list, and the Gym tab's day buttons, measure 40 px tall.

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

Most of these are a check that looked at the right *thing* in the wrong
*context*. Contrast was measured on the wrong background. The tap target was
measured on the wrong platform. Missing data was checked with the wrong kind
of "missing". The translation was refreshed with the wrong idea of "stale".
In each case the fix that seemed obvious would have passed its own test.

The habit that caught two of them is to make a test fail first. Assert the
broken state before asserting the fix: the tap-target test only became
trustworthy once it could fail, and the contrast test only once it read back
what the button actually draws.
