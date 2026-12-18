# The food detail screen: what a German phone showed, and why nothing caught it

> **Note (2026-11-16):** `web_int_portability_test`, `contrast_test`, `app_chrome_test`, `text-wrap.spec.ts` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A walkthrough of the rework of `FoodDetailsScreen`
(`fittnes_tracker/lib/feature/food_tracking/presentation/view/food_detail_view.dart`),
written to be read on its own. It starts from one screenshot and goes through
each fault in it, and then through the ones a second pass against the design
system found. Every fault here compiled, rendered and passed its tests. That
is the point of writing it down.

Line references are to the commit that introduced this document.

---

## 1. The screenshot

A phone set to German opened a food to log it. The screen showed:

- the amount field's label cut to **"Menge in Gr…"**
- its error cut to **"Die Menge …"**
- the field sitting about 4 dp higher than the unit picker beside it, and a
  different height
- the unit picker reading **"Menge in"**, because "Menge in Gramm" had wrapped
  onto a second line and been clipped
- **"Protein (g) … 0.0 g"**: the unit twice, and an English decimal point
  under a keyboard whose decimal key is a comma
- a **brown** app bar and status bar, where every design file says charcoal

None of these is a crash, a type error or a failed assertion. Every one of the
strings was on screen; a test that asks "is the error shown?" passes for all of
them. What was wrong was *how* they were shown, and that only shows up at a
particular width, in a particular language, after a particular scroll.

---

## 2. The brown bar: a Material 3 default nobody had asked for

`ThemeProvider` declares the app bar charcoal, `elevation: 0`. That is true
until content scrolls underneath it. Material 3 then lifts the bar to
`scrolledUnderElevation` (3 by default) and paints a **surface tint** over it
in proportion to that elevation, and the default tint is `colorScheme.primary`.
Our primary is Forge Orange. Orange laid at low opacity over `#333333` is
brown.

So every screen that scrolls had a brown bar once you scrolled, and every
screen that does not had a charcoal one. The status bar is transparent and the
bar paints behind it, so the strip under the clock went brown too.

Nothing in the theme mentioned scrolling, so nothing in a review of the theme
would find it. The fix is two lines in both `appBarTheme`s
(`theme_provider.dart`): `scrolledUnderElevation: 0` and
`surfaceTintColor: Colors.transparent`. The test that pins it
(`app_chrome_test.dart`, "stays charcoal once content scrolls under it") drags
a list under a `ForgeAppBar` and reads the bar's `Material`. It has to scroll:
the same assertion on an unscrolled bar passes on the broken theme.

---

## 3. The portion row: three faults that looked like one

The row is a `TextField` (two fifths of the width) beside a
`DropdownButtonFormField` (three fifths). On a 360 dp phone the field is about
120 dp wide.

**The label.** "Menge in Gramm" does not fit in 120 dp. The unit picker
beside it *also* said "Menge in Gramm" for its grams option, so the screen
said the unit twice and had room for it zero times. The field is now labelled
**"Menge"** ("Amount") in both modes, and the picker **"Einheit"** ("Unit"),
with its grams option reading **"Gramm (g)"**. The field holds a number, and
the picker says what kind.

**The error.** It was the field's `errorText`, so it had the field's 120 dp.
`InputDecorator` ellipsizes a one-line error, which made
"Die Menge muss mindestens 1 g betragen" into "Die Menge …". Raising
`errorMaxLines` would have wrapped it over three lines under a narrow box.
The error now sits under the **whole row** at full width. The field still turns
red through `InputDecoration.error: SizedBox.shrink()`, which gives the red
border without its own text.

**The misalignment.** That was the error too. The row was
`CrossAxisAlignment.center`. An error under the field makes the field's
decorator taller, so centring it moved the box *up* against the picker. On top
of that, the picker had its own `contentPadding` of 14 dp against the field's
default, so the two boxes were different heights even with no error. Both now
take one shared `_portionFieldPadding`, the row is aligned to `start`, and
`food_detail_portion_row_test.dart` measures both `InputDecorator`s: same top,
same height. The test was checked against the old layout, which fails it.

A note on why the test runs at 360 dp in German: that combination is what
showed the fault. In English at 800 dp every label fits, and the same widget
test is green on the broken code.

---

## 4. Numbers: one unit, the user's decimal separator

The macro rows used the `protein`/`carbs`/`fat` strings, which are "Protein (g)"
because they are the labels of input fields elsewhere. Next to a value already
printed as "0.0 g" that says the unit twice. The rows now use `proteinLabel`
and the other bare names that already existed.

The values were `toStringAsFixed`, which always writes a point. The amount
field reads a comma since `FoodItemLimits.parseAmount`
(`docs/mobile-data-usage.md`), so a German user typed "2,5" and was shown
"2.5". Values now go through `NumberFormat('#,##0.#', locale)`:

| value | was | now (de) |
|---|---|---|
| 0 g | `0.0 g` | `0 g` |
| 2.6 g | `2.6 g` | `2,6 g` |
| 75.8 kcal | `76 kcal` | `76 kcal` |
| 7.4 kcal | `7.4 kcal` | `7 kcal` (calories are always whole) |

The extended-nutrient rows got the same treatment at their existing precision.

**Changed in December 2026 (#251).** The macro rows no longer keep a decimal
under 10 g. `_addToLog` stores whole grams and whole kcal (`.round()`), so
"2,6 g" here became "3 g" in the diary, and the search list, which cut with
`toInt()`, showed "2 g" for the same food: three numbers for one value. A
screen that previews what will be logged shows what will be logged, so the
rows now print whole numbers through `DisplayFormat.grams` and
`DisplayFormat.kcal`, as the diary and the search list do. The separator
reason above still holds for every number that keeps a decimal. See
`docs/agent-tester-findings-2026-12.md` §6.

---

## 5. The second pass

The fixes above came from the screenshot. A second pass went through the
screen against the UI/UX checklist (accessibility and interaction first) and
CLAUDE.md's design tokens. These faults were real, but none was in the photo.

### 5a. A double tap logged the food twice

"Add to log" ran two awaited writes, `insertFoodItem` then `addFoodToMeal`,
with nothing between the tap and the first `await` to stop a second tap. Two
quick taps saved two diary entries. The button looked like every other button,
and the only symptom was a doubled meal later.

`_saving` is now set **before the first `await`**, and `_addToLog` returns at
once if it is already set. The flag matters more than the disabled button:
both taps can land in one frame, before the button has rebuilt as disabled. The
test taps twice without pumping in between and counts the `food_item` rows. With
the guard removed, it finds two.

The flag is cleared in a `catch`, not a `finally`. On success the screen pops,
so there is nothing to restore. A failure has to say so (`addFailed`) and
re-enable the button. A `finally` would do the re-enabling and throw away the
reason (`docs/app-chrome-and-insets.md`, last lesson). While saving, the
button's label stays beside the spinner, so a screen reader still hears what
the button is.

### 5b. The error appeared while the user was still typing

To change "100" to "150" you clear the field, and the old field turned red at
the first backspace. The screenshot shows this: an empty red field, a full
error, and the user doing exactly what they meant to. CLAUDE.md asks for
validation on blur. A `FocusNode` now sets `_amountTouched` the first time the
field loses focus, and only then does the error show. The add button is
disabled whenever the amount is invalid, so the delay lets nothing through.
After that first blur, validation is live, so a fix clears the message at once.

The field also takes only `[0-9.,]` now. A phone's number pad offers "-" and a
space, which `parseAmount` could only refuse after they were typed.

### 5c. The values were on the wrong side of the keyboard

The nutrient card was **above** the amount input that drives it. With the
keyboard open, the values you were changing scrolled away. That is visible in
the screenshot: the card is half off the top of the screen. The order is now
name → amount → values. The values card is captioned with the grams it
describes ("150 g", the existing `gramsShort` string), because once it no
longer sits beside the input, the amount is no longer implied.

### 5d. The only action was at the bottom of the scroll

"Add to log" sat under the extended-nutrient card, under the keyboard,
preceded by a heading and a "Category: Breakfast" line. It is now pinned in an
action bar, and the button names the meal itself: **"Add to log · Breakfast"**
(`addToLogMeal`; German "Eintragen · Frühstück"). The heading and category
line are gone, along with the two strings only they used.

The bar is the body's last child, **not** the Scaffold's
`bottomNavigationBar`. That was the first plan, and it would have been wrong in
the way that matters most here. A `bottomNavigationBar` stays at the foot of
the screen, under the keyboard, while `resizeToAvoidBottomInset` shrinks the
body above it. The point of moving the button was to have it above the
keyboard, next to the number just typed. The bar's `SafeArea` is inside the
bar (`top: false`), so it guards only the bar from the gesture strip. The
scroll view above it keeps its own `MediaQuery` and does not pay the inset
twice. The pattern follows the active workout's navigation bar.

### 5e. Colours and type that had drifted from the tokens

- **Buttons.** The template action was `Colors.deepPurple`, the log action
  status green. So the same "save this food" step was two colours, depending on
  which screen you came from, and neither was the brand's. Both now take the
  theme's `FilledButton` (Forge Orange, already contrast-tuned per theme).
- **Macro dots.** These were the *status* tones (`statusBadFor`, …), which in
  the light theme are a darker red, blue and green than the fixed macro colours
  the design specifies. They are now `ForgeColors.proteinColor`/`carbsColor`/
  `fatColor`, as on the Progress dashboard. Calories take `colorScheme.primary`.
- **Headings.** Bare `TextStyle(fontSize: 18, bold)` has no family, so it
  inherits the theme's body face, Exo 2. The design's headings are Montserrat.
  Card titles now use `textTheme.titleLarge` at 18 (`_cardTitle`), and the food
  name uses `headlineSmall`. Values use Montserrat bold with tabular figures, so
  the digits do not shift sideways while the value animates.
- **The Premium chip** was an amber fill under default-coloured 12 px text:
  under 2:1 in both themes. It is now `StatusBadge(tone: warn, compact: true)`,
  whose tint and foreground colours are measured in `contrast_test.dart`.
- **The locked card's "Upgrade" button** was `onPressed: () {}`, a
  premium-gated feature with no path to the paywall. It now calls `openPaywall`.

### 5f. Width and wrapping

The page body is wrapped in `ContentPane`, like every other food screen, so on
a desktop browser it stops at 840 dp instead of stretching across the monitor.
Every value row puts its label in an `Expanded`, so "Kohlenhydrate" at a large
text size wraps instead of overflowing the card. The 360 dp test run found that
overflow by 8 dp with the test font.

---

## 6. Why the compiler and the tests had nothing to say

Every fault in this document comes from one of three causes:

1. **A default nobody chose.** Material 3's scrolled-under tint, and
   `InputDecorator`'s one-line ellipsized error. Neither appears in our code,
   so neither appears in a diff, and both appear on every device.
2. **A condition the tests never ran in.** The suite ran in English, at
   600–800 dp, without scrolling. The label, the error, the misalignment and the
   overflow all need a narrow phone in German, and the bar needs a scroll.
3. **A test that asked whether, not how.** "The error is shown" is true of
   "Die Menge …". "The button adds the food" is true when it adds it twice.

The new tests ask how: what height and top each box has, how wide the error
is, how many rows a double tap writes, what colour the bar is *after* a scroll,
and whether the button is on screen in a 560 dp viewport.

## 7. What to take from this

1. **Test layout where it breaks, not where it was designed.** A row of two
   fields is only a test if it runs at the narrowest width, in the longest
   language you ship.
2. **A theme is not only the values you set.** Read what the framework does
   with the ones you did not, and pin the ones that matter by doing the thing
   that triggers them: scrolling, focusing, erroring.
3. **Guard an async action before its first `await`**, not by disabling the
   button. The rebuild that disables it comes a frame later than the second tap.
4. **Put an action where the hand already is.** A pinned bar belongs above the
   keyboard, and on a Scaffold that means the body, not the bottom bar.
5. **One unit, one separator, one face.** A value printed with its unit next to
   a label that repeats it, or with a point under a comma keyboard, does not
   look wrong to a reviewer reading English at a desk.
6. **A `catch` that calls every failure "offline" will hide a crash for
   ever.** The web app's sync threw on the same line on every run, and the
   only symptom was a screen that never filled. A line of logging in that
   `catch` found it in one run (§8a).

---

## 8. The other screens, through a browser

After the food detail screen, the same review was run against the rest of the
app with the Playwright sweep in `e2e/` (`docs/e2e-playwright.md`). It drives
the real web bundle against a seeded local API, at 390, 800 and 1440 px, in
English and then in German. The German pass is what this document has
argued for all along: the faults are in the language and width nobody tests in.

### 8a. The web trainee app never synced at all

The first German screenshots showed every screen on its defaults: a 2,000
kcal goal, 85 kg, no meals. The suite's `waitForSync` waited its full 30
seconds every time, and then took the screenshots anyway. The browser log
showed why. Not one request reached `api/Sync`, and the pull's `catch`, which
treats every failure as "no network, try later", was hiding this:

```
RangeError: max must be in range 0 < max ≤ 2^32, was 0
```

`SyncLease` names each run with `Random().nextInt(1 << 32)`. On the Dart VM,
`1 << 32` is 4294967296. Compiled to JavaScript, shifts are 32-bit, so
`1 << 32` is **0**, and `nextInt(0)` throws. That happened before the first
request of every run, push and pull alike. A trainee using the web app logged
meals into the browser's database, and none of them ever left it.

No test could see it: every test runs on the VM, where the line is correct.
The bound is now spelled out (`0xFFFFFFFF`). `test/core/web_int_portability_test.dart`
refuses any shift of 32 or more anywhere in `lib/`, because that is the only
way a VM test can know about a JavaScript rule.

### 8b. A fresh sign-in keeps the default goals (found, not fixed)

With sync working, the Food tab still read "2186 / 2000 kcal" and the
Dashboard "85.0 kg", against a seeded 2,900 kcal and 96.1 kg. The server
still held 2,900, and the first pull completed. The reason is
`_pullUserSettings` (`body_sync.dart`): it writes the server's settings only
when the device has **no settings row at all**. That rule is deliberate,
because settings carry no sync status and the pull cannot tell an unsent local
edit from a clean copy. On this fresh browser a row existed before the first
pull: the first sync already sent a request to `api/UserSettings`, and the
settings push is the only code that calls it. So the server's goals never
arrived. I did not pin down what creates that row so early.

Two things follow, and both are decisions about the sync design, not this
screen. Either a row nobody has edited is told apart from one somebody has (a
dirty flag, or a "came from defaults" marker), or the first pull after sign-in
is allowed to overwrite. Separately, `UserGoalsProvider` reads settings once
at startup and is not among the providers `_pull` in `main.dart` refreshes.
Even a pull that did write the settings would leave the Dashboard on its
defaults until the next start. That one is a one-line fix, left out here
because it could not be shown working while the first problem hides it.

### 8c. The Food tab's summary had the food detail's faults

- The day was printed with fixed patterns: `'EEEE, MMMM d'` gave
  "Samstag, Oktober 3", and `'EEE, d MMM yyyy'` gave "Sa., 3 Okt. 2026" with
  no full stop after the day. They are now `DateFormat.MMMMEEEEd` and
  `DateFormat.yMMMEd`, which carry each locale's own order and punctuation.
- Macros read "42g", and shares "8.4%" under a German keyboard. They now read
  `gramsShort` ("42 g") and `NumberFormat.decimalPercentPattern` ("8,4 %").
- The macro numbers were drawn in pastel tints (`#E57373`, `#64B5F6`,
  `#81C784`) measuring 2.0–3.0:1 on the white card. The icons now carry the
  fixed macro colours and the numbers the text colour, the same split the food
  detail's dots use. The share line was `onSurface` at 55%, about 3.2:1 at
  12 px; it now uses `bodySmall`'s grey.
- The summary and meal cards had `elevation: 4` on a theme whose cards are
  flat. They are flat now.
- Each meal's "+" told a screen reader **"Lebensmittel zu Breakfast
  hinzufügen"**. The tooltip passed the stored category key, while the card
  title beside it used the localised one. The localisation was a map
  copied into three screens. It is now one function,
  `mealCategoryLabel` (`presentation/meal_category_label.dart`), and the copies
  are gone.
- The macro row, the date bar and the tracked-nutrients title overflowed when
  the test font made the text wide, which is how they would behave at a large
  system text size. Each now gives its text a flexible share of the row.

### 8d. Found, and left for a decision

*Since resolved:* the "Fitnessstudio" wrap (the text-wrap session's
`navGymShort`, "Training", merged into this branch); the Gym tab's ISO date, the
Dashboard's and Progress's decimal points, and the Profile tab's Upgrade button
(§9). The settings-sync row did not reproduce in the §9 run on a fresh database
with the text-wrap session's paced sign-in, so it looks timing-dependent; it is
left in the table because nothing was changed that would explain it going away.

These are real but bigger than this change, or not clearly the app's to fix:

| Where | What | Why not here |
|---|---|---|
| Bottom bar, 390 px, German | "Fitnessstudio" wraps onto two lines under its icon | `ForgeNavBar` is shared by both clients. A shorter label (`navGymShort`) or a label policy is a design call |
| Gym tab | Date reads "2026-10-03" (ISO), not localised | Separate screen and date-picker flow |
| Dashboard | "85.0 kg", "-5.0 kg": decimal point in German | Same fix as §4, in another feature; worth one sweep across all `toStringAsFixed` |
| Progress | "0.0" in a stat tile | As above |
| Tracked-nutrients card | The same low-contrast amber "Premium" chip the food detail had | The card is in `core/widgets` and `StatusBadge` is in `trainer_console`. Moving `StatusBadge` to `core` is the right fix and touches every console import |
| Profile tab | Tab says "Profile", app bar says "Settings". The "Upgrade" button is white on raw Forge Orange (2.83:1) | Naming is a product call; the button needs `forgeOrangeOnLight` or a dark label |
| Food tab rows | Edit and delete buttons measure 48×40 inside a dense `ListTile` (below 44) | Changing tile density changes every meal card's rhythm |
| Add-food screen | The search field sits mid-screen above a blank area, and the screen is white against `#F5F5F5` everywhere else | Needs its own layout pass |
| Settings sync | A fresh sign-in keeps the device's default goals instead of the account's (§8b) | Sync design: the settings pull is deliberately skipped when any local row exists |
| Seed data | Each seeded meal is missing the food passed when it was created. `POST api/Meal` stores the legacy `FoodItemId` but makes no meal-food entry | The app adds foods through the entries endpoint. The seed script should too, unless a shipped client relies on the legacy field |

---

## 9. Every screen, the same check

The owner then asked for every screen to get the treatment the food detail
screen got. The text-wrap session (`docs/text-wrap-check.md`) had already
built the tool for reaching them: a crawler that taps every control on every
screen, up to three taps deep, in English and German. It knew about one fault,
wrapping. This pass added one thing to it: with `WRAP_SHOTS=1` it keeps a
screenshot of each screen it finds, at the top and at two scroll positions
(`e2e/tests/text-wrap.spec.ts`, `record`). The German run produced about 170
distinct phone screens at 360 dp and 36 Trainer Console screens at 1440 px.
Every one was looked at by eye against the checklist the food detail screen
was held to: cut-off or wrapped text, fields out of line, units said twice,
numbers and dates in the wrong language's shape, buttons off the theme, colours
that don't clear contrast, English on a German screen.

The screenshots found the faults on screens. A plain-text search of `lib/` found
the same patterns on screens the crawler cannot reach (an error message, a
finished import, a chart with one point). Both lists are below.

### 9a. One place that formats a number, a weight, a macro line or a date

The biggest group of faults had one shape: every screen built its own numbers.

| What the screens did | What it printed in German |
|---|---|
| `toStringAsFixed(1)` | "96.1 kg", "0.0", "-3.9 kg", "1.5 MB" |
| `'${grams}g'` | "42g", beside "42 g" on the next screen |
| `'P: ${p}g · C: ${c}g · F: ${f}g'` | the English letters, under "Kohlenhydrate" |
| `'$cal cal • ${p}g protein …'` | English words |
| `DateFormat('MMMM d, y')` (no locale) | "October 1, 2026" |
| `DateFormat('d/M')`, `'d.M'` | "3/10" in German, and "3.10" in English |
| `'${year}-${month}-${day}'` | "2026-10-03" |

`DisplayFormat` (`lib/core/utils/display_format.dart`) is now the one place
those strings are made. `DisplayFormat.of(context)` gives `decimal`, `kg`,
`grams`, `kcal`, `macroLine` (with the language's own short letters, so German
says "K" for Kohlenhydrate), and seven date shapes. Weight tracking, the weight
chart and card, Progress, the Food tab and its rows, food search, the
quick-add sheet, meal templates, the Gym tab, account settings, registration,
and the console's client detail, dashboard, licence banner, session review and
meal detail all print through it. `NutrientBarRow`, `PersonalBestCard` and the
chat attachment sizes take the locale as an argument instead, because they are
static helpers called from places with no `BuildContext`. `AppLocalizations`
carries `localeName` for exactly that.

**The dates have one decision in them that isn't obvious.** For German the
formatter uses `intl`'s own skeletons ("3. Okt.", "Samstag, 3. Oktober"). For
English it spells day-first patterns out ("3 Oct", "Sat, 3 Oct 2026"), because
the app's English is British ("Fibre", "recognised") and `DateFormat.MMMd('en')`
is the American "Oct 3". The licence banner's test already refused "Sep 3";
the first version of this formatter used the skeletons everywhere and would
have failed it.

### 9b. English on German screens

`gen-l10n` checks that every key has a translation, not that the translation
isn't the English left in place, so these all passed:

- Strings never translated: `workoutName` ("Workout Name"), `saveWorkout`
  ("Workout Speichern"), `noWorkoutsFound`, `setLabel` (the active workout's
  "Set 1"), and `kg`, which was "KG" in both languages. That made "Aktuelles
  Gewicht (KG)" and a "KG" field suffix next to every other screen's "kg".
- Strings that never reached the translations: the rest timer's
  "Rest Timer", the plan editor's "No sets added yet", the weight chart's "Not
  enough data to show chart", the console chat list's "No messages yet" (and
  its screen-reader ", 2 unread, last message: …"), food search's "Generic"
  fallback, and the workout editor's difficulty, which printed the enum's own
  name ("beginner").
- "Übung(en)", "Satz/Sätze" and "exercise(s)" in nine messages are now ICU
  plurals ("1 Übung", "4 Übungen"). So is the seat meter, which said "Noch 1
  Plätze frei".
- The "Verified ✓" badge ended in a character Exo 2 has no glyph for. On
  the web build, which loads no fallback fonts, it drew a box. The badge
  already has a verified icon, so the character is gone.

A search for German values identical to their English ones lists 51 keys.
Almost all are words German shares ("Protein", "Start", "Pause", "Vitamin
A"); the three that weren't are fixed above.

### 9c. Contrast

- **Muted text.** 60 lines in 25 files drew secondary text as `onSurface`
  dimmed to 50–60%. At 55% on white that is about 3.3:1, under the 4.5 small
  text needs. Captions, field hints and stat labels on nearly every screen
  used it. The theme now sets `onSurfaceVariant` to the greys `bodySmall`
  already used (`ForgeColors.mutedTextLight` #666, 5.74:1 on white;
  `mutedTextDark` #B0B0B0, 6.94:1 on the dark card), and those lines use it.
  Icons were left alone: they need 3:1, which 55% clears. `contrast_test.dart`
  now measures `onSurfaceVariant` on every surface, and also that the dimmed
  colour it replaced really failed, so the reason for the token is pinned
  as well as the token.
- **Raw Forge Orange under white.** "Trainer beitreten", the chat send
  button and the Settings "Upgraden" button were white on #FF6B3E, 2.83:1,
  which is the reason `forgeOrangeOnLight` exists. The first two take the
  theme's primary. Upgrade sits on a charcoal card in both themes, where the
  darker orange would barely stand apart from the card, so it keeps the brand
  orange with a black label instead.
- **The console's banners** drew their action ("Upgrade") and icon in the raw
  status colour on that colour's own 12% wash, about 1.8:1 for amber.
  `ConsoleBanner` now takes a `StatusTone` and gets both colours from
  `StatusBadge.tintOf`/`foregroundOf`, as CLAUDE.md asks of anything toned
  like a status badge.

### 9d. Layout

- **`ContentPane` centred vertically.** It wrapped its child in `Center`, and
  a scroll view handed loose constraints sized itself to its content and was
  centred. That left Weight goals' form and the add-food screen's empty search
  floating halfway down an empty page. It is `Align(topCenter)` now; the pane's
  job is horizontal.
- **The invite code** (28 px, wide tracking) broke onto a second line at
  360 dp ("377FDDCADE2 / F"), which reads as two codes. It scales down now.
- **"Zuweisen an R…"**: the plan form's Cancel sat beside the assign
  button and left it room for one letter of the client's name. Below 400 dp,
  Cancel now goes underneath.
- **The Gym tab's date** went from ISO to "Sa., 3.10.", the compact form:
  the Food tab's longer "Sa., 3. Okt. 2026" was cut to "Sa., 3. Ok…" beside
  the row's four controls in the verification run.
- **"Kohlenhydrat/e"**: §8c gave each macro a third of the Food tab's row,
  which fixed the overflow but broke the word mid-way at 360 dp. The label
  scales down instead of wrapping.
- **Weight goals** headed each field with its own label a second time.
- **The workout builder's day chips** had no spacing and touched.
- **A finished workout's "Bearbeiten" button** broke into "Bearbeit/en" on
  the Gym tab. Only the verification run reached it, because only that run's
  date landed on the seeded completed session. Both labels on that card now
  scale down instead.

### 9e. Smaller things the screenshots showed

- Food search's quick-add sheet confirmed with "Aktualisieren" ("Update")
  when it adds a new entry. `PortionSheet` takes a `confirmLabel`.
- The weight dialogs labelled the entry's date "Startdatum" (start date) and
  set their buttons in capitals (`toUpperCase()`), unlike every other button.
  The dashboard's weight card did the same.
- Adding a workout to a plan showed a debug snackbar to the user: "Found 12
  workouts in database".
- `/add-food` reached without a meal had an empty app bar and a button
  reading "Eintragen ·".
- The sort dialog listed "Protein (g)" beside plain "Kalorien".

### 9f. Found, and left for a decision

| Where | What | Why not here |
|---|---|---|
| Built-in exercises, German | The German descriptions are machine word swaps inside English sentences: "Lie down on the Boden and secure your feet… behind your Kopf" ("Boden" alone appears 225 times in `seed_exercises_data.dart`) | Hundreds of descriptions need translating, or the German ones dropped so English shows until they are |
| Trainee device, workouts | The active workout, its jump-to list and the plan editor show no exercise names for the seeded plan, while the console shows "Back Squat" for the same exercises | Sync or seed data, not layout; needs its own trace |
| Dark theme buttons | The dark theme's `FilledButton` is white on raw Forge Orange, the same 2.83:1 §9c fixed in three places | A theme-level colour decision for dark mode |
| Food tab rows | Edit and delete still measure 48×40 in a dense `ListTile` | As in §8d |
| Licence tiers | "Tarif Free" | Tier names may be product names; a naming call |
| Active workout inputs | A logged weight is prefilled with `toString()`, so German shows "0.0" and "62.5" in the field | Typing a comma already works (`replaceAll(',', '.')`); prefilling in the locale touches every set field's controller, so it is its own change |

### 9g. What the general lesson adds

The food detail screen's lesson was to test layout where it breaks. Across the
whole app, the lesson is that **a repeated pattern is a pattern to remove, not
to fix in each place.** Twenty `toStringAsFixed` calls were twenty chances to
forget the locale, and every one of them took it. Sixty dimmed `onSurface`
lines were each a reasonable reading of "muted". Each had been reviewed on its
own, and nothing was wrong with any one of them that a reviewer could see in a
diff. Once there is one formatter and one muted-text role, the next screen has
to go out of its way to get it wrong.


## 10. A food in a meal template could only be deleted

A trainee building a meal template who mistyped a food's grams had one way
out: remove the food, search for it again, and pick the amount again. Both
template forms (`CreateMealTemplateScreen`, `EditMealTemplateScreen`, which the
Trainer Console's meal library also uses) drew each food as a row with a
delete button and nothing else. No test caught it, because it isn't a wrong
answer: the form saves exactly what it holds. It just gave the user no way to
change what it holds.

**A template food is always grams.** It doesn't matter whether the food was
picked as "2 slices", "1 serving" or typed in grams; the detail screen hands
back the actual grams (`food_detail_view.dart`, `_actualGrams`) and the form
stores `quantity` in grams with unit `'g'`. So editing it asks one question,
"how many grams?", and needs nothing about servings. A food that never had
servings is edited the same way.

**It reuses the diary's sheet.** Tapping the row, or its edit button, opens
`showPortionSheet`, the same sheet the diary's "Edit portion" and the recent
list's quick-add use, through `showTemplateItemPortionSheet`, which only wraps
the item as a `FoodItemData` for it. That gets the sheet's refusals for free:
under 1 g, or more than one entry can hold (`FoodItemLimits.fitsOneEntry`),
is refused on screen, not clamped silently later by the push
(`MealTemplateLimits`, `docs/mobile-data-usage.md`). A text field on the row
itself was the alternative. It would have needed its own parsing, its own
limits and its own "save on blur", which is a second copy of the very sheet
the diary had to merge two copies of.

**Scaling is one method on the item.** `MealTemplateItem.withQuantity(grams)`
multiplies calories, protein, carbs, fat and every micronutrient by
`grams / quantity`, with the micronutrients through
`ExtendedNutrients.rescale` so a nutrient nobody reported stays null
(`docs/trainer-console-micronutrients.md`). A stored quantity of 0 is read as
100 g, as every screen reads a food's `gramm`. The edit changes only the form's
list; nothing is written until **Save**, as with adding and removing.

The lesson is the usual one for forms. Every value the user types needs a way
back to being edited, and a list row that can only be deleted turns one typo
into a whole search.
