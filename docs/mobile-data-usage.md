# Mobile data: why one food cost 70 MB a day

The app used 214 MB of mobile data in September on one phone, all of it while
the app was open. This document explains where that came from, what has been
fixed, and the rules the fixes leave behind. It is written to be read on its
own. Line references are to the commit that introduced this document.

There are two halves. §2–§4 cover the food item the server refused, which
started the chain. §5–§7 cover what the pull did with the row that food held
back, the exercise catalogue it fetched on every pull, and the Trainer
Console's copy of the same catalogue. §8 covers the API: compressed
answers, and refusals that say why.

---

## 1. What the phone and the server said

Android's per-app data screen showed **214 MB in foreground, 0 B in
background** for 1–30 September. Background data was switched off, so the
daily WorkManager sync could not have used any of it. All of it came from pulls
run while the app was open: on launch, on every resume more than two minutes
after the last pull, and on every `sync_requested` push.

Cloud Run keeps a request log with the size of every response, so the question
"what did the API send to phones" has an exact answer. Summed per endpoint for
`userAgent:"Dart"` (every mobile install, not just this phone), September:

| Endpoint | Calls | Avg | Total |
|---|---:|---:|---:|
| `GET api/Exercise/AllExercises` | 2,886 | 706 KB | 1,990 MB |
| `GET api/ScheduledWorkout` | 1,819 | 564 KB | 1,002 MB |
| `api/FoodItem` | 3,947 | 99 KB | 381 MB |
| `GET api/Meal/all` | 1,298 | 169 KB | 214 MB |
| `GET api/Sync/changes` | 152 | 1,139 KB | 169 MB |

Most of that is the old full pull, which downloaded every list and the whole
built-in catalogue. Release 1.0.2+29 replaced it with the changes feed. After
that release, the log for the last day of the month showed one account doing
this every two to eight minutes while its app was in use:

```
14:37:06  changes(NO CURSOR)   1646 KB
14:37:07  AllExercises          769 KB
14:39:24  changes(NO CURSOR)   1647 KB
14:39:24  AllExercises          769 KB
…
```

Every pull asked for **everything**. The answer grew by a kilobyte an hour
because it really was the whole account. Each pull also fetched the whole
catalogue, because a pull without a cursor always did. That is 2.4 MB per app
open. At about thirty opens a day, it adds up to the phone's number.

A third query showed why the cursor was never stored: `POST api/FoodItem`
answered **400**, 83 times that day, and every day since 2 September.

## 2. The chain: one food, the whole account, every app open

The steps below are each correct on their own. Together they make the loop.

| Step | Where | What happens |
|---|---|---|
| 1 | `FoodItemRequestDto` | A food outside the API's ranges (see §3) is refused with 400. |
| 2 | `syncFoodItems` | The refusal is logged and the food stays `pending`. Every push sends it again. |
| 3 | `_mealBody`, `_upsertMealFoods` | A meal waits until its foods are on the server, so the meal holding that food stays dirty for good. |
| 4 | `_applyServerMeal` | A pull skips the server's copy of a dirty meal (`_holdBack`). |
| 5 | `_pullAll` | The cursor is stored only when nothing was held back (`docs/sync-architecture.md` §37). |
| 6 | `_pullAll` | With no cursor, the next pull asks for everything, and "everything" includes that meal, so steps 4 and 5 happen again. It also fetches the catalogue, because `since == null` forces it. |

Step 5 is deliberate. §37 explains why a held-back row must hold the cursor:
the push that eventually sends the row may change nothing on the server, and
then another device's edit to the same meal would never be read. The doc
accepts the cost in so many words: "an answer that grows costs bandwidth… a
cursor that moves past a row it skipped costs the row". What it did not
foresee is a row that can **never** be sent, on a device that has **no cursor
yet**. Then the answer does not merely grow. It is the whole account, on every
app open, for as long as the app is installed.

### Why nothing caught it

- **The compiler.** `product['product_name'] ?? 'Unknown'` compiles, and so
  does `gramm: grams.round()` when `grams` is 0.4. An empty string is not null,
  and 0 is an `int`.
- **The tests.** `FakeApiClient` accepts every POST, because no fake in the
  suite knows the server's validation. The §37 tests assert correctness: the
  held row's server version is applied once the row is clean. That was true.
  No test measured how much was downloaded to get there, and no test had a row
  that could never become clean.
- **The server.** A validation failure is answered by ASP.NET's automatic 400,
  which logs nothing at the default level. The only trace was a status code in
  the request log, and nobody reads those until a phone bill does.

## 3. How a food the server refuses was made

`FoodItemRequestDto` accepts a name that is not blank, of at most 200 UTF-16
units; up to 20,000 kcal; up to 5,000 g each of protein, carbs and fat; 1 to
100,000 g; and a micronutrient blob of at most 10,000 characters. The app
enforced none of this, and several screens broke it without anyone typing
anything odd:

- **An unnamed product.** Open Food Facts answers `"product_name": ""` for
  products nobody named. The barcode lookup and the search result both used
  `product['product_name'] ?? product['brands'] ?? 'Unknown'`, which falls
  through on null and not on an empty string. The food was saved with no name,
  and the diary shows it as a blank line, which is easy to miss when looking
  for it.
- **An amount that rounds to 0 g.** The detail screen saves `grams.round()`, so
  typing 0.4 saved 0.
- **No upper bound anywhere.** The two portion sheets accepted any whole
  number above zero; 3 kg of oil is 27,000 kcal.
- **A decimal comma.** The detail screen's amount field stripped every
  character but digits and the point, so a German "1,5" was read as **15**.
  Ten times the amount was logged, silently. The template portion field used
  `double.tryParse("175,5")`, which is null, and so logged the whole batch. The
  custom-food form validated "1,5" as a number and then saved it with
  `double.parse`, which throws on the comma.

The name and the zero were the ones the server refused. The comma never
produced a 400; it only produced wrong numbers, which is worse.

## 4. Where the rule lives: the request body

The first attempt put the API's ranges in two places:

1. **At the database.** `FoodItemDao.insertFoodItem` and `updateFoodItem`
   clamped every value.
2. **In a schema-45 migration.** It repaired the rows already stored.

A review found three bugs in that, and each is a lesson.

**Zero was not an invalid value; it was a sentinel.** Every screen that reads a
food computes its base as `gramm > 0 ? gramm : 100`. A food saved at 0 g means
"these values are per 100 g". Raising 0 to 1, which is what "at least 1" says
at face value, changed what every stored number meant:

| A 250 kcal food saved at 0 g | Read as | 150 g logged from it |
|---|---|---|
| Before | 250 kcal per 100 g | 375 kcal |
| After raising 0 to 1 | 250 kcal per 1 g | 37,500 kcal |

The migration then marked the row `pendingUpdate`, so the push sent the wrong
value to the trainer too. Any normaliser has to know how every reader
interprets the value it normalises. Here that meant a grep for `gramm > 0`
before writing `gramm < 1 ? 1`. `FoodItemLimits.gramm` now maps anything under
1 g to **100**, which is what the device already believed.

**The database is not the boundary.** `_pullFoodItems` stores new server foods
through `insertFoodItem` and marks them `synced`. With a clamp in the DAO, the
device silently changed a server row as it stored it and then recorded that
the two agreed. Nothing would ever send the difference. The DAO sits between
every screen and every sync path, so it cannot tell "the user is saving this"
from "the server sent this". A rule placed there fires for both.

**The migration relied on triggers that were not installed yet.** It marked
repaired rows dirty by letting the food-item update trigger fire. The triggers
are installed in `beforeOpen`, which runs **after** `onUpgrade`. On a phone at
schema 44 the previous build's triggers were still in the file. On a phone
upgrading from before 41 there were none, so the repaired rows stayed `synced`,
and the next pull put the server's copy straight back. The migration's SQL
also judged names differently from the API: SQLite's `trim` knows fewer
whitespace characters than .NET does, and `length()` counts characters where
`MaxLength` counts UTF-16 units.

So the ranges now live in **`NutritionSync._foodItemBody`**
(`fittnes_tracker/lib/core/sync/nutrition_sync.dart`). That is the one place a
food becomes a request body, for a create and for an update alike. However a
row came to be on the device (a screen, an older build, a pull of something
the server once accepted), it is sent inside the ranges. The row itself is left
as the user saved it, and a warning is logged when anything had to change. A
food stuck `pending` is sent valid on the next push, which unblocks its meal,
and that unblocks the cursor. No migration is needed, so none of its three
problems can happen.

The screens still check, but only to refuse out loud what the user is about to
save; they never quietly change it:

- The detail screen refuses under 1 g and more than one entry can hold
  (`FoodItemLimits.fitsOneEntry`), inline, with Add disabled.
- The same goes for the template portion sheet and for `PortionSheet`
  (`fittnes_tracker/lib/feature/food_tracking/presentation/widgets/portion_sheet.dart`).
  That widget is the one sheet that the diary's edit-portion and the recent
  list's quick-add were previously two copies of.
- Amounts are read with `FoodItemLimits.parseAmount`, which takes a comma as a
  decimal point and refuses anything that is not a finite, non-negative number.
- Names from Open Food Facts go through `displayFoodName`, which falls back to
  the brand and then to "Unknown".
- `FoodItemLimits.name` cuts at 200 UTF-16 units, the unit .NET counts, and
  never ends on half a surrogate pair. Dart's `trim` already removes everything
  .NET's `[Required]` counts as whitespace.

| Rejected | Why |
|---|---|
| Clamp in the DAO | Also clamps rows the server sent, then marks them synced; the two copies disagree with nothing left to send. |
| Repair stored rows in a migration | Relies on triggers not yet installed on old upgrades; SQL judges text differently from .NET; and it is unnecessary once the body is the guard. |
| Clamp silently at the screen | Trades a visible error for an invisible disagreement: the diary says 3,000 g, the calories say something else. |
| Quarantine a 400 on the device (a new sync status) | Every reader indexes or maps `SyncStatus`; a new member is the change `docs/sync-architecture.md` warns about most. A retry costs under a kilobyte. The loop's cost was the cursor, not the retry. |

### What about micronutrients?

`fitsOneEntry` checks weight, calories and macros, and no micronutrients. That
is deliberate, and was checked rather than assumed. The API sets no limit on
any micronutrient value. It stores the blob as an opaque string and never
parses it (`docs/trainer-console-micronutrients.md`). Its only rule is the
blob's length: 10,000 characters on a food, 4,000 on a meal-template item.

`ExtendedNutrients` has 21 fields, so its JSON is under 1,000 characters
however long the numbers are. Every screen that scales an entry decodes the
stored blob and encodes it again from those fields. So no entry a screen makes
can reach either limit. The blob is also scaled by the same ratio as the macros
`fitsOneEntry` checks, so it cannot run away from an entry that fits. A cap on
the values would be a rule the API doesn't have, refusing entries it accepts.
The request body still drops a food blob over 10,000 characters, because a blob
the server sent, written by another client, has not been through this
device's encoder.

What this change had to leave intact is that every path that carries
micronutrients still carries them. It does:

| Path | Micronutrients |
|---|---|
| Detail screen: log, edit, Add to Template | Rescaled from the food's own base |
| Quick-add and diary edit, through `PortionSheet` | Rescaled by the caller, after the sheet returns the grams |
| Template portion log (`applyTemplatePortion`) | The template's total, scaled |
| Template create and edit screens | Carried on each item |
| Push: `_foodItemBody`, `_mealTemplateBody` | Sent; a food blob over the API's limit is dropped |
| Pull: foods, templates, and a held root read again | Stored exactly as the server sent them |
| Custom food dialog | None; the user types only macros |

A food saved at 0 g keeps its blob "per 100 g", like its macros. The body
sends it as 100 g, so the server's copy reads its micronutrients exactly as the
device does. Had 0 been raised to 1 (§4 above), the trainer would have seen
them a hundred times too large, along with the calories.

`FitTracker.Api/DTOs/FoodItemRequestDto.cs` is the authority, and
`fittnes_tracker/lib/core/nutrition/food_item_limits.dart` names it. A change to
one is a change to both.

### The same rule, one table over: meal templates

A review of this change found the same failure one table over. The database
stores what it is given, so a food saved before these ranges were kept still
has its empty name. Put into a meal template, it was sent as `foodName: ''`,
which `MealTemplateItemRequestDto` refuses (`[Required]`). The refusal no
longer held the pull's cursor (§5), but the template itself never synced.
`_mealTemplateBody` now keeps `MealTemplateRequestDto`'s and
`MealTemplateItemRequestDto`'s ranges, mirrored in `MealTemplateLimits`
(`fittnes_tracker/lib/core/nutrition/meal_template_limits.dart`), exactly as
`_foodItemBody` keeps a food's. The lesson is the same one again: when a rule is
kept at a boundary, check every boundary that carries the same data.

The same review found the custom-food dialog still saving what the API refuses:
its validators checked only that each value parsed. It now refuses a name over
200 characters, more than 20,000 kcal and more than 5,000 g of a macro, field
by field and in words. These are the same ranges `fitsOneEntry` checks. And the
"Unknown" a nameless product falls back to is now the user's own word for it
("Unbekannt" in German), because it is saved as their data.

## 5. A row held back no longer holds the cursor

Fixing the food ends this phone's loop, but not the mechanism. Any row that
can never be sent, for whatever reason comes next, would put a phone with no
cursor straight back into downloading everything on every app open. So the
pull changed too.

§37's rule stands: a server version the pull skipped because this device held
an unsent change must still arrive some day, because the push that sends this
device's copy may change nothing on the server and so leave nothing in the
feed. What changed is how that is kept. The pull now **stores its cursor
whenever every step applied**, and remembers what it held back instead:

- `_holdBack` records the **root** in `_heldRoots`. For a hold-back deep inside
  a workout (an entry, its set templates) or a session (a note, a log),
  `_applyEach` knows which root it is applying (`_applyingRoot`). The server
  reads a workout or a session whole, so the root is what gets read again.
- Only roots whose server copy a push can leave holding **more than this
  device knows** are remembered: a meal, a workout, a plan, a session and a
  meal template. Each has children another device can add, which this
  device's push neither sends nor removes. A weight, a food item or a custom
  exercise is pushed whole, so once it is sent the server holds exactly this
  device's copy and there is nothing to read back.
- The roots go into `sync_refetch` **in the same transaction as the cursor**,
  so neither is ever stored without the other.
- Every pull, once the changes answer is in, `_readHeldRoots` reads each
  remembered root that is now clean on its own: `GET api/Meal/{id}`, `api/Workout/{id}` and so on.
  Every one of those endpoints maps through the same `ToDto` as the list the
  feed uses, so the answer is applied like any other (`_applyReread`, after
  the answer's own aggregates). A root still unsent is skipped and costs
  nothing. A 404 forgets it, because its tombstone is in the feed. Any other
  failure keeps it for the next pull without failing this one.

A row that can never be sent now costs one row in a local table, and no
requests at all.

| Rejected | Why |
|---|---|
| Keep holding the cursor | This is what cost 2.4 MB per app open. |
| Store the cursor but cap it at the held row's own timestamp | The feed's DTOs carry no `UpdatedAt`. Even if they did, an old row would still re-send everything changed since then, on every pull. |
| Send the held ids with the changes request | A new parameter threaded through nine list services, for what five existing endpoints already answer. |

A root is read again only once neither it nor any of its children holds an
unsent change. Most holds on a workout or a session are on a child: an entry,
its set templates, a logged set. Reading the root while the child is unsent
only brings back what the pull can't apply yet, and it did so on every pull
until the child was sent. That is a small copy of the pattern this whole change
exists to remove. A meal's foods and a plan's workouts have no status of their
own; a change to one marks the meal or the plan.

### Why nothing caught it

The tests for §37 asserted what they were written for: the held server
version is applied once the row is clean. That is still true, and it was true
all along. What no test had was a row that never becomes clean, and no test
counted what the pull downloaded along the way. "Costs bandwidth, never
correctness" is a sound trade only while the bandwidth has an end.

## 6. The catalogue only when something needs it

`GET api/Exercise/AllExercises` is every built-in exercise in two languages:
about 770 KB uncompressed. It is only needed to link the device's seeded
built-ins to the server's ids (`_syncSystemExerciseIds`). The pull fetched it:

1. whenever it had no cursor;
2. when an answer's workout named an exercise the device didn't know;
3. when a workout on the device used a built-in not linked yet.

(1) is gone. It was a shortcut for "a first pull probably needs it", and (2)
already covers any first pull that actually does. (3) is asked **at most once
a day** (`sync_meta.catalogue_fetched_at`, written on every fetch). A seeded
built-in whose name the server's catalogue lacks can never be linked, so
"waits on an unlinked built-in" stays true for good, and it would otherwise
cost 770 KB on every pull. (2) still fetches at once, because it names an
exercise the device has never seen.

`catalogue_fetched_at` lives in `sync_meta` with the cursor. Sign-out empties
both, and the next account starts from nothing.

A column on a table that already exists is where drift upgrades go wrong.
`createAll()` issues `CREATE TABLE IF NOT EXISTS`, which leaves an existing
`sync_meta` exactly as it was. Only the `ALTER` in `if (from < 45)` adds the
column. Every test that opens an in-memory database takes `onCreate`, which
has the column from the start, so a missing `ALTER` passes the whole suite.
`sync_refetch_migration_test.dart` upgrades a real 44 file, and was run
without the `ALTER` to see it fail.

An app update that seeds new built-ins lifts the day's limit. The last fetch
never saw them, and a workout using one shouldn't wait a day to sync, so
seeding clears `catalogue_fetched_at`.

## 7. The Trainer Console reads the library once per client

The Workout Builder's exercise library is the same catalogue, plus the
client's and the trainer's own exercises: about 750 KB. `_refreshInPlace`
read it again on every refresh, and a refresh runs on every live event, on
focus and on reconnect: 108 reads, 80 MB, in September. Nothing a refresh
answers changes the library. The catalogue doesn't move while a client is
open, and the trainer's own additions are put into it as they are made
(`createExercise`). It is now read by `loadDays`, once per client, and by a
refresh only when that read failed and left it empty.

One thing does change the library unseen: a custom exercise the client
creates on their phone. It reaches the trainer's picker on the next client
switch or reload, not live. The live event that announces it can't say what
changed, because exercises share the `workouts` area with every workout and
plan change. Reading the library again on each of those events is exactly the
cost this section removed. The comment in `_refreshInPlace` says so, rather
than claiming nothing changes the library.

## 8. The API: compressed answers, and refusals that say why

**Compression.** The API compressed nothing, so every size in this document is
plain JSON. The 770 KB catalogue is about a fifth of that gzipped, and the
changes feed shrinks the same way. `ApiResponseCompression`
(`FitTracker.Api/Services/ApiResponseCompression.cs`) adds Brotli and gzip at
`CompressionLevel.Fastest`, which gets most of the saving for a fraction of
the CPU on every request. `EnableForHttps` is on, because every request reaches
Cloud Run over HTTPS; with it off, nothing would be compressed. The app's
HTTP client already asks for gzip and decodes it, so nothing on the device
changes.

It is applied by path, not globally. `/api/auth` is left alone. Compressing a
secret beside text an attacker can influence leaks the secret through the
length of what is sent (BREACH). The auth answers carry tokens, and they are
small enough that compressing them saves nothing. The match ignores case,
because the route is `api/[controller]`, which is `/api/Auth`. SignalR is
untouched: its WebSocket frames are not response bodies, and
`text/event-stream` is not in the default MIME list.

**Refusals that say why.** `[ApiController]` answers a model that fails
validation with a 400 before the action runs, and logged nothing at the levels
this API keeps. That is how a month of refused food items showed up only as a
status code. `ValidationFailureLogging` wraps the default
`InvalidModelStateResponseFactory`: the answer is unchanged, and a warning names
the method, the path, each refused field and the validator's message. It
never logs what the client sent. A food's name or a note is the user's data,
and "The field Gramm must be between 1 and 100000." is enough to find the bug.
MVC's own binding messages quote the value they refused ("The value 'abc' is
not valid for id."), which the first version logged as it was. The quoted span
is now redacted, from the first quote to the last, so an apostrophe inside the
value can't end the redaction early.

**How it was tested.** The environment this was written in could not install
the .NET SDK, because its network policy refused the download. So the API tests
ran only on this pull request's CI. They were pushed first, and `api.yml`
failed on exactly the three missing extension methods before the code was
pushed. The compression tests run a real pipeline in a test server
(`Microsoft.AspNetCore.TestHost`), because whether a response is compressed
depends on the request's headers and path, which a controller test never sees.

## 9. The rules this leaves behind

- **Enforce a server's rule at the boundary it guards.** For a request, that is
  where the request body is built. Not the screens, which each have to
  remember it; and not the database, which cannot tell a user's write from the
  server's. Mirror the authority, and name it next to the mirror.
- **A sentinel is part of a value's meaning.** Before normalising a value,
  find every reader of it. `0 g` meant "per 100 g" in eight places and nowhere
  in its type.
- **Refuse, don't clamp.** A clamp that the user doesn't see turns an error
  they could fix into a disagreement nobody can find.
- **A migration cannot lean on triggers.** Drift runs `onUpgrade` before
  `beforeOpen`, which is where the sync triggers are installed.
- **A retry needs a bound.** "Costs bandwidth, never correctness" is only true
  while the thing it waits for eventually arrives. Remember what must be read
  again, and read only that.
- **A test of an upgrade opens an old file.** An in-memory database takes
  `onCreate`, and cannot see a migration that was never written.
