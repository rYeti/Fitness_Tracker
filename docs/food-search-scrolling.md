# The list that drew every food on every frame

Open the food search from any meal, with nothing typed, and flick the list.
On a phone with a few hundred saved foods it stuttered: every few frames the
list stopped, then caught up. It stuttered more for someone who had used the
app longer, which is the giveaway. The screen cost more the more data it held,
even though it only ever shows about twelve rows at a time.

Line references are to the commit that introduces this document.

---

## 1. What the screen was built from

`FoodAddScreen` (`lib/feature/food_tracking/presentation/view/food_add_screen.dart`)
had this shape:

```dart
body: ContentPane(
  child: SingleChildScrollView(
    child: Column(
      children: [
        searchRow,
        sortChip,
        recentlyAddedLabel,
        Builder(builder: (_) => recentFoods or searchResults),  // each a Column of rows
      ],
    ),
  ),
),
```

The rows under "Recently added" come from `FoodItemDao.watchVisibleFoodItems()`,
which is the user's **whole food library** with no limit: every food they have
ever saved, minus the ones hidden from recents. A search shows up to 100 of
"My Foods" plus 30 online results.

A `SingleChildScrollView` has exactly one child and no idea what is inside it.
To scroll, it lays that child out at full height and moves it. So the `Column`
built a widget, a `RenderObject` and two text paragraphs for every row, laid
all of them out, and on every frame of a scroll **painted all of them**: a
render object without a repaint boundary is painted again whenever its parent
is, and the viewport repaints its child on every scroll offset. Clipping hides
the off-screen rows from view, but their paint calls still run.

So a scroll frame's cost grew with the size of the library, not the screen.

## 2. Why nothing reported it

Nothing here was incorrect. Every row was a real food, in the right order,
under the right header. `SingleChildScrollView` + `Column` is valid code that
compiles, lays out and renders the same pixels as a lazy list. The widget test
for this screen (`test/food/recent_food_micronutrients_test.dart`) seeds one
food, and the cost of one row is nothing. A test with eight hundred foods would
still pass: it would just be slower, and nobody reads a test's duration.

Frame time is a property of data size, and only a run with realistic data
shows it. The test phone had been logging food for months, and the developer's
had not.

## 3. The change

The body is now a `CustomScrollView`. The search row, the sort chip and the
"Recently added" label are each a `SliverToBoxAdapter`. Every list of rows
(recent foods, with or without the "eaten at this meal" split, and the search
results with their "My Foods" / "Online results" headers) goes through one
helper:

```dart
Widget _rowList(List<Object> rows) {
  return SliverList.builder(
    itemCount: rows.length,
    itemBuilder: (context, i) => switch (rows[i]) {
      final String label => _sectionHeader(label),
      final FoodItemData item => _recentFoodTile(item),
      final row => _searchResultTile(row as Map<String, dynamic>),
    },
  );
}
```

`SliverList.builder` builds a row only when it scrolls into view (plus a small
cache margin), drops it when it leaves, and wraps each row in its own repaint
boundary. A scroll frame now builds a row or two and paints what is on screen,
whatever the library holds.

The status states (spinner, offline with retry, no results) are unchanged.
They are wrapped in a `SliverToBoxAdapter` because a sliver list can only hold
slivers. The `LinearProgressIndicator` that shows while online results are
still coming moved out of the results column into its own sliver, still shown
only when some results are already on screen.

### Decisions that aren't obvious from the diff

**One flat list, not a list per section.** The headers are rows in the same
list as the foods (a `String` in `rows`), rather than one sliver list per
section with headers between them. Either is lazy. One list is one helper, and
the three places that build lists (search, recent flat, recent split) each
became a list literal with the headers inline, which is how they already read.

**`CustomScrollView`, not `ListView`.** A `ListView.builder` over everything
would have needed the search row and the chip as index 0 and 1, with every
other index shifted by however many header widgets happen to be visible. Slivers
let the fixed top part stay a plain widget each.

**The query was left alone.** Limiting `watchVisibleFoodItems()` to the latest
N would also have cut the work, but it changes what the user sees: a food you
saved a year ago and still eat would drop out of the list. The rows were never
too many to *hold*, only too many to *draw at once*. The dedupe and sort that
run over the whole list happen once per stream emission, not per frame, so
they were not part of the stutter.

## 4. How it was measured

A widget test can't show this, so the check ran the real screen in a browser.
A throwaway web entrypoint (not committed) mounted `FoodAddScreen` over an
in-memory `WebDatabase` seeded with 800 (then 2000) foods, recorded Flutter's
own `FrameTiming`s through `SchedulerBinding.addTimingsCallback`, and exposed
them to the page. Playwright, using the container's Chromium at 390 × 844,
scrolled 60 wheel steps down and 60 up, after a warm-up pass, against a release
build of the old code and of the new code, served by `e2e/tools/serve-web.mjs`.

| Foods | Build | UI-thread frame p90 | max | frames over 16 ms | rAF gaps over 33 ms |
|---|---|---|---|---|---|
| 800 | before | 57 ms | 95 ms | 121 of 365 | 120 |
| 800 | after | 8 ms | 18 ms | 11 of 468 | 0 |
| 2000 | before | 148 ms | 187 ms | 120 of 359 | 120 |
| 2000 | after | 8 ms | 19 ms | 24 of 459 | 0 |

`buildDuration` in a `FrameTiming` is the whole UI-thread frame (build,
layout, paint), which is where the old cost was. Raster time was 5–7 ms at p90
in both builds. The new build also produced about 100 more frames in the same
scroll, which are the frames the old one dropped. Screenshots of both builds
are identical, and a search for "Egg" lists and scrolls its results under
"My Foods".

## 5. The lesson

**A scroll view over a `Column` draws everything in the column, every frame.**
That is fine for a form, a settings page or a detail screen, whose length is
fixed by the code. It is wrong for anything whose length is set by the user's
data, because then the screen's cost grows with how long someone has used the
app, and the person testing it is the one with the least data.

So, when a list's length comes from a query: build it with a `.builder`
(`ListView.builder`, `SliverList.builder`), and if the screen has fixed widgets
above it, make the screen a `CustomScrollView` rather than nesting a list in a
`Column`. Check it with realistic data, a few hundred rows, not one.
