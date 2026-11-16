# Session dates: the day that was stored as a moment

> **Note (2026-11-16):** `trainer-session-dates.spec.ts` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

A trainer opened Session Review for a client in Germany and saw a workout dated
**Wed 30 Sept**. The client had trained on **Thu 1 Oct**. Every session in the
list was one day early, for every client in Europe.

Nothing was wrong with the data, and nothing in the code failed. The compiler had
nothing to say, and neither did the 490 tests that were green at the time. This
document is about why, what else was wrong in the same way, and the rule that
keeps it from coming back.

Line references are to the commit that introduces this document.

---

## 1. A day stored as an instant

`ScheduledWorkout.ScheduledDate` is a `DateTime` column, and it holds two kinds of
value depending on who wrote the row:

| Writer | What it stores for "1 Oct" | Why |
|---|---|---|
| The trainee app | `2026-09-30T22:00:00Z` (client in UTC+2) | it keeps the day as *local midnight* and uploads `toUtc()` (`session_sync.dart:89`) |
| The server (plan generation, `ScheduleClientPlanAsync`) | `2026-10-01T00:00:00Z` | it has no client zone, so it uses UTC midnight |

Both mean "1 Oct". Neither is a moment anything happened at. It is a **day
marker**, and a day marker stored as an instant is only meaningful together with
the zone that wrote it — which the column does not keep.

`Meal.Date` has exactly the same shape, and `docs/trainer-nutrition-duplicate-meals.md`
already paid for it: the meal reads go through a helper that recovers the intended day by
rounding the stored instant to the *nearest* UTC midnight, which is right for every
offset from −11:59 to +12:00. That helper was called `MealDayWindow` and was only
used by meals. Sessions are the same representation read by different code, and
the console's workout reads never adopted it.

## 2. Why nothing caught it

The console took the stored instant and sent it straight to the browser, which
parsed it as UTC and printed its UTC date. For `2026-09-30T22:00:00Z` that is
30 Sept. It is a correct answer to a different question ("on what UTC date did
this instant fall?").

- **The compiler** sees `DateTime` in, `DateTime` out. Instant and calendar day
  are the same type.
- **The tests** all seeded sessions with `DateTime.UtcNow.Date` — a UTC midnight.
  That is the one offset at which the instant's UTC date *is* the intended day, so
  every assertion held. A fixture that is blind to the bug's only trigger cannot
  fail on it, however many of them there are.

The tests for this fix seed `today − 2h`, which is what the app writes for a
client in UTC+2, and they were run against the unfixed code first to make sure
they fail for the right reason.

## 3. It was never one bug

Because the mistake was in how the day was *read*, it appeared wherever a read
touched `ScheduledDate`, not only where it was printed:

| Read | Symptom for a client at UTC+2 |
|---|---|
| Session Review `Date` | every card a day early (the report) |
| History cutoff "before tomorrow UTC" | tomorrow's session (stored today 22:00Z) listed as a session already missed |
| `CollapseDuplicateSessions`, grouped by `ScheduledDate.Date` | the device's row (`day − 2h`) and the server's (`day 00:00Z`) land on different UTC dates and never fold |
| Roster "last session" | a day early |
| Roster adherence and KPIs, attendance chart | a Monday session (Sunday 22:00Z) counted in last week |
| Plan generation's "already scheduled" set | a device-created day looked like the day before, so regenerating could double-book |
| Workout history for one day | a UTC-day window missed the client's day |

Fixing only the label would have left the roster saying "last session 30 Sept"
beside a Session Review saying 1 Oct. The two had to agree, so all of them go
through one helper.

## 4. The rule

> A value the app writes as a local midnight is a **day**. Read it with
> `ClientDayWindow.DayOf`, query it with `ClientDayWindow.StartOf`/`ForRange`,
> and never compare, group or print its UTC date.

`ClientDayWindow` (renamed from `MealDayWindow`, which it generalises) has three
operations that matter:

- `DayOf(stored)` — the calendar day a stored instant belongs to, as a UTC
  midnight. Used wherever a row is bucketed, grouped, compared with another row,
  or sent to a client.
- `StartOf(day)` — the first stored instant that belongs to `day`. The windows
  tile, so `[StartOf(a), StartOf(b))` is exactly the days `a … b−1`. This is how
  a half-open range of days becomes a query bound, and it keeps the SQL
  translatable (a plain `>=`/`<` on the column) where calling `DayOf` inside
  the query would not be.
- `ForRange(first, last)` — the same two bounds for an inclusive range of days.

`StartOf` of an unset date (`0001-01-01`) clamps to the beginning of time rather
than throwing: a plan with no start date reaches it, and the first version of
this change turned that into an `ArgumentOutOfRangeException` that only an
existing test with a default-valued plan caught.

## 5. Why the server, and why a UTC midnight on the wire

The obvious one-line fix is `.toLocal()` in the console. It is wrong: it uses the
*trainer's* timezone, so a trainer in London would see a client in Berlin on the
right day and a trainer in New York would not — and it would still leave every
aggregate above wrong, since those are computed on the server.

The server cannot know the client's zone either, but it does not need to: the
stored value is always *some* zone's midnight, and rounding to the nearest UTC
midnight recovers the day for anyone within twelve hours of UTC. It then sends
the day as a UTC midnight, and the console reads that value's own year, month
and day. Hence the comment on `ClientSessionSummary.date`: calling `toLocal()`
on it would turn the fix back into the bug for any trainer west of UTC.

## 6. What this does not fix

- **UTC+13/+14** (New Zealand in summer, Samoa, Kiribati) are attributed to the
  previous day. Removing that gap means storing the day as a `date` column.
  Recorded already in `ClientDayWindow`'s summary.
- **"Today" is still the server's UTC date.** A client's session on their
  "today" can be classed as tomorrow for a few hours around midnight UTC.
- **`ScheduledWorkoutRepository.CreateScheduledWorkoutAsync`'s same-day check** still uses a UTC-day
  window. It is a write path, and consistent for one device; changing it changes what
  a create answers, which the sync client depends on.
- ~~**The device's own pull** (`session_sync.dart`, `toLocal()` then truncate) resolves
  a server-written UTC midnight to the day *before* for a client west of UTC.~~ Fixed
  once the server began laying a trainer's Cycle: the pull reads a session's day with
  `storedDayOf` (`docs/trainer-plan-schedules.md` §7).
- Stored rows are untouched: this is a read-side change, so existing sessions
  correct themselves the moment the API is deployed.

## 7. Checked in a browser

`e2e/tests/trainer-session-dates.spec.ts` writes a session the way a UTC+2 phone
does (`D − 2h`), opens Session Review as the trainer, and asserts that its row reads `D`
and not the day before. It runs with the trainer's browser in UTC, Los Angeles and Tokyo,
because a `toLocal()` "fix" in the console would pass in only some of them. Like the other
signed-in specs it needs a seeded API and `AUDIT=1`.

It was run against the same web bundle and two builds of the API — the commit before this
fix and this one (`E2E_API_URL` redirects the bundle's requests, so one build serves both).
Before: the probe row read "Sun 27 Sep" for a session on Mon 28 Sep, in all three
timezones. After: "Mon 28 Sep", also at phone width.

## 8. The lesson

A column that records *when a day was chosen* and a column that records *when
something happened* are both `DateTime`, and the type system will happily let you
treat one as the other. The only defence is a name for the first kind and one
place that converts it. If you are reaching for `.Date`, `.toLocal()` or a
`>= today` on a date the user picked rather than a moment the system observed,
you are about to write this bug; check whether it should go through
`ClientDayWindow`, and write the test with an offset that is not zero.

## 9. A plan's start date, the same bug a year later

Client Detail's plan card read "Started 26 Oct 2026" for a client in Berlin who
started their plan on 27 Oct, and so did the Workout Builder's plan list. It is §1
again, in a column this document never named: `WorkoutPlan.StartDate`. The phone's
create screen takes a date from a picker, which is a local midnight, and sends it in
UTC — `2026-10-26T23:00:00Z` for Berlin in winter. The API handed that instant to the
console unchanged, and the console printed its UTC year, month and day, as §5 tells it
to. For anyone east of UTC that is the day before.

Nothing caught it for the reasons §2 gives: a test fixture's start date is a UTC
midnight, and so is every Cycle a trainer lays (`ClientDayWindow.DayFor`), which is
the only kind of plan the console's own tests made. The bug lives only in plans the
client built.

### Why not just `DayOf`

`StartDate` is not one kind of value. It holds three:

| Where it came from | Stored as | Example (client in Berlin, 27 Oct) |
|---|---|---|
| The phone's create screen (a picked date) | the client's local midnight | `2026-10-26T23:00:00Z` |
| A trainer's Cycle | a UTC midnight | `2026-10-27T00:00:00Z` |
| "New plan" in the phone's editor, a CSV import, a programme assigned as Free choice | a moment (`DateTime.now()`, `DateTime.UtcNow`) | `2026-10-27T15:42:07.123Z` |

`DayOf` rounds to the nearest UTC midnight. That is right for the first two and wrong
for half of the third: any moment after noon UTC rounds forward to the next day. So
`ClientDayWindow.StartDayOf` first asks which kind it has. A zone's midnight is a whole
second; a clock reading almost never is (the phone and the server both keep sub-second
precision, and Postgres stores microseconds). A whole second goes through `DayOf`; a
moment keeps its UTC date, which is the best a server that knows no client's zone can
do with it, and what the console showed before.

### Why a new field instead of a corrected one

`WorkoutPlanResponseDto` is also what the phone's sync pull reads, and the phone stores
`startDate` exactly as sent and reads it back in its own zone. Sending a UTC midnight
there would move a west-of-UTC client's own plan a day back on their phone — the bug,
moved to the other client. So `StartDate` stays as stored and the DTO gains
`StartDay`, which only the console reads (`WorkoutPlanSummary.fromJson`, falling back
to `startDate` for an API that predates it). The console still never calls `toLocal()`
on it, and the two "Started …" labels now go through `DisplayFormat.dayMonthYear`
rather than a `DateFormat` pattern spelled out at each call site.

### The lesson, again

§8 said it: a column that records when a day was chosen and one that records when
something happened are both `DateTime`. This column is both, depending on which screen
wrote it — so the rule extends: before reading a stored day, list every writer of the
column, because one `DateTime.now()` among them makes rounding wrong.
