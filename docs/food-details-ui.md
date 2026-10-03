# The food detail screen: what a German phone showed, and why nothing caught it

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
