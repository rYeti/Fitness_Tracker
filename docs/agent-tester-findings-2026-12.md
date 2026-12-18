# Fourteen findings from agent testers (issues #242–#255)

In December 2026 a group of Claude agents tested the app the way people do:
each one played a persona on an Android emulator or an iOS simulator (a
British pensioner on a small phone at 130 % text, a German lifter, a user at
200 % text, a tablet owner), against the production API, on debug builds.
They filed fourteen issues in one day. Thirteen are covered here; the
fourteenth, #254 (accessibility labels and tap targets), was fixed in parallel
and has its own section at the end.

Most of what they found is small. What makes it worth a document is that
almost none of it could have been found by the compiler or by the test suite
as it stood, and the reasons repeat. A check that compared a value with
itself. A navigator call that the router never heard of. A locale that was
supported and still wrong. Three screens showing the same number with three
different rounding rules. A layout that is valid at 100 % text and broken at
130 %. Each section says what was wrong, why nothing flagged it, what was
decided and what was left. The last section is the shape they share.

Line numbers refer to commit `4bce647`, where all of these fixes had landed.

| Issue | What the tester saw | Outcome |
| --- | --- | --- |
| #242 | Starting a workout whose exercise has no sets crashes | Fixed (§1) |
| #248 | Back on the active workout leaves it, drops reps, resumes at the wrong exercise | Three faults fixed; the lost reps not proven (§2) |
| #249, #255 | Back during sign-up or setup loses answers; a back arrow on every tab root | Fixed through one router call (§3) |
| #250, #255 | Setup asks name and age again, pre-selects Male; no name on the dashboard | Fixed (§4) |
| #246 | A British phone's date picker is American | Fixed (§5) |
| #251 | The search list and the food detail round macros differently | Fixed; one rule changed in `docs/food-details-ui.md` §4 (§6) |
| #252 | The custom-food form keeps errors after they're fixed | Fixed (§7) |
| #244 | The weight chart's labels stack and clip at 200 % text | Fixed for this chart; the Progress charts not (§8) |
| #243, #245 | Dialogs, rows and labels overflow at larger text sizes | Most fixed; four left (§9) |
| #247, #255 | English on German screens; titles that don't match their tabs | Fixed (§10) |
| #253 | No confirmation after adding food, saving a goal, deleting the account | One was missing, now added (§11) |
| #255 | Banner, weight chip, icon, button colour, FAB, theme switch | Fixed (§12) |
| #254 | Accessibility labels and tap targets | §14 |

---

## 1. #242: a list nobody had thought could be empty

A plan can be saved with an exercise that has no sets: the plan editor shows
"No sets configured" and lets the day be saved. Starting that workout threw
`RangeError (length): Invalid value: Valid value range is empty: 0` at
`exerciseData.templates[_currentSetIndex]` (`active_workout_view.dart:1510`).
The active workout's set-by-set view assumes every exercise has at least one
set template, and nothing on the way in guaranteed it.

The issue suggested two fixes: open the workout with one default set, or stop
the plan editor from saving a day with an empty exercise. Only the first was
made. The second would stop new plans being saved that way, but it does
nothing for the ones already on phones and on the server, and a reader has to
cope with what is stored, not with what the current editor would allow. So the
load now gives an exercise with no templates one set
(`active_workout_view.dart:229`), built exactly as `_addSet` (`:860`) builds
one: a `WorkoutSetTemplateData` with a negative id, which marks it as
ephemeral and keeps it out of the template table. Logging it writes a logged
set like any other, so the session's history is real; the plan's own day
still has no sets until the user adds some in the editor.

**Why nothing caught it.** `List.operator[]` takes any `int`, and an empty
list is a perfectly typed list. Every test of the active workout builds its
workout with sets, because that is what a workout looks like to the person
writing the test. The state that crashed was one the editor could produce and
no test produced.

No test was added; the fix is the one line a reader can check by eye.

## 2. #248: Back on the active workout

The report: with the keyboard open over the reps field, the tester pressed
Back to close the keyboard. The app left the workout instead. The weight was
kept, the reps were lost, and reopening the workout put them on "Exercise 2 of
3" instead of 1. The report says it did not reproduce every time. Reading the
code found three separate faults, and none of them is the lost reps.

### 2a. A check that compared a value with itself

The active workout remembers where the user was (exercise and set index) in
`SharedPreferences`, beside a marker naming the session: the scheduled
workout's id and date. On load it resumes the saved position only if the
marker names this session (`active_workout_view.dart:348`), so a position left
by one session never lands on another.

`initState` (`:75`) starts two things without awaiting either:
`_loadWorkoutData()`, which reads the database first and the preferences
afterwards, and `_saveInProgressWorkout()`, which writes the marker. The
marker write always finished first, because the load had database reads to
wait for. So by the time the load asked "does the marker name this session?",
the marker had just been written by this session, and the answer was always
yes. The guard compared the screen's own write with itself. A position left by
another session (one left with Back, or one discarded from the Gym tab, which
keeps the position keys) was applied to whatever session opened next. That is
"Exercise 2 of 3".

The fix moves the check to the one place that can still see the old marker:
the write. `_saveInProgressWorkout` (`:95`) now drops the two position keys
when the marker it is about to replace names a different session, and only
then writes the new marker. Whatever order the load and the save run in, a
position that belongs to another session is gone before anyone can read it.

The alternative was to make the order right: await the load, then write the
marker. It would work today, and it would break the first time someone moved
the marker write back up for a reason of their own, silently, because the
check would still compile and still pass every test that opens one session.
A fix that holds for any order is cheaper than a comment asking people to keep
one.

### 2b. Back with the keyboard up

On Android the keyboard normally consumes Back. When the Back reached the app
anyway (some keyboards and gesture navigation let it through), the
`PopScope`'s handler saved and left. It now checks
`MediaQuery.viewInsetsOf(context).bottom > 0` first and, while the keyboard
is up, only hides it (`SystemChannels.textInput` `TextInput.hide`) and stays
(`:1103`). The field keeps its focus and its text.

### 2c. An async handler runs twice

The Back handler awaits a save before it pops. A second Back during that save
runs the handler again, and both runs then pop: the first pops the workout,
the second pops the Gym list under it. The pop is now made only while the
workout is still the current route (`ModalRoute.isCurrentOf`, `:1114`). Any
handler that awaits before it navigates is re-entrant in this way; `PopScope`
does not queue the second Back behind the first.

### 2d. The lost reps

Not proven. The weight survived because it had been saved when focus moved to
the reps field; the reps were in the focused field when the screen left. The
leave already saves with `flushIme: true`. The likeliest cause is a race
between the keyboard committing its composing text and the route going away,
which 2b now avoids in the reported case (Back with the keyboard up no longer
leaves). It was not reproduced, so nothing else was changed for it.

**Why nothing caught them.** The position check was a correct `if` reading a
value that, by the time it ran, could only ever be one thing. Types can't
express "this was written by someone else". The double Back and the keyboard
Back are both sequences of events, and the existing tests pressed Back once,
with no keyboard.

**Tests.** `test/gym/leaving_workout_test.dart`: Back with the keyboard up
closes it and stays; two Backs during one save leave only the workout and log
the typed set once; a workout opens at its own saved position and never at
another session's.

## 3. #249 and #255: navigation the router never heard of

Three reports turned out to be one fault. Pressing Back in the profile setup
landed on the login screen, still signed in, and the setup started again
empty (#249). Every tab root (Dashboard, Food, Gym, Settings) had a back arrow
in its app bar (#255). And, found while fixing those, signing out and then
opening any pushed screen built a second copy of the app underneath it.

The app's routes belong to go_router (`lib/core/app_router.dart`). The page at
`/` is built by the router: `PostAuthHome` when signed in, the welcome screen
(on the web, the login screen) when not. Signing in and out, though, still
navigated the old way, with `Navigator` calls that go_router doesn't see:

| Moment | Call | What it left |
| --- | --- | --- |
| Sign-in (login, register) | `pushReplacement(PostAuthHome)` | The router's `/` page, still the welcome screen, under the app. Back from setup popped to it; every tab root could pop, so `AppBar` drew a back arrow. |
| Sign-out (Settings, user settings, consent gate, session expiry, password reset) | `pushAndRemoveUntil(LoginScreen, (_) => false)` | No `/` page at all. go_router still believed it was at `/`, so the next `context.push` rebuilt its page list, including `/`, now signed in: a second `HomeScreen` under the pushed screen. |
| Profile setup done | `pushReplacement(onDone)` | The gate's own `/` page replaced by an anonymous route, the same fault as sign-out. |

Both directions want the same thing: drop whatever was pushed on top, and
build `/` again for whoever is now signed in. That is
`AppRouter.showRoot({signIn})` (`app_router.dart:60`). It pops to the first
route, then calls `go('/')`. One detail is not obvious from the call:
go_router treats `go` to the location it is already at as no change and does
not run the builder again, so `showRoot` passes a new `extra` each time (a
counter, `_rootBuilds`, `:47`). On a phone, `signIn: true` then pushes the
login screen over the freshly built welcome screen, which is what sign-out
has always shown. On the web `/` is the login screen already.

Every sign-in and sign-out now goes through it: login (`login_screen.dart:100`),
register, Settings' sign-out and account deletion, the user settings screen,
the consent gate's sign-out, the password-reset screen's "back to sign in",
and the session-expiry listener in `main.dart` (`:264`), which now awaits
`logout()` before it calls `showRoot`, because the `/` builder asks who is
signed in.

Profile setup no longer navigates at all. `ProfileSetupScreen.onDone` is a
`VoidCallback`, and the gate answers it by setting `_needsSetup = false` and
building the app in its own place (`main.dart:834`). A screen that a gate
shows hands control back to the gate; it doesn't decide where the user goes
next, because that decision lives in `PostAuthHome` and nowhere else.

**A fix that was made and replaced.** The first fix for #249, made in
parallel, changed sign-in from `pushReplacement` to `pushAndRemoveUntil(…,
(_) => false)`. It cleared the welcome screen and the back arrows, and it
would have brought the sign-out bug to sign-in: removing every route removes
the router's `/` page too. Both fixes were merged and the router call won. It
is a good example of why the second one was needed: the first passed every
check its author could think of.

**What the user sees differently.** On a phone, Back from the login screen
after signing out now goes to the welcome screen (before, the login screen was
the only route and Back closed the app). Back inside the profile setup steps
back a page and only leaves from the first one (`canPop: _currentPage == 0`,
`profile_setup_screen.dart:367`). Back on a sign-up form with anything typed
asks "Leave sign-up?" first (`register_screen.dart:58`, `:558`), so five typed
fields are not lost to one press meant for the keyboard.

**Why nothing caught it.** Both `Navigator.pushReplacement` and go_router's
pages work, and they work together right up to the point where one of them
removes something the other one owns. Nothing in either API says "this page is
the router's". The navigator stack is runtime state, and no test drove a
sign-in through the real router and then pressed Back.

**Tests.** `test/core/show_root_test.dart` signs in through a pushed screen
and expects the app to be the only route (no back button, the welcome screen
gone), then pushes a route and comes back and expects one home, not two.
Sign-out is not tested separately; it is the same call.

## 4. #250: setup asked again what sign-up had already asked

Sign-up asks for a first name and a date of birth. The profile setup that
follows asked for a name and an age, both empty. It also started with Sex set
to Male, and its goal stayed on Maintenance whatever the two weights said.

The setup now starts from the account (`ProfileSetupGate` passes the signed-in
account's `firstName` and `dateOfBirth` in, `main.dart`). The age is worked out
by `ageOn` (`minimum_age.dart:12`), the calendar-date arithmetic that
`meetsMinimumAge` already used, now shared rather than written twice, and it
is filled in only when it falls inside the settings' own age range, so an old
account with a placeholder birth date offers nothing.

Sex is `Sex?` and starts null (`profile_setup_screen.dart:69`); Next on the
first page refuses without it ("Please select your sex"). It isn't a cosmetic
default: the calorie formula adds 5 kcal for male and subtracts 161 for
female, so a click-through user got an estimate 166 kcal a day off. This is the
rule from `docs/weight-goal-defaults.md` again: a value nobody supplied is
null, never a plausible answer.

The goal type follows the weights until the user picks one (`_followWeights`,
`:106`): a goal weight below the current one is weight loss, above it muscle
gain, equal or missing maintenance. Once the user touches the goal control,
`_goalTypeChosen` stops it following, so a deliberate "maintain at a lower
weight" is never overwritten.

The dashboard's greeting and avatar read only the setup's saved name, so a
user who skipped the setup was greeted with no name and drawn as "?" (#255).
They now fall back to the account's first name (`_displayName`,
`dashboard_screen.dart:524`).

Not changed: the setup's starting weight is recorded as a weigh-in dated today
(#255 reported "two entries on one date" after adding a second weight). That
is intended: the setup's weight *is* a measurement, and the chart is correct to
show it.

**Tests.** `setup starts from what sign-up asked, and guesses no sex` in
`test/onboarding/profile_setup_gate_test.dart`.

## 5. #246: a supported locale that was still the wrong one

On a British phone the date-of-birth picker started weeks on Sunday, its
header read "Sat, Jan 1", its typed input showed the hint `1/1/2000`, and it
refused `14/03/1957` as an invalid format while accepting `03/14/1957`.

`MaterialApp.supportedLocales` lists `en` and `de`: languages, because the app
has one English and one German translation. Flutter's default resolution
matches the device's locale against that list and returns *the supported
entry*. An en-GB phone matched `Locale('en')` and the app ran as plain `en`.
Material's own localisations, which draw the date picker, have a British
English (`en_GB`), but plain `en` is American. Nothing failed, because `en` is
supported. It just isn't what the phone asked for.

`resolveAppLocale` (`locale_provider.dart:18`, wired in as
`localeListResolutionCallback` at `main.dart:652`) keeps the language decision
as it was (the first preferred locale whose language the app has, else the
first supported) and adds the device's region for that language, read from
the device's own locale list. Reading the region from the device rather than
from the preferred list matters for one case: a language picked in Settings is
stored as a bare code (`en`), and the user who picks English on a phone set
to German and British English still gets `en_GB`.

The alternative was to list regions in `supportedLocales` (`en_GB`, `en_AU`,
`de_AT`, `de_CH`, …). It would need a list of every region anyone might use,
and any region not on it falls back to the bare language: the same bug,
moved.

**Side effects to know about.** `DisplayFormat` takes its locale from
`Localizations.localeOf`, so it now formats with the region too. Its English
dates are spelled out day-first by hand and don't change. Its numbers follow
the region: a Swiss German phone (`de_CH`) now shows a decimal point and an
apostrophe between thousands, as Swiss German writes them, and an Austrian one
groups thousands with a space. The amount fields accept either separator
(`FoodItemLimits.parseAmount`), so nothing typed is refused. A region that
Material has no translation for (English set to Germany, say) still gets the
language's default, which for English is American; and on a US phone the
picker is American while the app's own dates stay day-first. Both are left as
they are.

The plan's start date was a hand-written `DateFormat('EEEE, MMMM d, yyyy')`,
which prints English month order in every language (#247: "Thursday, December
17, 2026" on a German phone). It now goes through `DisplayFormat.fullDate`
(`create_view.dart:971`).

**Why nothing caught it.** The widget tests pump `MaterialApp` with
`locale: Locale('en')`, which is exactly the plain locale that was wrong. A
test can only see a regional difference if it sets a regional device locale.

**Tests.** `test/core/app_locale_test.dart`: an en-GB device parses
`14/03/1957` and starts weeks on Monday; English chosen in Settings on a
device that also lists en-GB keeps the British reading.

## 6. #251: three readers, three ways to round

Four testers saw a food's macros change between the search list and the food
detail: porridge read "P 2 g" in the list and "3 g" on the detail and in the
diary. Three places showed the same per-100 g values, each with its own rule:

| Where | Rule | 2.6 g protein |
| --- | --- | --- |
| Search list (`_macroSubtitle`) | `toInt()`: cut | 2 g |
| Food detail | `NumberFormat('#,##0.#')`: one decimal under 10 g, whole above | 2,6 g |
| Diary (stored by `_addToLog`) | `.round()` | 3 g |

The search result's calories were cut with `toInt()` too, when the result was
turned into a food item.

All three now round, and the list and the detail both go through
`DisplayFormat` (`macroLine`, `grams`, `kcal`). The list passes the raw values
and lets `DisplayFormat` round them (`food_add_screen.dart:541`); the calories
are `.round()`ed where the food item is built.

That made the numbers agree, but the list still said something the detail
didn't: the list's values are per 100 g, and the detail opens on the
product's own serving when it has one. One tester's "101 kcal" in the list
became "539 kcal" logged, which is a different amount, not a different
rounding. So each list row now says what amount it is for: "Per 100 g: 71 kcal
· P 3 g · C 14 g · F 1 g" (`macrosPerAmount`), and a recent food says the
amount it was last logged at ("Per 150 g: …", from its `gramm`, where 0 means
per 100 g as it does to every reader).

**A rule changed.** The detail's one decimal under 10 g was deliberate
(`docs/food-details-ui.md` §4): it showed "2,6 g" so a German user saw the
comma they typed. But `_addToLog` stores whole grams, so the detail promised a
value the diary then showed as "3 g". The detail now prints whole numbers like
the diary (`food_detail_view.dart:342`), and §4 of that document says so. A
screen that previews what will be saved shows what will be saved.

**Not fixed.** Applying a meal template still truncates
(`nutrition_repository.dart:341`, `applyTemplateToMeal`: `toInt()` on every
macro and the quantity). It is a fourth reader with a fourth rule, and a
template's values are usually whole numbers already, so it was left for a
separate change.

**Why nothing caught it.** `toInt()` and `round()` have the same type. A
widget test that asks whether "2 g" is on screen passes for whichever rule the
screen happens to use. The fault is only visible when two screens are read
side by side, which is what the testers did and what the new test does.

**Tests.** `test/food/food_search_macros_test.dart`, `the list and the detail
round a food the same way`: a porridge with 2.6 g protein reads "Per 100 g: 71
kcal · P 3 g · C 14 g · F 1 g" in the list and "3 g" on the detail.

## 7. #252: errors that outlived their cause

The custom-food dialog validated its form only when Save was pressed. An
error drawn then ("Please enter calories") stayed under the field until the
next Save, however long ago the field had been corrected. The tester also
found that the dialog jumped up when the keyboard opened, so the next tap,
already on its way, hit a different field: calories and protein stayed empty
and "120" ended up in Carbs.

The form now validates each field when it is left
(`AutovalidateMode.onUnfocus`, `food_add_screen.dart:760`), and each field
re-validates as it is typed into once it shows an error
(`onUserInteractionIfError`, `:938`). The rejected option was
`onUserInteraction`, which validates on every keystroke from the first: typing
"6,5" would flash "Please enter a valid number" at "6,". That is the fault
`docs/food-details-ui.md` §5b already removed from the food detail, and
`CLAUDE.md` asks for validation on blur.

A centred dialog moves up by half the keyboard's height when the keyboard
opens. The dialog is now aligned to the top (`alignment:
Alignment.topCenter`, `:738`): the keyboard moves only its bottom edge, and
the form scrolls inside it.

**Tests.** `a custom-food error clears once the value is valid`, in the same
file as §6.

## 8. #244: a chart sized for one text size

At 200 % text the weight chart's y labels wrapped digit by digit and stacked
on top of each other, and its dates were cut off at the bottom and right edge.

The axes had fixed reserved sizes, 40 px on the left and 30 px at the bottom,
chosen at 100 % text, and the y axis always drew five labels, at `(max − min)
/ 4` intervals, however tall the chart was. At 200 % text a label is twice as
wide and twice as tall, so it wrapped in its 40 px and five of them didn't fit
in 180 px.

The chart now measures its labels as the user's text size will draw them (a
`TextPainter` with the context's `TextScaler`, `weight_chart.dart:37`) inside
a `LayoutBuilder` (`:51`), and sizes everything from that:

- the left and bottom reserved sizes are the widest value label and the label
  height, plus a gap;
- the number of y ticks is as many as fit at twice a label's height each,
  between one and four (`:57`), at round values from `ChartScale.nice` (`:61`),
  the same scale the Progress charts use, so the line is plotted in tick units
  and the tooltip reads the record, as `docs/progress-charts.md` requires;
- dates are drawn every n-th point, as many as fit side by side;
- an empty right axis half a date wide (`:80`) keeps the last date, centred on
  the last dot, inside the card.

**Fixed in a follow-up.** The Progress screen's charts had the same fixed
reserved sizes. They weren't in the report; a follow-up sized their axes the
same way, and `docs/progress-charts.md` §8 records it, with the rest of that
screen that still overflows at 200 % text.

**Why nothing caught it.** A fixed `reservedSize` is a number, and every
number type-checks. fl_chart doesn't report a label that doesn't fit; it lays
it out in the space it was given. There is no test: whether labels overlap is
checked by looking (`docs/testing-guidelines.md`), here at 100 % and 200 %
text.

## 9. #243 and #245: larger text sizes

The testers ran at 115 %, 130 % and 200 % text. Flutter honours the system
text size everywhere except where a widget caps it, and a layout that fits at
100 % is not evidence that it fits at 130 %. Debug builds show an overflow as
yellow-and-black stripes; a release build clips it silently.

**The Delete Account dialog** (#243) overflowed by 132 px at 130 % and 200 % text, and
its buttons sat over the password field so the field couldn't be tapped. This
is the GDPR deletion path. The `AlertDialog` is now `scrollable: true`
(`settings_screen.dart:190`). Its buttons also pop with the dialog's own
context; they used the settings screen's, which closed the dialog only because
the dialog happened to be the top route of the same navigator.

**The bottom bar.** `NavigationBar` caps its labels at 130 % text
(`_kMaxLabelTextScaleFactor` in Flutter's `navigation_bar.dart`), so 130 % is
the largest a label is ever drawn, and with five tabs on a 360 dp phone each
destination is 72 dp wide. "Dashboard" needs 80 dp at 130 % and broke into
"Dashboa / rd"; German's "Fortschritt" didn't fit either. The bar now uses its
own short labels, `navDashboardShort` ("Home" / "Start") and
`navProgressShort` ("Progress" / "Verlauf"), as `navGymShort` already did for
"Fitnessstudio" (`docs/text-wrap-check.md` §1). The screens keep their full
titles. The rule this leaves: **a bottom-bar label must fit 72 dp at 130 %
text**, in both languages. `docs/text-wrap-check.md` checks at 360 px and 100 %;
for the bottom bar that isn't the worst case.

**The other fixes**, each the smallest that fits:

| Where | Fault | Fix |
| --- | --- | --- |
| Settings, Language | A trailing dropdown takes its widest item's width first, leaving "Lang / uage" the rest | The dropdown sits under its title, full width (`settings_screen.dart:1076`) |
| Welcome | "Sign in" broke with "in" alone; feature labels overflowed their rows | A no-break space in `onboardingAlreadyHaveAccount`; labels `Flexible`. The page already scrolled; the tester's "cannot be scrolled" was not reproduced |
| Login and Register | The rows linking to the other screen (question plus button) overflowed by 37 px at 200 % | `Wrap` instead of `Row` (`login_screen.dart:249`, `register_screen.dart:523`) |
| Sign-up | First and last name side by side read "First Na…" | One field per row |
| Setup summary | "Estimated daily calorie target" overflowed by 56 px | The label is `Flexible` beside its icon |
| Workout summary | "Wiederholun / gen" in a narrow column; "!" alone on a line; the table outline cut off; dark text on orange | `repsShort` ("Wdh."); "Training beendet!"; one outline around header and rows; 16 px dialog margins; white on `ForgeColors.forgeOrangeFill` |
| Active workout | "Set" over "1" in a circle read as a wrapped label | A one-line pill, `setNumber` ("Set 1") on `forgeOrangeFill` (`active_workout_view.dart:1617`) |
| Plan length chips | Wrapped lines closer together than the chips | `runSpacing: 8` |

The workout summary's header deserves a word. It was filled with
`primaryContainer`, which neither of the app's colour schemes sets, so it is
raw Forge Orange in both themes, and its text took the theme's default (dark)
colour. White on `forgeOrangeFill` is the pairing
`docs/trainee-screens-audit-2026-10.md` fixed for every orange surface; this
one had been missed because it isn't a button.

**Left for a follow-up**, as the agent that made these fixes reported them:
the Trainer Console's bottom-bar labels at 130 % text; "ForgeFor / m" on the
login screen at 200 %; "Passwort bes…" and "Für Kunden" on sign-up at 200 %;
the workout summary's title at 200 %. They were fixed in the follow-up below.

**Why nothing caught them.** A wrapped or clipped label is a valid layout.
Flutter reports an overflow only in a debug build, and only on the screen in
front of someone. The tests run at a text scale of 1.0.

### 9a. The follow-up

Each screen was pumped at 360 × 740 dp, in English and German, with the app's
own fonts loaded (the test font, Ahem, has square glyphs and measures nothing
real), at 200 % text, and the bottom bars at 130 %. A wrapped word raises no
error, so every laid-out paragraph was re-measured to find a line that starts
inside a word, and every screen was looked at.

**The console's bottom bar.** The console already had short labels for its
bar; two of them didn't fit. A label gets about 70 dp of its 72, and the
selected one is bold: "Workouts" needs 72 and read "Workout / s", German
"Rückblick" needs 71 bold and read "Rückblic / k". They are now "Plans" (41,
matching German "Pläne") and "Verlauf" (54) — `consoleNavBuilderShort`,
`consoleNavSessionReviewShort`. The sidebar and the screen titles keep
"Workout Builder" and "Trainingsrückblick". `_BottomNav`
(`trainer_console_shell.dart:387`) now states the 72 dp rule. "Rückblick" was
about a dp over, which is the warning: a label within a few dp of its slot is
one font update from breaking.

**"ForgeFor / m".** At 200 % the login screen's heading is 324 dp wide and the
form 304. A brand word can't be reworded and mustn't break, and the form's
padding is the same on every auth screen, so the heading alone is in a
`FittedBox(fit: BoxFit.scaleDown)` (`login_screen.dart:129`). It is drawn at
the user's size whenever it fits, and at 200 % about 6 % smaller. This is the
one place a font gets smaller to fit, and only because the text is a name,
not a label: the rule for labels stands.

**"Passwort bes…".** `labelText` is drawn with an ellipsis, and at 200 % a
label beside the eye icon has about 240 dp. The shared field decoration
(`onboarding_screen.dart:30`) now passes the label as a `Text`, which wraps at
a space while it rests in the field and, floated onto the border at 75 %,
fits on one line. English "Confirm Password" had been cut the same way.

**"Für Kunden".** A segmented button splits its width in two; at 200 % each
label had about 100 dp and both wrapped, in both languages. The register
screen measures the two labels at the user's text size and stacks the
segments (`direction: Axis.vertical`) when either is wider than its half
(`register_screen.dart:439`), as the weight chart sizes its axes. At 100 %
they stay side by side (seen), and at 130 % by measurement.

**The workout summary.** Its title had 196 dp beside the check icon and the
close button, and "Complete!" needs 236 at 200 %: it read "Workou / t Compl /
ete!". The close button is gone (`active_workout_view.dart:2897`); Done,
pinned under the list, did the same thing. The sets table on the same dialog
broke too: "Satz" in a 50 dp column and "Gewicht" in an equal half of the
rest. The set column is 56 dp and Weight takes three fifths of the rest
(`active_workout_view.dart:3039`).

**Not fixed.** On sign-up in German at 200 %, the health-consent checkbox's
"Ernährungstagebuch," is wider than its line and breaks inside the word. That
text is consent wording: changing it means a new `healthConsentVersion` here
and in `ConsentVersions.cs` together (`consent_versions.dart`,
`docs/legal-compliance-eu-de.md` §7), which is not a layout fix. It should go
with the next change to that wording ("Ernährungs-Tagebuch" gives the line a
place to break). The completed workout's read-only overview, which the summary opens
over, also breaks "Wiederholungen" and "Satz" at 200 %; the same check saw
it, but it is a different view and was left for its own fix.

## 10. #247 and #255: words that didn't match

"Sets Configuration" on the plan editor's exercise card was a string literal
in the widget, so a German screen showed it in English. It is `setsLabel`
("Sätze") now (`create_view.dart`). The plan start date is §5.

Two screens were titled differently from the tabs that open them: the tab
"Training" opened a screen titled "Fitnessstudio", and the tab "Profil" one
titled "Einstellungen". The titles now use the tab's own word: `navGymShort`
(`scheduled_workouts_view.dart:166`) and `profile`
(`settings_screen.dart:547`, `:561`). The other direction, giving the tab the
title's word, was not open: "Fitnessstudio" doesn't fit a 72 dp tab, which is
why `navGymShort` exists. This reverses a decision recorded in
`docs/trainee-screens-audit-2026-10.md` ("Fitnessstudio is the Gym screen's
title and stays") and in `docs/text-wrap-check.md` §4; both now say so.

## 11. #253: confirmations

Of the three missing confirmations reported, two were there already: adding a
food shows "… added successfully" (`food_detail_view.dart:805`) and saving the
goal weight shows `weightGoalsSaved`. Both are SnackBars on the screen the user
returns to, and they are easy to miss while the list is settling. They were not
changed.

Deleting the account was really silent: the app went straight to the login
screen. It now shows "Your account has been deleted." (`accountDeleted`,
`settings_screen.dart:245`). The messenger is captured before `showRoot`
replaces the screen, so the message outlives the screen that sent it.

The report's fourth item, that a set is logged only through "Add set" and
"Next set", is a design question about the active workout and was not
changed.

## 12. #255: the smaller items

| Item | Cause | Fix |
| --- | --- | --- |
| E-mail banner narrower than the cards, its X outside it | The close button was a sibling of `ConsoleBanner` in a `Row` | `ConsoleBanner.onDismiss` puts a 44 dp close button inside the banner (`licence_banner.dart:75`) |
| Weight chip: red rising arrow, "0.0 kg", when nothing changed | A difference of 0.02 kg is "up" | A change that shows as 0.0 kg is neutral, with `trending_flat` (`weight_progress_card.dart:101`); "Starting" and "Goal" carry "kg" |
| Start-date tile: an empty orange square | `primary` icon on `primaryContainer`, which the schemes leave equal to `primary` | `onPrimaryContainer` (`create_view.dart:951`) |
| The plan wizard's Save green, Next raw orange | Colours set on the button | The theme's filled button for both |
| The "+" covers the last search row's figures | No room under the list | 88 px of padding after the results (`food_add_screen.dart:1109`) |
| "Light Mode" switch looked off in light mode | The title changed with the state, so "Light Mode: off" read as a contradiction | Always titled "Dark mode" (`settings_screen.dart:1062`); `lightMode` is now unused |

## 13. What these have in common

| § | Looked like | Was | Why nothing flagged it |
| --- | --- | --- | --- |
| 1 | A crash | An index into a list nobody thought could be empty | Every test built a workout with sets |
| 2 | Back misbehaving | A guard reading a value this screen had just written; an async handler run twice | A check of a value against itself compiles and passes |
| 3 | Lost answers, stray back arrows | Two navigation systems, one removing the other's pages | Both APIs accept the calls; the stack is runtime state |
| 4 | Asked twice; Male by default | Data the account already had; a guessed answer | A non-null default is always valid |
| 5 | American dates | A supported locale that wasn't the device's | Tests set `Locale('en')`, the wrong locale itself |
| 6 | Macros that changed | Three rounding rules for one number | Each screen alone shows a number |
| 7 | Stale errors; a jumping dialog | Validation only on Save; a centred dialog | Validation passes on Save, which is what tests press |
| 8, 9 | Overflows | Sizes chosen at 100 % text | Tests run at 1.0; release builds clip silently |

Two lessons outlive the instances.

**A check is only as good as what it can still see.** The active workout's
"same session?" guard (§2a) and go_router's idea of where it was (§3) both
looked at state that something else had already overwritten. In both, the fix
moved the decision to the moment the old state was still there (the marker
write; a single `showRoot` that the router performs itself), rather than
trying to keep the order of events right.

**One number, one rule, one place.** The rounding (§6), the date format
(§5), the tab and title words (§10) and the orange fill (§9) were each correct
somewhere and different somewhere else. `DisplayFormat`, `navGymShort` and
`forgeOrangeFill` already existed. The faults were the readers that didn't
use them.

And one habit: the testers found these by using the app at the settings real
people use, a British phone, 130 % text, a keyboard open over the field. A
widget test at 800 dp, `Locale('en')` and text scale 1.0 is a test of one
phone that nobody owns.

## 14. #254: accessibility labels and tap targets

The testers' accessibility check flagged two kinds of thing on every device:
text fields with no accessible name, and tap targets under 48 dp. The two
halves turned out very differently.

**Names: mostly a false alarm, with a few real ones under it.** In Flutter a
`TextField` takes its accessible name from `decoration.labelText` (or
`label`). A `hintText` is announced, but it is not the name, and it disappears
once the field holds text. Almost every field the report listed already had a
`labelText`: the login and sign-up fields through the shared
`onboardingFieldDecoration`, About You and Your Goals, the Delete Account
password, the food search, custom-food and template fields, and the set
weight and reps, which merge with their visible heading. The checker most
likely reads a native Android field's text and content description, which a
Flutter field doesn't have, so it flags every one. That is a guess, and the
issue itself asked for TalkBack to confirm before fixing; nobody has done
that yet.

The fields that really were named only by a hint were the exercise search
(now labelled with `searchExercises`, which replaces `searchExercisesHint`,
used only there) and the workout-name and workout-notes dialogs. RPE and the
exercise note now merge with their visible heading, as weight and reps
already did. Icon buttons with no tooltip have no name either: the password
show/hide toggles on reset password and user settings, the barcode torch
(`torchOn`/`torchOff`), the exercise picker's back and close, the exercise
sheet's close and the search's clear button (`clearSearch`) now have one.

**Tap targets: real, and each one a local override of a correct theme.** The
theme already gives icon buttons a 44 px minimum. Each small target was a
call site that stepped out of it:

| Target | Was | Why it was small | Now |
| --- | --- | --- | --- |
| forgeform.de link (Settings, Welcome) | 81 × 19 | A `GestureDetector` around `Text`: no minimum and no button role | `TextButton`, which takes the theme's minimum and is announced as a button |
| "Add Rest Day" / "Add Workout" | 36 px high | The speed-dial label's 8 px padding was its whole height | 48 px minimum; the icon square beside it is excluded from semantics, so a screen reader hears one named button |
| Delete icons on plan days, exercises, sets | 40 px | `visualDensity: VisualDensity.compact` on each button overrode the theme | The three overrides removed |
| Calendar day cells | ≈ 45.7 dp on a 360 dp phone | The 4 px grid gap sat between cells, outside the tap area | The gap moved inside each cell, so the whole ≈ 49 dp slot takes the tap; it looks the same |

The "Set 1" marker the report also named became a plain pill with no tap
action in §9, so the rule no longer applies to it.

**The lesson** is the one `docs/test-phone-findings-2026-10.md` already drew
for compact density, now with more cases. A theme-wide minimum only protects
the call sites that don't override it. A `visualDensity`, a zero padding or a
`GestureDetector` used in place of a button quietly opts out, and nothing
reports it: the compiler takes all three, and tap targets are checked by
looking, not by tests (`docs/testing-guidelines.md`). When a target is small,
look first for the line that opted out of the theme, before adding a size of
your own.

Not done: a few fields named only by a hint that the report didn't list (the
dashboard weight card, the check-in note and the chat composer).
