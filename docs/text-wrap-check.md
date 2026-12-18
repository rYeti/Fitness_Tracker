# Wrapped button text: how the app was checked, and what that found

> **Note (2026-11-16):** `text-wrap.spec.ts`, `seed-review-data.mjs`, `wrap-report.mjs`, `label-widths.mjs` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A walkthrough of why button labels were breaking onto two lines, how every
screen was checked for it in both languages, and the four unrelated defects the
check had to get past before it could see the app at all. Written to be read on
its own.

Line references are to the commit that introduced this document.

---

## 1. "Fitnessstudio" did not fit in 72 pixels

The report was a screenshot: the German bottom bar on a phone, the selected Gym
tab reading

```
Fitnessstud
io
```

A Material 3 `NavigationBar` divides its width equally between destinations.
On a 360dp phone, five destinations get 72dp each, and the label inside one is
laid out with that width as its maximum. Exo 2 SemiBold at 12px needs 80dp for
"Fitnessstudio", so Flutter did what text layout does when a word is wider
than its box: it broke the word. Nothing failed. There is no overflow stripe
for a `Text` that wraps, no exception, no analyzer warning, and no widget test
that asserts a label is on one line — a wrapped label is a perfectly valid
layout, just an ugly one.

The English label is "Gym", which is why this had never shown up: every check
the repository had ran in English, and in English it fits with room to spare.

That is the whole class of bug in one example. A label is written for one
language and one width, and it breaks in another language or a narrower
screen, silently. Fixing the one the screenshot showed would leave every other
one in place, so the task became: find all of them.

---

## 2. Why a browser can't see a line break, and how the check sees it anyway

The Trainer Console is a Flutter web app, and the repository already has a
Playwright suite that drives the web build (`docs/e2e-playwright.md`). But
Flutter web paints everything into a canvas. The DOM holds the accessibility
tree — names and roles — and nothing about how a label was laid out. A label
on one line and the same label on two lines produce identical DOM.

So the check asks Flutter. A build made with
`--dart-define=FORGE_TEXT_WRAP_PROBE=true` installs two JavaScript functions
(`fittnes_tracker/lib/core/debug/text_wrap_probe_web.dart`):

- `forgeTextWrapProbe()` walks the element tree and, for every `RichText`,
  compares its laid-out size with its one-line size. Taller than one line is a
  wrap; wider on one line than its box is a cut. Each finding carries the
  controls it sits inside — button, tab, chip, nav destination, menu item — so
  a wrapped button label can be told apart from a paragraph that is meant to
  wrap.
- `forgeRenderedTexts()` returns every text currently laid out.

Without the define, `installTextWrapProbe()` returns on its first line and the
compiler drops the rest; on Android, iOS and desktop the stub
(`text_wrap_probe_stub.dart`) is all that is compiled. Production builds carry
nothing.

### Finding the screens: a crawler, not a list

`e2e/tests/text-wrap.spec.ts` drives the app in English and German at 360px
(the narrowest common Android width) and, for the console, 1440px. The first
version visited a fixed list of screens one tap deep. It found the
"Fitnessstudio" label and three others, and it could not say what it had
missed — which is the question the owner asked next.

The current version explores. From each root (a tab, a route, or a screen that
needs input to reach, like a plan wizard with a name typed in) it taps every
control on screen once, and anything that opens — a dialog, a sheet, a menu, a
pushed route — becomes a screen to explore in turn, up to three taps deep.
Three decisions make that affordable:

| Decision | Why |
|---|---|
| A screen is identified by the UI copy on it, not its data | Filtering the exercise list by muscle group changes every row. Identified by all its text, each filter was a "new screen", and the budget went on chips. Only control names that are ARB strings count. |
| An in-place change is not undone | A filter or toggle leaves 70% of the screen's controls in place; the crawler carries on from there instead of reloading. Reloading after each one cost ~15s a tap. |
| Explored screens are shared between parallel tests | Two roots that reach the same dialog explore it once. |

And it never taps anything whose name reads as deleting, saving, sending,
signing out, skipping or leaving the app. Those are the controls that would
change the data every other test reads.

### Measuring what was checked

`forgeRenderedTexts()` is what makes "did it check everything?" answerable.
`e2e/tools/wrap-report.mjs` matches every rendered text against every ARB
string and reports, per language, how many were drawn at least once, how many
are only ever tooltips or screen-reader labels (and so never drawn), and which
were never reached, grouped by the file that uses them.

The final run: 82 roots, about 820 taps, 265 distinct screens and dialogs, and
just under half of all ARB strings drawn on screen. The other half is mostly
error messages, snackbars after saves, validation text, and states a seeded
account doesn't have — a finished workout, a lapsed licence, a failed upload.

For the control labels in that other half, `e2e/tools/label-widths.mjs`
measures every ARB string the source uses inside a button, tab, chip, segment,
menu item or nav destination, in both languages, with the app's own font, and
lists the ones wider than the room such a control gets on a 360px phone that a
run never saw on screen. Each was then checked against its layout in code
(section 5).

---

## 3. Four things in the way, none of them about text

The crawler's first full run reached 38% of the app. Working out why turned
up four defects, each invisible until something tried to use the app the way
a person would.

### 3a. Sync had never worked in a browser

The trainee screens were empty — no workouts, no meals — for every test.
`SyncLease._newToken()` (`fittnes_tracker/lib/core/sync/sync_lease.dart:62`)
called `Random().nextInt(1 << 32)`. On the Dart VM that is 2^32. Under dart2js,
`<<` compiles to JavaScript's shift, which is 32-bit: `1 << 32` is `0`, and
`nextInt(0)` throws a `RangeError`. Every sync run in a browser failed before
sending a request, and `ForegroundPull` deliberately swallows failures so the
next trigger can retry. It retried, and failed, forever, silently.

The compiler has nothing to say: `1 << 32` is a valid `int` expression on
every platform, it just has a different value on one. The unit tests run on
the VM, where it is correct. The fix is a literal, `0x100000000`, which is
2^32 everywhere. The shape of the mistake: *integer arithmetic that relies on
64-bit ints is a platform assumption*, and the web is the platform where it
fails.

### 3b. The test helper that said "synced" when it hadn't

That bug survived several audits because `waitForSync` (`e2e/tools/audit.ts`)
looked for the seeded calorie goal, "2900", in the page text — a number that
is drawn on a canvas and never appears in the semantics text — and returned
quietly when it timed out. Every audit "waited for sync" for 30 seconds and
then photographed an empty app. It now waits for the `last_pull_timestamp` a
finished pull writes to `localStorage`, and throws when the pull doesn't land.
A wait that cannot fail is not a wait.

### 3c. The seed wrote exercises the app could not read

`Exercise.TargetMuscleGroups` is documented as comma-separated `MuscleGroup`
enum indices. The seed sent names, "Chest, Triceps". The API stores what it is
given; the app parses the field and threw `FormatException: Chest`, so Manage
Workouts showed its error state for the seeded trainee. Nothing had noticed,
because no browser test had ever opened that screen with synced data — which,
per 3a, none could. The seed now sends indices, and also creates the workout
plan the app itself would, so the plan editor has something to open.

### 3d. Five sign-ins a minute

The API allows five auth requests a minute per IP. Six parallel tests signing
in from one machine went over it, a login came back 429, and the app showed
the login screen again. The spec had waited for the Login button to disappear
— which it does while the request is in flight — and took that as signed in.
Sign-in is now paced across workers (at most four a minute, through a lock
file) and confirmed by arriving somewhere past the login screen. The limit is
right for production and was left alone.

---

## 4. What wrapped, and the fixes

| Where | Language, width | Label | Box / needed | Fix |
|---|---|---|---|---|
| Bottom bar, Gym tab | de, 360 | Fitnessstudio | 72 / 80 | `navGymShort`: "Training". The app bar kept "Fitnessstudio" until December 2026; it now uses `navGymShort` too, so the title matches the tab (`docs/agent-tester-findings-2026-12.md` §10) |
| Register, account type | en+de, 360 | Coaching clients / Ich betreue Kunden | 98 / 109, 128 | "For clients" / "Für Kunden", parallel to "For myself" / "Für mich" |
| New plan wizard, stepper | en+de, 360 | Workout name | 80 / 89 | step label `stepName`: "Name" |
| Meal templates, tabs | en+de, 360 | Breakfast / Mittagessen / Abendessen | 58 / 62–79 (cut) | tab label padding 4 instead of 16 |
| Food detail, unit dropdown | en+de, 360 | Quantity in grams / Menge in Gramm | 111 / 126–133 (cut) | `portionUnitGrams`: "Grams" / "Gramm" |
| Custom food dialog | de, 360 | Zum Protokoll hinzufügen | 184 / 192 | "Eintragen" |
| Console builder, new plan | en+de, 360 | Assign to Robert Meyer | 154 / 174 | one line with ellipsis; German verb first |
| Console builder, day header | de, 360 | Neuer Tag (beside the unsaved badge) | 80 / 83 | badge "Nicht gespeichert" |
| Food search, sort dialog | de, 360 | Höchster Ballaststoffgehalt, Kohlenhydrate (g) | 196 / 216, 136 / 140 | own key for fibre; 8px row padding |
| Plan editor, empty state | de, 360 (measured) | Aus geplanten Trainings hinzufügen | 296 / 308 | "Geplante Trainings übernehmen" |

Two decisions in that table are worth spelling out.

**Shortening copy versus shrinking type.** Every fix changes the words or the
padding, never the font size. A smaller font fixes one label at one width and
makes the app inconsistent everywhere; the design handoff fixes the type scale.
Where a short label exists in the same spirit — the console already had
`consoleNav*Short` for its bottom bar — the trainee bar now follows it.

**Ellipsis only where the length is unknowable.** "Assign to {name}" contains a
client's name, so no wording fits every client; it is the one label told to
ellipsise. The German had the verb last ("{name} zuweisen"), so an ellipsis
would have cut off the action and kept the name — it now reads "Zuweisen an
{name}". Every other label was made to fit, because an ellipsised button label
is a label nobody can read.

**The fibre option was a string bug, not a width bug.** The sort dialog built
its fibre label by cutting "Highest " or "Höchste " off `sortHighestFibre`.
The German string is "Höchster Ballaststoffgehalt" — with an *r* — so the cut
never matched and the option read as a whole sentence. String surgery on a
translation works for the translations its author was looking at. It now uses
`nutrientFiber`, and the dead key is gone. The same dialog's sort-direction
tooltip was hard-coded English; it is localised.

Left as they are: dialog titles, list-tile subtitles, settings descriptions and
the console's stat-tile captions wrap onto a second line at 360px. Those are
paragraphs and captions in boxes sized for two lines, not control labels, and
the report lists them so the decision is visible.

---

## 5. What the browser could not reach

`label-widths.mjs` lists 24 label/language pairs that are wider than 112px
(the room a button gets sharing a row on a 360px phone) and were never drawn
by a run. Checked against their layout:

- Dialog actions ("Gewichtseintrag löschen", "Trotzdem abmelden") sit in an
  `OverflowBar`, which stacks the buttons full-width when two don't fit side
  by side, so the label never wraps.
- Full-width or `minimumSize`-220 buttons (Manage billing, Back to login, the
  CSV importers, "Already have an account?") have the room.
- Popup menu items size to their content up to 280px.
- Several are not labels at all: a semantics string, snackbar text inside an
  `onPressed`, a tooltip.

That left the plan editor's empty-state button, fixed above.

---

## 6. Running it again

```bash
# A local API, seeded (see docs/e2e-playwright.md for the API and database)
node e2e/tools/seed-review-data.mjs

# A probe build pointed at it
flutter build web --release --no-web-resources-cdn \
  --dart-define=FORGE_API_URL=http://127.0.0.1:5080/ \
  --dart-define=FORGE_TEXT_WRAP_PROBE=true

# The sweep (about 35 minutes with six workers), then the two reports
cd e2e
WRAP_CHECK=1 npx playwright test text-wrap.spec.ts --project chromium-desktop --workers 6
node tools/wrap-report.mjs      # audit-out/wrap-report.md
node tools/label-widths.mjs     # audit-out/label-widths.md
```

`WRAP_LOCALES`, `WRAP_PHONE_WIDTH`, `WRAP_DEPTH` and `WRAP_BUDGET` narrow or
widen a run. `WRAP_SHOTS=1` also keeps a screenshot of every screen it finds,
at three scroll positions, in `audit-out/wrap/shots/` with an `index.tsv` of
what each one is; that is how the design review in `docs/food-details-ui.md`
§9 saw every screen. A new language is an ARB file and an entry in the spec's `arb`
map; a new screen that needs input to reach is a root in `ROOTS`.

---

## 7. The short version

- A wrapped label is a valid layout. Nothing in the toolchain reports it, so
  it has to be looked for, in every language, at the narrowest width.
- Flutter web hides layout from the DOM; ask the framework instead.
- "Did we check everything?" needs a number. Count what was drawn against
  what exists, and say what was not reached.
- `1 << 32` is 0 on the web. A helper that times out silently is not checking
  anything. A seed that writes what the app can't read hides every screen
  behind it. Each of these kept the app invisible to the very check that
  would have found them.

---

## 8. The console's bottom bar had seven tabs

A trainer's screenshot (German, 07:48) showed the Check-ins tab reading
"Check- / ins" under its icon. It was the same defect as §1, one level up: not
one label too wide for its slot, but too many slots.

The console started with five sections. Programmes, then Check-ins, were each
added in their own change, and each change added one more destination to the
same `NavigationBar`. That bar divides its width equally, so a 360dp phone gave
each of seven destinations about 51dp, and the selected one's 64dp indicator
pill was wider than its own slot. Nothing failed: the bar is a valid layout at
any count, the text-wrap sweep's phone roots reach the console sections by URL
(`/console/{section}`) rather than by tapping the bar, and every addition looked
reasonable on its own. Wording could not fix it either; "Bibliothek",
"Rückblick" and "Ernährung" do not fit 51dp at 12px in any spelling.

**The rule: a bottom bar holds at most five destinations** (Material's own
3-5 guidance). `_BottomNav` now shows Dashboard, Messages, Builder and
Session Review, and a fifth **More** destination opens a sheet with Programmes,
Nutrition and Check-ins under their full names. More carries the sum of
the hidden sections' badges, so a check-in waiting for review is still visible
from the bar, and its screen-reader label says so. The desktop sidebar still
lists all seven.

Rejected: icons only on phones (seven unlabelled glyphs, and the pill still
overflows its slot), a horizontally scrolling bar (not a stock widget, and tabs
hide off-screen), and a smaller font (the type scale is fixed, §4).

The sheet's first version broke the moment a check-in was waiting. Its row put `UnreadBadge` in a `ListTile`'s `trailing` slot, and the badge centred its count with `Container(alignment: Alignment.center)`. A `Container` with an alignment wraps its child in an `Align`, and an `Align` grows to the largest size its constraints allow. In a chat row those constraints are loose and small, so the badge looked right; the trailing slot offers the whole tile width, so the badge took all of it and the tile failed its layout. `shell_test.dart` opened the sheet with nothing waiting and never drew the badge. The check-ins test that should have drawn it still looked for Check-ins in the bar, and failed for the wrong reason, which kept every Android release red until someone read the failure. The badge now centres with `Center(widthFactor: 1, heightFactor: 1)`, which sizes to the count wherever it is placed, and the test opens Check-ins through More with a review waiting. A widget that shows a count belongs to the slot it is put in, so it must be its own size and never fill the space it is given.

When an eighth section arrives it goes in the sheet. The check that would have
caught this is a count, not a width: `shell_test.dart` pins five destinations on
a 360dp phone.

## 9. The roster table's badge sat on the date

A trainer's phone screenshot (German, dark theme) showed the Dashboard's table
view with "Keine Daten" painted over the "Letzte Einheit" column ("Keine
Daten26 März"), and the column header "ADHÄRENZ (28 T)" broken over two lines.

`_RosterTable` already had a `compact` mode for narrow screens, but all it did
was drop the Programme column. The three columns left kept their desktop flex
ratio of 3 : 2 : 2, so on a 360dp phone the adherence cell was about 85dp wide.
`StatusBadge` is a `Row` that sizes to its label, and "Keine Daten" with its
icon needs about 110dp. The badge sat in an `Align` inside the cell, and an
`Align` lets a child wider than itself overflow sideways instead of clipping
it, so the badge drew across the neighbouring cell. Flutter only reports an
overflow when a `Flex` runs out of room; a child bigger than its `Align` is a
legal paint, so there was no yellow-and-black stripe and no test failure. In
English "No data" fits in 85dp, which is why nobody saw it on a desktop or
in an English build.

The fix gives a phone a list row instead of a squeezed table. Compact rows now
have two parts: the avatar with the name, the programme and "Zuletzt: 26. März"
(the same `lastSessionOn` line the grid cards use), and the adherence badge at
its own width on the right. The header has two labels to match, with the
adherence label at its own width, so it doesn't wrap either. The desktop table
is unchanged, apart from its date now going through
`DisplayFormat.dayMonth` instead of a `DateFormat('d MMM')` written in the
table (`docs/food-details-ui.md`'s rule; it is the same "26. März" the cards
already showed).

Rejected: shrinking the badge with a `FittedBox` (a smaller font, which §4
rules out), and letting the toggle fall back to the card grid on phones (the
toggle is shown on every width, so a layout it can't switch to would make it a
dead control, which is the reason `compact` exists).

The general point is the one in §1 with a twist. A wrapped label is a valid
layout, and so is a badge painted outside its `Align`. Either one has to be
seen, at 360dp in German, because nothing reports it.
