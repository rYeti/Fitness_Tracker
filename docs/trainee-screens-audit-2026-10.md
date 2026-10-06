# Auditing the trainee screens the test-phone fixes touched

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

Changing the dark scheme's `onPrimary` would have been one line instead of eight. It was rejected: dark text on orange in only one theme would change the brand's look, and it would contradict the "same fill as light" decision from §3.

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

The nav label is a copy decision, and worth stating as one. "Fitnessstudio" is the Gym screen's title and stays. The bottom bar now reads "Training" from its own key, `gymTab`, because "Fitnessstudio" does not fit in a fifth of a phone. The visible label and the accessible name are the same word, as WCAG 2.5.3 asks. If you would rather keep "Fitnessstudio" and shrink the type, that is a one-line revert in `intl_de.arb`.

### A layout that only wraps when someone asks for bigger text

The active workout's header put "Übung 1 von 4" in a `Row` beside "Springen zu" with nothing flexible. It fits in Exo 2 at 100%. It overflowed under the test font, which is wider, and it would overflow on a phone set to a larger text size. The header column is now `Expanded`. The same reasoning swapped `RichText` for `Text.rich` on the dashboard weight: `RichText` ignores the system text scale, so the 32 px number never grew.

## The general lesson

Every P1 here is a value that was right somewhere and reused somewhere it wasn't:
- `primary` is right as orange text on a dark card and wrong under white text;
- `statusOkFor(dark)` is right as a green icon and wrong as a button fill;
- `tertiary` is right as a light-theme accent and invisible on a dark card;
- an English date pattern is right in English.

None of them is wrong in its own file. Each is wrong in the pair it forms with the thing drawn next to it, and a type, a token name or a test of the token can't see that pair. What can see it is a test that renders the screen and reads back what it drew, in both themes and both languages. That test has to fail first, or it may be reading the theme from before an animation finished.
