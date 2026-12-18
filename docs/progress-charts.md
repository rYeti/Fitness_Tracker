# Progress charts: why they printed `0.3333333333333333`, and how two axes share a grid

The Progress screen (`fittnes_tracker/lib/feature/progress/presentation/view/progress_dashboard_view.dart`)
draws three line charts: one per exercise on the Gym tab (reps and weight), plus
the calorie trend and the weight & calorie correlation on the Nutrition tab.
On a test phone, the tooltips read `0.3333333333333333`, `6.882352941176471` and
`97.20664451827243`. A calorie axis was labelled `99 kcal, 98 kcal, 97 kcal`, a
kg axis ran `85.0 / 47.5 / 10.0` with its top label cut to `00.0 kg`, two dates
printed over each other as `27/912/10`, and lines dipped below their own lowest
point.

This document explains what was wrong, why nothing reported it, and the rule
the fix leaves behind. Line references are to the commit that introduced this
document.

---

## 1. One coordinate, two meanings

Two of the charts show two series with unrelated units on one plot: reps beside
kg, and kg beside kcal. fl_chart has one y-axis per chart. The left and right
titles are only labels drawn beside it. So the old code rescaled the second
series onto the first one's range. For an exercise card that was:

```
plotted y = minReps + (weight - minWeight) * (maxReps - minReps) / (maxWeight - minWeight)
```

A 12.5 kg set on a card whose reps run 0–12 and loads 10–100 kg was drawn at
`0 + 2.5 * 12 / 90 = 0.333…`. That is the right *place* on screen, so the line
looked correct. But from then on, the plotted y meant something different on
each line. On the reps line it was reps. On the weight line it was "reps-axis
units", a number that means nothing to anyone.

Everything that reads the plotted y without knowing this prints nonsense:

| Reader | What it did | What the user saw |
|---|---|---|
| fl_chart's default tooltip (there was no `lineTouchData`) | `spot.y.toString()` | `0.3333333333333333`, and `5.0` for a whole number of reps |
| Correlation chart, right axis | `fmt.kcal(value)`, where `value` is a **kg** tick | `99 kcal` beside 99 kg |
| Exercise card, right axis | mapped the tick back to kg correctly, but the ticks were the reps axis's, placed by fl_chart, plus its min and max | `85.0 / 47.5 / 10.0 kg`, and a `100.0 kg` too wide for its 46 px |

The card's right axis is the subtle one. Its mapping back was correct, but it
could only label the positions where fl_chart had put the *reps* ticks, and those
are uneven in kg. A correct conversion can't help if the grid was never designed
in kg.

## 2. Why nothing said anything

Every one of those values is a valid `double`. `toString()` on a double never
fails, and `kcal(98.0)` is a perfectly good call. The widget tree builds and
no test fails: the only tests near this screen check the date arithmetic in
`progress_ranges.dart`, and nothing checks what a chart *prints*. Until then,
the only check was someone holding the phone.

The overlapping dates and the curve overshoot are the same kind of failure, a
library default that is reasonable on its own:

- **No bottom-axis `interval`.** fl_chart chose one and then also labelled the
  last point wherever the data ended. When that point was one slot after a
  regular label, the two printed over each other (`27/912/10`).
- **`isCurved: true` without `preventCurveOverShooting`.** A Bézier through a
  sharp drop swings past the point it is drawn through, so a line ran below
  its lowest dot, in places below the axis.
- **No `fitInsideVertically`.** A tooltip on a high point was cut off at the
  top of the chart.

## 3. The fix: plot in tick units

A dual-axis chart is readable when both axes have round labels **on the same
grid lines**. `ChartScale` (`lib/feature/progress/domain/chart_scale.dart`)
builds that for one axis: given a series' low and high, it returns a round
`min` and `step` that cover it in exactly four steps (1, 2, 2.5 or 5 × 10ⁿ).

```
reps 0–12      → 0, 3, 6, 9, 12          (integer: any whole step up to 10)
kg 96.2–99.2   → 96, 97, 98, 99, 100
kcal 1800–3440 → 1500, 2000, 2500, 3000, 3500
kg 10–100      → 0, 25, 50, 75, 100
```

Each chart takes one scale per axis, and both scales have four steps. Every
series is then plotted in **tick units**, `(value − min) / step`, so the chart's
own y runs from 0 to 4. Both side axes label every whole y, the left from its
scale and the right from its own (`_tickTitles`). The grid lines fall on
0, 1, 2, 3, 4, which is a round value on *both* sides, because that is how the
two scales were chosen.

```
          left scale        chart y        right scale
             12   ─────────────  4  ─────────────  50 kg
              9   ─────────────  3  ─────────────  40 kg
              6   ─────────────  2  ─────────────  30 kg
              3   ─────────────  1  ─────────────  20 kg
              0   ─────────────  0  ─────────────  10 kg
```

The two alternatives would each have cost something:

- **Keep rescaling one series onto the other's axis, and map back for every
  label.** This is what the code did, and it is how the right axis ended up
  labelling another axis's ticks. Two scales with the same number of steps
  removes that problem.
- **Split each pair into two charts, or one metric with a toggle.** This was
  offered and declined: the owner wanted to keep reading reps against load, and
  weight against intake, on one chart.

A scale has a few edges that the tests in `test/progress/chart_scale_test.dart`
pin:

- A flat series (every session at 8 reps) gets a band around its value, so the
  step is never zero.
- A bodyweight exercise (every load 0 kg) still gets an axis that starts at 0.
- A step is never finer than 0.1, the most a one-decimal `DisplayFormat`
  label can show.
- 0.25 is not a step either: it would be printed as "0,3".
- `tick(i)` rounds away float noise, so `0.1 × 10` prints as "1" and not
  "1,0000000000000002".

## 4. Tooltips read the record, never the y

`_tooltip` builds the same `LineTouchData` for all three charts. Its `value`
callback is handed a `LineBarSpot` and returns text. Every caller reads the
**record at `spot.x`** (the session, the day, the correlation point) and
formats that record's own value with `DisplayFormat`: `fmt.kg(session.maxWeight)`,
`l10n.repsCount(session.reps)`, `fmt.kcal(c.calories)`. None of them uses
`spot.y`. The tooltip opens with the date. It fits inside the chart, and it has a
border, because the light theme's `surfaceContainerHighest` is the same white as
the card it sits on.

`_dateTitles` labels every `⌈n / 4⌉`-th point and nothing else, so at most five
dates fit at 360 dp. Every chart pads its x range by half a slot
(`minX: -0.5, maxX: n - 0.5`), so the first and last dots no longer sit on the
side axes' labels, which is where `54.0 kg` had been printed underneath a dot.
Every curved line sets `preventCurveOverShooting`.

## 5. The lesson

**Once a chart rescales a series, the plotted coordinate is not the value.**
Anything that *prints* (a tooltip, an axis label, a screen-reader summary)
reads the source record, or the scale it was drawn with, and never the
coordinate. Library defaults read the coordinate, so every default that prints
needs replacing on a rescaled chart, not just the one somebody noticed.

The broader pattern is the one in `docs/food-details-ui.md` and
`docs/test-phone-findings-2026-10.md`: a value that is valid to the type
system but meaningless to a reader shows up only on a real screen. When a
change touches what a chart shows, render it (a widget test that pumps
`ProgressScreen` over an in-memory `AppDatabase`, seeded through
`importFitNotesCsv`, can write a golden image to look at) at 360 dp, in both
themes, in German.

## 6. What this did not change

- The exercise card still plots the reps of the day's **first** set against
  the day's **heaviest** weight. That is what
  `WorkoutDao.getExerciseProgressRows` returns (see its doc comment), and the
  tooltip reports each as exactly that.
- The charts still have no screen-reader summary; `MeasurementChart` has one
  and is the model to follow.
- `WeightChart` and `MeasurementChart` were never rescaled. They already had
  their own tooltips, so they kept their code.

## 7. Two averages, two denominators

The Nutrition tab of the Progress screen printed the same quantity twice and
got two answers. The summary card's **Avg Calories** divided by the days that
had food logged. The **Weekly Averages** rows underneath divided by every day
in the week. A week with 2,400 and 2,000 kcal logged on two days and nothing
on the other five read 2,200 kcal in the card and 629 kcal/day in its row.

The card had been fixed before (its comment explains why an unlogged day is
not a 0 kcal day), and so had the weekly calorie trend chart, each with its own
copy of the same five lines. The weekly rows were the third copy nobody
touched. Nothing could notice: both divisions are valid arithmetic over the
same `List<DailyNutritionData>`, the type system can't tell "days in the
range" from "days with data", and no test pumped the screen to compare two of
its numbers.

The fix is one function, `loggedAverage` (top of the file's helpers, beside
`daysOnTarget`), which every average on the screen now calls. It returns null
when nothing in the range was logged, so each caller decides what *no data*
looks like rather than inheriting a zero: the weekly row shows `—`, the
summary card keeps showing 0 as before, and the trend chart still plots 0 for
an empty week (a line needs a value; its goal line is what makes the gap
readable).

`daysOnTarget` keeps the other denominator on purpose: a day you didn't log
genuinely wasn't a day on target, so "on target" counts over the whole range
while an *average* counts over logged days. Those are different questions,
and the difference is now written in the two functions' doc comments rather
than re-decided at each call site.

The lesson is the one this repo keeps relearning (`docs/trainer-console-duplicate-rows.md`
is the same shape on the server): a rule fixed in one copy of a computation is
fixed in that copy only. When the fix is "skip X", grep for every other place
that computes the same figure before writing it a second time.

## 8. Axes sized for one text size

At 200 % text every chart on the Progress screen broke the same way the
weight chart had (`docs/agent-tester-findings-2026-12.md` §8). "100 kg" wrapped
to "100 / kg" in the exercise card's 48 px right axis, "3.500 kcal" to "3.500 /
kcal" in the correlation chart's 56 px, and the calorie trend's "3.500" broke
into "3.50 / 0" in its 44 px. Five of those wrapped labels, one per grid line,
were stacked into 200 and 250 px charts, so they ran into each other, and the
dates were cut in half by their 28 px bottom strip. At 100 % text nothing was
wrong, which is where every reserved size had been chosen.

The cause was two numbers per axis, both fixed: a `reservedSize` in pixels and
four steps (`ChartScale.nice`'s default) whatever the chart's height. The date
axis had a third, `⌈n / 4⌉`, which fits five dates at 100 % and not at 200 %.
A label grows with the user's text size; none of these did.

**Why nothing caught it.** A `reservedSize` is a `double`, and every double
type-checks. fl_chart doesn't report a label that doesn't fit its strip: the
`Text` wraps inside it, a valid layout, and nothing overflows. The tests run
at a text scale of 1.0, and §5's advice to render the screen named themes and
German but not text size.

**The fix** is the weight chart's, shared by the three charts here rather than
copied three times. Each chart sits in a `LayoutBuilder`
(`progress_dashboard_view.dart:520`, `:871`, `:1159`) and is sized from its
labels as the user's text size draws them: `_axisLabelSize` (`:1519`) lays a
label out with a `TextPainter`, the context's `TextScaler` and the style the
`Text` will draw it in.

- `_ticksThatFit` (`:1537`) gives each value label twice its own height and
  takes as many steps as fit, between one and four. Both axes of a dual-axis
  chart are built with that one count, so §3's rule still holds: two scales,
  the same tick count, one grid. At 200 % the exercise card shows 6 / 9 / 12
  reps against 60 / 80 / 100 kg.
- `_tickTitles` (`:1545`) reserves the width of its widest label plus a gap,
  draws each label on one line, and keeps the top one inside the chart
  (`SideTitleFitInsideData`) instead of half above it, where the card clipped
  it.
- `_axes` (`:1583`) measures the widest date and labels every n-th point, as
  many as fit side by side in the width left between the two value axes
  (`:1604`). With no right axis, an empty one half a date wide (`:1598`) keeps
  the last date, centred on its dot, inside the card.

The legends under the charts, and the exercise card's Max weight / Avg sets
row, were `Row`s and ran off the card at 200 % in German ("Wiederholungen"
beside "Gewicht"); they are `Wrap`s now.

Labels stay at their own size; nothing shrinks the font to make them fit
(`docs/text-wrap-check.md`). What gives way at large text is how many labels
are drawn, never their size.

**The rule.** A size that holds text is measured from that text at the user's
text size, never written down in pixels. A chart's axis strips, its tick count
and its date spacing are all such sizes. Check a chart at 200 % text as well as
in German, at 360 dp; it is checked by looking, not by a test
(`docs/testing-guidelines.md`).

**Not fixed here.** At 200 % the Progress screen's card headers
("Trainingshäufigkeit", "Zusammenfassung") overflow their rows, the Adaptive
TDEE card's two figure rows overflow by about 200 px, and the section headings
and "Kohlenhydrate" break mid-word. None of them is a chart.
