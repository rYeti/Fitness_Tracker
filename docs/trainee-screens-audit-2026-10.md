# Auditing the trainee screens the test-phone fixes touched

> **Note (2026-11-16):** `contrast_test`, `active_workout_layout_test`, `food_row_tap_target_test`, `blank_german_name_test`, `test/support/contrast.dart`, `ExerciseGermanNameTests`, `test-phone-findings.spec.ts` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

The test-phone work (`docs/test-phone-findings-2026-10.md`) changed four trainee screens: the active workout, the Gym tab, the Food tab and the dashboard. Each of those changes fixed one reported thing. This audit asks a different question: with fresh eyes, what else is wrong with those screens?

The audit came first, then one batch of fixes. This document records both:
- what was found, scored on five dimensions;
- what was fixed, and why each fix is the one it is;
- what was left alone, and why.

Line references are to the commit that introduced this document.

## How the evidence was gathered

Each claim here comes from one of three sources.

**1. The code.** All five files were read line by line, in two passes:
- the active workout and the rest timer;
- the Gym tab, the Food tab and the dashboard.

Every claim from the code passes was then checked against the source again before it went into this report. Three of them did not survive (see *False positives*).

**2. The running web build.** The release bundle ran in Chromium against the seeded local API. Each of the four screens was captured 32 times over:

| Variable | Values |
|---|---|
| Language | German, English |
| Theme | dark, light |
| Width | 390 px (phone), 1440 px (desktop) |

For every screen, `e2e/tools/audit.ts` read the semantics tree back. It reported controls with no name, controls under 44 px, controls with less than 8 px between them, and the widest control. The screenshots were compared side by side.

**3. Widget tests on the Dart VM.** These measured what a widget actually paints: a field's rectangle, a button's resolved fill.

There was no Android emulator or physical device for this pass. Two things the native playbook asks for were therefore not observed:
- system font scaling, beyond what the widget tests' wide test font exercises;
- TalkBack's real reading order.

Where a finding depends on one of them, it says so.

## Scores

Scored on the native playbook's five dimensions (`audit.native.md`), 0 to 4 each:

| # | Dimension | Before | After | Key finding |
|---|---|---:|---:|---|
| 1 | Accessibility | 2 | 3 | White on raw Forge Orange or raw status green/amber on six surfaces (2.0–3.3:1); calendar days and the set badge had no role or name |
| 2 | Performance | 3 | 3 | Two `FutureBuilder`s create their future inside `build`, so every rebuild queries again (not fixed) |
| 3 | Appearance & theming | 2 | 3 | Hard-coded macro, badge and grey colours; `colorScheme.primary` used as a fill in the dark theme |
| 4 | Platform conformance | 2 | 3 | A no-op debug button shipped in the Gym app bar; a German tab label wrapped; a phone bottom bar spans a 1440 px window (not fixed) |
| 5 | Adaptivity | 2 | 3 | The reps field sat under the action panel on a phone; the active workout stretched to 900 px on a desktop |
| | **Total** | **11/20** | **15/20** | Acceptable → Good |

**Platform conformance verdict.** These screens read as a Material app: Material 3 components, Material Symbols and a tonal bottom bar.

Before this pass it was a careful app with three tells of a port:
- a debug control in production;
- a tab label that broke over two lines in its second language;
- a phone layout that a desktop window simply stretched.

The first two are fixed and the third is half fixed. The active workout now keeps the same content width as the other tabs. The navigation is still a phone bottom bar at 1440 px, where Material expects a rail.

## Findings

### Fixed

| | Finding | Where | Impact |
|---|---|---|---|
| P1 | Reps field under the action panel at the first scroll position | `active_workout_view.dart`, set view | Logging a set meant scrolling first, on every set. With the keyboard open, about 140 px of form remained |
| P1 | White on raw Forge Orange in the dark theme | exercise card, set badge, set-list circle, exercise-list avatar, "Nächster Satz", quick-add pill and circle, the calendar's selected day | 2.83:1; WCAG 1.4.3 needs 4.5:1 |
| P1 | White on raw status green (3.3:1) and amber (2.0:1) | rest timer Start/Pause; "Training beenden" (`kSuccessColor`, 2.78:1) | WCAG 1.4.3 |
| P1 | Calendar days were a `GestureDetector` with no semantics | Gym tab month grid | A screen reader heard "15": no button, no month, no selected/today state, and the completed dot was colour alone (WCAG 1.4.1, 4.1.2) |
| P1 | Set-number circle had no role or name | active workout set list | Read as "1" or "W", with no hint that it opens the set-type menu |
| P1 | Personal best printed in English | `personal_best_card.dart` | "102.5 kg × 5 reps" on a German phone, on screen and to TalkBack |
| P1 | Macro values in pastel macro colours | Food tab summary | 2.0–2.9:1 on a light card; the colours weren't the fixed macro tokens either |
| P1 | Completed check in `tertiary` | dashboard "Heutiges Training" | Charcoal on a dark card, about 1.3:1, so invisible, and it had no label |
| P1 | No-op "Trainingsvorlagen laden (Debug)" button | Gym app bar | A shipped control that only showed a snackbar |
| P2 | Active workout stretched across a desktop window | whole screen | Inputs and buttons about 900 px wide at 1440 |
| P2 | German nav label "Fitnessstudio" wrapped onto two lines | bottom bar | "Fitnessstudi / o" |
| P2 | Dates in a fixed or English order | Gym header and postpone snackbar (ISO `2026-10-06`); Food ("Dienstag, Oktober 6"); `DateFormat.MMMd()` with no locale | Wrong in German |
| P2 | Weight badge in fixed light pastels | dashboard weight card | A pale pill on the dark card |
| P2 | `RichText` for the current weight | dashboard weight card | `RichText` ignores the text scale and the default text style |
| P2 | Weight dialog prefilled with `toString()` | `dashboard_weight_card.dart` | "80.0" in a German field; it also read `AppLocalizations` in `initState` |
| P2 | Grey text under 4.5:1 | Food meal kcal and "Noch nichts hinzugefügt"; Gym skipped card and empty state | 2.7–3.4:1 |
| P2 | Removing an exercise from the session list | exercise-list long press | No confirmation; removing one above the current exercise moved the user on to the next one without a word |
| P2 | Reps field accepted "8." and "-" | set view | `int.tryParse` failed and the reps were dropped silently |
| P2 | "Mehr anzeigen" was a 16 px tap target with no role | exercise description | Below 44 px; not announced as a button |
| P2 | Header row overflowed at larger text | active workout header | "Übung 1 von 4" and "Springen zu" in a `Row` with nothing flexible |
| P2 | Gym list had no room for the FAB | Gym tab | The FAB covered the last card's Start button |
| P3 | Complete button said "Training abgeschlossen!" before it was | panel | A status as an action label; now "Training beenden" |
| P3 | The set list was headed "Ø Sätze" (average sets) | set view | Now "Sätze" |
| P3 | The summary dialog's close button had no tooltip | workout summary | No name for a screen reader |
| P1 | Weight and reps fields named by their headings | set view | Introduced by this pass's layout and caught by check 6; now a `MergeSemantics` per field, with a test |

### Not fixed, with the command that would

| | Finding | Why not now | Suggested command |
|---|---|---|---|
| P2 | Phone bottom bar on a 1440 px window | Navigation structure for the whole trainee app, not these four screens | `/impeccable adapt` (navigation rail above the tablet breakpoint) |
| P2 | `FutureBuilder` future created in `build` (dashboard's today's workout; each Gym card's workout lookup) | Behaviour change in data loading; wants its own tests | `/impeccable optimize` |
| P2 | Loading is a bare spinner and failures are a snackbar carrying the raw exception (Food, Gym) | The screen-states pattern (`LoadingSkeleton`, `ErrorStateView`) is a per-screen job | `/impeccable harden` |
| P2 | Removing the last set has no undo | Needs a decision on undo versus confirm | `/impeccable harden` |
| P2 | The rest timer opens after every set but does not start | A behaviour choice; some lifters want it manual | Ask, then `/impeccable polish` |
| P2 | Hard-coded "W"/"D"/"F", " (L)"/" (R)", "kg", "-30s" | Abbreviations that need agreed German forms | `/impeccable clarify` |
| P2 | The calendar header is a tappable row that holds buttons | Nested controls; needs a separate expand control | `/impeccable adapt` |
| P3 | Off-grid spacing (20/10/6/2 px) and a plain `AppBar` in the workout's loading/error states | Cosmetic | `/impeccable polish` |

### False positives

Two claims from the code passes did not survive a check against the running app or the source. A third one turned out to be half right:

- **"The weight and reps fields have no label, so TalkBack reads only 0."** At audit time the semantics tree named them "Gewicht 0,0" and "Wiederholungen 0", so the claim looked false. It was false only by accident: each field sat alone in a card, and the card merged its heading into the field. The new layout puts both fields in one card, and the claim came true. That is covered under *What was fixed*.
- **"Noch nichts hinzufügt", a German typo.** That was the downscaled screenshot. The ARB says "hinzugefügt".
- **"The tight gaps between app-bar icons are an 8 px violation."** These are 48 px icon buttons that abut by design. Their glyphs are 24 px apart.

## What was fixed, and why each fix is the one it is

### The reps field: a layout that stacked reference above input

The screen was built top to bottom in reading order:
1. the exercise;
2. a 90 px set badge;
3. the "last time" card;
4. the plan best (Premium);
5. then the weight card;
6. then the reps card, each a full-width card with its own heading.

The action panel is pinned below the scroll view and takes about 190 px. On a 390 × 844 phone that left about 470 px of scroll view, and the reps field started at about 600. Nothing overlapped anything. The field was simply below the fold, so every set began with a scroll.

The fix keeps every element and changes the arrangement:
- the set badge (smaller) and the "last time" reference share one row;
- weight and reps share one card, side by side;
- the personal-best cards move below the inputs.

Those cards are motivation, not input. This is the Operate mode's rule: the task outranks the decoration around it.

While the keyboard is open, the panel drops its secondary rows ("Satz entfernen/hinzufügen", "Vorherige Übung") and keeps the one action a set needs.

`active_workout_layout_test.dart` pumps the real screen at 390 × 844 and checks both fields end above the panel. On the old layout it fails with "the reps field ends at 790.0, under the panel starting at 714.0". In the browser, check 6 in `test-phone-findings.spec.ts` no longer scrolls: it asserts both fields are whole and above "Nächster Satz".

This is also the finding that made §8.2 of the test-phone doc a false alarm. The browser test clicked the 30 px of the reps field still showing above the panel. That gave the DOM input focus without Flutter ever opening an editing session for it.

**A regression the browser caught.** The first version of the side-by-side card dropped the fields' names. Each field had been named only because its card merged the card's one heading into it; with two headings in one card, both merged into the card. TalkBack would have read the fields as "0,0" and "0". The code passes had flagged "no label" and the running app had disproved it, so the claim was set aside. The new layout then made it true. Check 6 failed on it, because it addresses the fields by name. Each heading-and-field pair is now a `MergeSemantics`, and `active_workout_layout_test.dart` asserts each field's name. Without the merge that test fails with `Expected: a string starting with 'Reps'`.

The lesson is about what a passing check covers. A property that holds because of how widgets happen to nest is not a property of the field. Any layout change can take it away, so it needs a test of its own.

### Orange behind white: one pair, eight places

The dark scheme sets `primary: forgeOrange` and `onPrimary: Colors.white`. That pair measures 2.83:1. `docs/test-phone-findings-2026-10.md` §3 already moved the theme's own buttons to `forgeOrangeFill`. But every widget that filled a surface with `colorScheme.primary`, `secondary` or `primaryContainer` and put white on it kept the old pair:
- the exercise card;
- the big set badge;
- the current set's circle;
- the exercise-list avatar;
- "Nächster Satz" (its `styleFrom` overrode the theme's fill);
- the quick-add pill and circle;
- the calendar's selected day.

Each now fills with `ForgeColors.forgeOrangeFill`.

The status fills behind white text had the same problem with different tokens:
- the rest timer's Start/Pause used `statusOkFor`/`statusWarnFor`, which in the dark theme return the raw tones (3.3 and 2.0:1);
- "Training beenden" used `ThemeProvider.kSuccessColor` (2.78:1).

They now use the darker `statusOkOnLight`/`statusWarnOnLight` in both themes. The names say "on light" because those tokens were introduced as text on light surfaces. What they actually are is a tone dark enough to carry white, which is what a fill under white needs on any page.

Changing the dark scheme's `onPrimary` would have been one line instead of eight. It was rejected here: dark text on orange in only one theme would change the brand's look, and it would contradict the "same fill as light" decision from §3. The review that followed showed what that rejection left behind, and the scheme was changed after all, without changing any of the eight. See *After the review*, below.

**Why nothing caught it.** `contrast_test.dart` checks the theme's button styles, and those are correct. These widgets bypass them. A widget test that renders the screen would have, except for one trap, found while writing this one. `MaterialApp` animates a theme change. A test that pumps the light theme, then the dark one, and reads colours right away reads the light theme the second time. The first version of `active_workout_layout_test.dart` passed against the unfixed code for exactly that reason. It now sets `themeAnimationDuration: Duration.zero`, and on the old code it fails with the measured ratio:

```
#FFFFFF on #FF6B3E is 2.83:1, needs 4.5:1 — dark exercise card
#FFFFFF on #43A047 is 3.30:1, needs 4.5:1 — dark rest timer Start
```

`expectContrast` moved from `contrast_test.dart` to `test/support/contrast.dart`, so a screen test measures a pair the same way the token tests do.

### Things a screen reader could not see

Two controls were drawn but had no name or role:

- **Calendar days.** Each was a `GestureDetector` around a number, so the mirrored semantics tree had no control there at all. The audit sweep counted 16 controls on the Gym tab, none of them a day. Each day is now a button named with its full date, in the reader's language ("Montag, 5. Oktober 2026"). The name adds "Heute" and "Training erledigt" where they apply, and the node is marked selected when it is. The green dot stays, but it is no longer the only signal.
- **The set-number circle.** It now says "Satz 1, Satzart: Normal" and is a button.

The completed check on the dashboard was the other kind of invisible. It had a label-free icon in `tertiary`, which is charcoal in the dark theme, so it measured 1.3:1 on the dark card. It now uses `statusOkFor` and carries a label.

### German that wasn't

`DateFormat('EEEE, MMMM d', locale)` and `DateFormat('EEE, d MMM yyyy', locale)` translate the words but keep the hand-written English order: "Dienstag, Oktober 6". The fix is the locale's own skeletons, `DateFormat.MMMMEEEEd(locale)` and `DateFormat.yMMMEd(locale)`, which give "Dienstag, 6. Oktober" and "Di., 6. Okt. 2026". The rule is broader than this one case. A pattern string is a hard-coded English sentence; a skeleton asks the locale how to say it.

The nav label is a copy decision, and worth stating as one. "Fitnessstudio" is the Gym screen's title and stays. (Reversed in December 2026: a tab labelled "Training" that opened a screen titled "Fitnessstudio" read as two names for one place, so the title now uses `navGymShort` as well. See `docs/agent-tester-findings-2026-12.md` §10.) The bottom bar now reads "Training" from its own key, `gymTab`, because "Fitnessstudio" does not fit in a fifth of a phone. The visible label and the accessible name are the same word, as WCAG 2.5.3 asks. If you would rather keep "Fitnessstudio" and shrink the type, that is a one-line revert in `intl_de.arb`.

### A layout that only wraps when someone asks for bigger text

The active workout's header put "Übung 1 von 4" in a `Row` beside "Springen zu" with nothing flexible. It fits in Exo 2 at 100%. It overflowed under the test font, which is wider, and it would overflow on a phone set to a larger text size. The header column is now `Expanded`. The same reasoning swapped `RichText` for `Text.rich` on the dashboard weight: `RichText` ignores the system text scale, so the 32 px number never grew.

## The general lesson

Every P1 here is a value that was right somewhere and reused somewhere it wasn't:
- `primary` is right as orange text on a dark card and wrong under white text;
- `statusOkFor(dark)` is right as a green icon and wrong as a button fill;
- `tertiary` is right as a light-theme accent and invisible on a dark card;
- an English date pattern is right in English.

None of them is wrong in its own file. Each is wrong in the pair it forms with the thing drawn next to it, and a type, a token name or a test of the token can't see that pair. What can see it is a test that renders the screen and reads back what it drew, in both themes and both languages. That test has to fail first, or it may be reading the theme from before an animation finished.

## After the review

A review of this branch found three new defects and nine earlier ones that were only partly fixed. Three of the nine were about the branch itself:
- it was built on an old `main`;
- its Play notes ran over the 500-character limit;
- its e2e setup only worked on the day it was first run.

The branch was merged with `main` and its notes cut to 412 characters. Each of the other findings is a mistake with a general shape, and that shape is worth more than the instance.

### Settings the API refuses: the food-item rule, a second time

`docs/mobile-data-usage.md` is about a food item the API refused with 400. Because it was refused, it never left `pending`. Its meal waited behind it, the pull's cursor waited behind the meal, and every app open downloaded the whole account. The rule that came out of that doc is to keep the API's ranges where the request body is built, and to have screens refuse a bad value out loud.

Settings repeated the same mistake one schema later. Schema 46 gave the settings row a sync status, so the push sends it only when it is dirty and the pull leaves a dirty row alone. That is right for an edit, but wrong for a value the API will never accept. The questionnaire took an age of 5 and a height of 300. `UserSettingsRequestDto` allows 13–120 and 50–272, so every push of that row was refused. The row then stayed dirty for good:
- the scheduler retried it every ten minutes;
- the sign-out warning about unsent changes never cleared;
- the pull, which keeps a dirty row for its push, stopped taking a theme or calorie goal set on any other device.

Before schema 46 the push sent the row on every run and ignored the answer, so nobody saw the 400. Giving the row a status is what made the refused value matter.

`UserSettingsLimits` (`lib/core/settings/user_settings_limits.dart`) holds the API's ranges in the two places the food rule names:
- `requestBody` builds the PUT body with every field moved inside its range. A row that already holds a bad value, written by an older build or by a screen that missed a check, still leaves the phone.
- The questionnaire, Settings, the dashboard weight dialog and the weight-goal screen refuse an out-of-range value, and the message names the range ("Age must be between 13 and 120").

The questionnaire also parsed a weight without allowing a decimal comma, so a German "82,5" was saved as the default 70.0.

The ranges are deliberately not enforced in the DAO. The DAO also stores what the server sends, and refusing the server's own data would be a different bug.

**Why nothing caught it.** Every check here is a range on a server DTO that the client never sees: the compiler has no access to it, and a client test passes whatever number it is given. The only test that can catch this kind of defect is one that puts a value the API refuses into the row and asks whether the row still leaves the phone. That is `settings_sync_test.dart`'s new case: a row holding age 5 is pushed as 13 and comes back `synced`.

### "Next set" tapped twice: a replace that wasn't one

`_saveBeforeLeavingSet` saves the set you are leaving. It does not await the save, because the screen moves to the next set at once. A save replaces the exercise's logged sets by deleting them and inserting them again. Tap "Next Set" twice in quick succession and two saves run at the same time. The operations interleave as:

```
save A: delete sets            save B: delete sets
save A: insert set 1           save B: insert set 1
```

That logs set 1 twice, and the next push sends both copies.

`docs/sync-concurrent-runs.md` already states the rule this broke: a delete-then-insert is only a replace inside a transaction. The active workout's save had never been given one, because nothing else wrote the same rows at the same time, until this screen started two saves at once.

The fix has two parts, and each one covers a case the other doesn't:
- **The queue.** `_saveQueue` chains every save behind the one before it, so two saves from this screen can never interleave.
- **The transaction.** Each save runs inside one transaction, so a save that fails halfway leaves the old sets instead of none. A new session exercise's id is recorded only after the commit, so a rolled-back save leaves no id pointing at a row that doesn't exist.

**Why the first test passed on broken code.** The test taps "Next Set" twice and counts the sets. Written with a `pump()` between the taps, it passed against the unfixed screen. An in-memory drift database answers in microtasks, so the first save finished inside the frame before the second tap arrived, and nothing overlapped. On a phone the database is a file and the two saves do overlap. The test now taps twice within one frame. On the old code it fails with `[1, 1]`.

It is the same trap as the theme animation in *Orange behind white*: a test environment fast enough to hide a race is a test environment that cannot see it. A test about overlapping work has to arrange the overlap itself, and it is only trustworthy once it has been seen to fail.

### The dark scheme itself

*Orange behind white* fixed eight widgets by changing their fills and left the dark scheme's `onPrimary` white. The review then found three more failures that no fill change could reach:
- the checkbox's check mark;
- the switch's thumb;
- the snackbar's action button.

All three are drawn by Material from the scheme's own pairs, so no screen in this app chooses their colours. A per-widget fix only reaches the widgets someone has looked at. The scheme is what every other widget falls back on, so a pair in the scheme that fails contrast fails in every widget nobody has inspected yet.

The dark scheme now says:

| Role | Was | Now | On | Ratio |
| --- | --- | --- | --- | --- |
| `onPrimary`, `onSecondary` | white | black | raw Forge Orange | 2.83 → 7.4:1 |
| `inversePrimary` (the snackbar action) | defaulted to `onPrimary`, white | `forgeOrangeOnLight` | the white snackbar | 1.00 → 5.3:1 |

This does not undo the earlier decision, which was about the brand's filled surfaces. Those (buttons, the FAB, the exercise card, the set badge) all set `forgeOrangeFill` with white explicitly, and they look the same as before. What changed is what Material draws where nobody has chosen a colour, and that is now dark on orange, which passes. The six screens that used `onPrimary` were checked one by one:
- the create-workout step circle fills with `primary`, so its black check now passes;
- the four auth screens drew their button spinner in `onPrimary` on a `forgeOrangeFill` button, which would now have been black on dark orange. The spinner takes the button's own foreground (`IconTheme.of(context).color`) instead, so it follows whatever the button's style says.

`contrast_test.dart` gained a group for "the scheme pairs Material draws by default". It checks `onPrimary`/`primary`, `onSecondary`/`secondary`, the snackbar's text and its action, in both themes. On the old scheme it fails at 2.83:1 and 1.00:1.

### One formatter, and why a field's formatter must not round

The earlier work added a `formatWeight` beside `main`'s `DisplayFormat`, which made two formatters for the same numbers. The review found three problems with it:
- **It rounded to two decimals.** That is fine on a label. But the active workout's weight field shows its text and saves it back when the user leaves the set, so a field showing 82.125 as "82,13" turned it into 82.13 with nobody having typed anything. A field's formatter writes data, so it has to be lossless.
- **It was a second formatter.** `docs/food-details-ui.md` §9 made `DisplayFormat` the one place a number or date is formatted, precisely so that two screens can't disagree. A second file of helpers starts that drift again.
- **Some sites it never reached.** `toString()` weights remained in the set editor, the weight log's edit dialog and the active workout's fallbacks. "reps" was still in English in the set summary.

`weight_format.dart` is gone. `DisplayFormat` has three new methods:

| Method | For | 82.125 in German | 80.0 |
| --- | --- | --- | --- |
| `field` | the text inside an editable field: the stored value exactly, with the locale's separator and no grouping | "82,125" | "80" |
| `compact` | a weight shown but not edited: no ".0" it doesn't have, otherwise one decimal | "82,1" | "80" |
| `fieldHint` | an empty number field's hint | "0,0" | |

`field` round-trips through the parse every field already uses (`replaceAll(',', '.')`), and `display_format_test.dart` checks that it does, for 0.1 + 0.2 among other values. Every weight in an editable field now goes through `field`. Every weight on a label goes through `compact` or `kg`. The set summary reads `repsCount` from the l10n files. The Gym tab's date patterns (`MMMd`, `yMMMEd`, `yMMMM`, `yMMMMEEEEd` and the weekday initials) are now `DisplayFormat` calls; `monthYear` and `weekdayInitials` are new. `DateFormat` patterns still spelled out in the Trainer Console come from `main` and were left alone.

The general point is that a formatter's job depends on where its output goes. On a label, rounding is presentation. In a field, the output becomes the input of the next save, so rounding there is an edit nobody made.

### Global density for two rows

`docs/test-phone-findings-2026-10.md` §4 found the Food tab's edit and delete buttons squeezed to 40 px. A dense `ListTile` caps its trailing slot at 48 px plus its density, and the density is compact (−8) on web and desktop. The fix set `listTileTheme: VisualDensity.standard` in both themes. That fixed the two rows that needed it, and it also made every list tile in the app taller on web and desktop, including the Trainer Console's lists, which are meant to be dense.

The setting now lives on the two rows that hold 44 px buttons in their trailing slot:
- the Food tab's food row, now its own widget, `FoodEntryTile`;
- the weight log's row.

The theme no longer sets a list density.

The test changed too. `food_row_tap_target_test.dart` used to build a copy of the row, and a copy keeps passing when the row it copies changes. It now mounts `FoodEntryTile` itself. Without the row's density it fails at 40 px on Linux, Windows and macOS. A new case checks that the theme leaves `listTileTheme.visualDensity` unset, so a list nobody looked at stays at its platform's density.

This is the scheme lesson turned around. A fix in the theme reaches every widget, which is right when every widget has the defect and wrong when two do.

### Blank versus null

The test phone's German exercise names (§2 of the test-phone doc) were fixed in the reader: `localizedExerciseText` treats a blank German name as missing. The data underneath was left as it was:
- the push sent `nameDe ?? ''`;
- the pull stored whatever the server sent, which is `""` for "none";
- a device's column therefore held `""` and null for the same fact.

Every new reader of that column has to remember that blank means missing, and the one that didn't is how §2 happened.

The `""` came from the API. `ExerciseRequestDto.NameDe` was a non-nullable `string`, and with nullable reference types on, ASP.NET treats that as `[Required]`, so a null was answered 400 ("The NameDe field is required."). The app sent `""` because that was the only way to say "none". Now:
- **API.** `NameDe` and `DescriptionDe` on the request are `string?`, and the service stores a null as `""`, so the column and every older client are unaffected. `ExerciseGermanNameTests` runs MVC's own validator on a request with null and checks it passes; against the old DTO it fails with that 400's message.
- **Push.** It sends null for a blank or missing name (`_textOrNull`). The trainer console's create sends null too.
- **Pull.** It stores a blank name as null, in both the custom-exercise pull and the built-in catalogue.
- **Schema 47.** It rewrites every blank `name_de`/`description_de` already on a device to NULL. `name_de` is a pushed column, and the triggers the previous version installed are still in the file during `onUpgrade`, so an unguarded `UPDATE` would mark every custom exercise dirty and push it again to say nothing new. The migration raises the sync guard around its update, as `untracked` does. `blank_german_name_test.dart` checks that the upgraded rows stay `synced`, and with the guard removed it fails with `pendingUpdate`.

The order of deployment matters for one release. An app that sends null to an API that still refuses it would get 400 on every custom exercise. The API deploys from `main` on merge, and an app release is a separate, later tag, so the API is always first. A build pointed at an older API (`--dart-define=FORGE_API_URL=`) is the one place to watch for it.

`localizedExerciseText` still treats blank as missing. A row can still get a blank name from somewhere other than the sync, and that check costs nothing.

### The e2e setup on a later day

The browser check for finding 2 needs a workout scheduled today whose exercise has no German name. Its setup returned as soon as the probe workout existed. On the day it was first run that was fine. On every day after, the workout existed but nothing was scheduled today, and the check failed against a correct app. The setup now schedules the probe for today whenever today has none, and links that session to the active plan, as the seed links its own. The first version of the fix left it unlinked, and the Gym tab, which lists only the active plan's sessions when one is active, never showed it: the session was on the server and nowhere on screen. The second version sent the plan with the create, and still nothing changed. The API answers a create for a workout and day it already holds with the session already there, as it was (`docs/sync-architecture.md`: the API still de-duplicates sessions by content). An unlinked probe session from an earlier run is therefore moved into the plan with a PUT, and a create is sent only when today has none.

The browser run of this fix found three more checks that had gone stale with the merge of `main`, not with this branch:
- `main` writes a German percentage with a space ("5,8 %");
- it shows the Gym date as "Di., 6.10." in the date bar's group name rather than as text;
- its taller Food summary card pushed the second food row under the nav bar.

Flutter clips a semantics node to what its scroll view shows, so that row's edit button measured the 8.5 px still visible. Check 4 now measures only the rows wholly above the bar, which are the same `FoodEntryTile` as the rest.

The review seed had the opposite problem. Every POST creates a row, so running the seed again made a second copy of every food, exercise, workout, plan and session, and the Gym tab listed today's "Upper A" twice. Check 6 had worked around that with `.first()`. The seed now notices an account that already has its data and only tops up today's "Upper A" if missing. The `.first()` calls the duplicates forced are gone.

Both are the same mistake as a client that only works on the day it was installed: setup that is idempotent about *what exists* but forgets that "today" moves.

### The general lesson, again

Most of these share one shape: a fix aimed at the right place but scoped to the wrong extent.
- The settings rule existed for food items and wasn't applied to the next synced table.
- The contrast fix went widget by widget where the scheme was the shared cause.
- The density fix went to the theme where two rows were the cause.
- The German-name fix went to the reader where the data was the cause.
- The formatter fix added a helper where one already existed.

In each case the question that would have caught it is the same one: *where else does this value come from, and where else does it go?* Answering it means reading past the file where the defect was reported. And in each case the evidence that the scope is right is a test that fails on the old code, not one that only passes on the new.
