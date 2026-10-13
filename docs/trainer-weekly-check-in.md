# The weekly check-in that arrives already filled in

A coach's weekly check-in is usually a form the client types into by hand, and
the coach then pieces the week together from screenshots. ForgeForm already
holds the week: the client's sessions, their meals and their weigh-ins are in
the same app. So the check-in arrives showing it, and the client only answers
three questions.

This document is about how that was built, and mostly about the places a
correct-looking version would have been wrong without anything saying so. It is
written to be read on its own.

Line references are to the commit that introduces this document.

---

## 1. What a check-in is

One **check-in week** is the seven days ending on a **check-in day** the coach
picks for each client (`TrainerClient.CheckInDay`). For that week the server
works out four figures from the client's own logs:

| Figure | Where it comes from |
|---|---|
| Sessions done against planned | the same count the Client Detail attendance chart makes |
| Average calories against target | the nutrition pane's per-day fold, over the days the client logged |
| Days on target for one macro | the same fold; the coach picks protein, carbs or fat per client |
| Weight trend | this week's average weigh-in against last week's |

The client answers energy (1–5), sleep (1–5) and "anything your coach should
know?". The coach reviews it in Client Detail, in a card at the top, beside the
weight, attendance and macro cards that already show the longer picture. The new
Check-ins section of the console is only an inbox: who has answered, who is
late, and a way to step from one waiting client to the next.

The pieces:

```
client app                         API                              console
──────────                         ───                              ───────
CheckInDueCard ─┐
CheckInScreen   ├─ api/CheckIn ──▶ CheckInService ◀── api/TrainerConsole ─┬─ CheckInsProvider (inbox)
CheckInProvider ┘  (current,POST)       │              (check-ins,        └─ ClientDetailProvider
 reminders                              ▼               {id}/check-in,         └─ CheckInCard
                              TrainerConsoleService      settings, reviewed)
                              .ComputeCheckInWeekAsync
```

## 2. Why it is not a chat message, and not a synced table

The obvious home for "a form the client sends the coach" is chat, and the
obvious home for a new table is a synced root. Both are wrong here.

**Chat is end-to-end encrypted** (`docs/chat-encryption.md`). The server stores
an opaque blob and must never be given a way to read one. A check-in the server
can't read is a check-in the server can't put in an inbox, count for a badge or
freeze beside the figures it computed. The check-in has to be a first-class row
the server understands.

**A synced root** would put it on the client's device, in the changes feed, with
a tombstone, an apply method, a hold for a dirty copy and a case in
`_goneElsewhere` (`docs/sync-architecture.md`, part three). A check-in is
written once, read by two people, and never edited, and the client only ever
needs the current week. The right model is the one `TrainerNutrientPin` already
set: an online-only table, read through its own endpoints. The one thing it takes
from the sync machinery is the live nudge: a submission records the `checkIns`
area (`WeeklyCheckInRepository.AddAsync`) so the coach's console refetches, and
because the client is both owner and actor, no phone is asked to pull
(`LiveUpdateNotifier` only does that for someone else's write).

`checkIns` is a constant in `DataAreas` and not a row in its table, on purpose:
that table is "every synced type, once", and a test fails for a synced root
missing from it. This is not one.

## 3. The week is a date, and the weekday is not what .NET says it is

### 3.1 A day stored as an instant, again

`docs/trainer-console-session-dates.md` is the story of a day stored as a
`DateTime`: the app writes "1 Oct" as the client's local midnight in UTC, and
anything that reads its UTC date is a day out for half the world. A check-in
week is a day too, so it is a `DateOnly` stored in a `date` column
(`WeeklyCheckIn.WeekEnding`), and it crosses the API as `yyyy-MM-dd`. The Dart
side parses it to a local midnight with the same year, month and day and never
calls `toLocal()` on it (`parseCheckInDay`). A day that is never an instant
can't be shifted.

### 3.2 Sunday is 0 in .NET and 7 in Dart

The check-in day is stored as an ISO weekday, 1 = Monday to 7 = Sunday, because
that is what Dart's `DateTime.weekday` returns and the app and server must agree
on a number. .NET's `DayOfWeek` has Sunday as 0. Writing `(int)date.DayOfWeek`
anywhere means a Sunday check-in day of 7 never matches, and every Sunday
client's week reads as never due — the most common choice, wrong on the one day
a test is least likely to run on. `CheckInWeeks.IsoWeekday` is the only
conversion, and the test fixes Sunday as 7 explicitly.

### 3.3 Whose "today"

Which week is open depends on today's date in the *client's* calendar, which the
server can't know. The app sends its own date (`?today=`); the server accepts it
only within a day of its own UTC date (`CheckInWeeks.TodayToleranceDays`),
because every UTC offset in use is within a day of UTC, and a request further
out is a wrong clock or a forged one. A submission doesn't send a date at all: it
sends the week the client was shown, and the server asks whether that week can
be open for anyone right now (`CheckInService.SubmitAsync`).

The console has no client date, so it uses the server's UTC date. For a few
hours around midnight a client in Berlin or Auckland can be a day ahead of what
their coach sees. The first version treated that as a freshness gap, but a client
ahead of the server could *answer* a week the console then refused to open. §13
records how, and the second date the console now knows
(`CheckInWeeks.LatestOpenWeekEnding`).

## 4. Why the figures are frozen when the client submits

The week's figures are recomputed on the server at the moment of submission and
stored whole in `WeeklyCheckIn.StatsJson`. The coach reviews the week *as the
client answered it*. Without that, a meal logged on Monday morning changes
Sunday's numbers under an answer that was written against the old ones, and
switching the coach's chosen macro from protein to carbs would silently change
what a reviewed check-in says. A week not yet answered (due, or missed) shows
live figures, because there is nothing to disagree with.

The JSON is read back whole and never queried into, which is why a text column
is the right size of solution.

Because the figures are computed from what the server holds, and the client may
have logged a meal a minute ago on a phone with no signal, `CheckInProvider.load`
pushes the phone's pending changes first, bounded by a timeout
(`pushPendingChanges`, which used to be private to sign-out). Offline, it reads
the week as the server has it. The answer is best-effort and says so in code
rather than promising freshness.

## 5. One fold, not a second traversal

This is the part worth the most.

`docs/trainer-nutrition-duplicate-meals.md` and
`docs/trainer-console-duplicate-rows.md` exist because the console once
showed a client every meal twice. A meal pushed twice leaves two rows; the
nutrition pane folded them on one path and not on another, and two numbers for
the same day disagreed by a factor of two.

A check-in is a second consumer of the same per-day totals. The cheap way to
build it is to loop the meals again and sum. That is exactly the defect: it
compiles, it returns numbers, and the first time a client's meal has been pushed
twice the check-in says 4,200 kcal for a day the nutrition pane says 2,100.

So the nutrition summary's day totals were pulled out into
`LoadIntakeAsync` and `FoodsEaten` (one meal read, one food read, the repush fold
applied), and both the nutrition pane and the check-in sum over them. Sessions
got the same treatment: `SessionsBetween` is what the attendance chart's bars and
the check-in's "3 of 4" both count with, from the same current-programme filter.
The test that fails if this goes wrong seeds a repushed meal and expects 500, not
1,000.

The rule that outlives this change: **a second reader of a derived number reuses
the derivation, it does not repeat it.**

## 6. Nothing to measure against is not zero

"Days on target" for a macro the client has no target for is *null*, and the app
says "No target". It is not `0 of 7`. A zero reads as "the client missed every
day", which is an accusation the data doesn't support; the coach simply never set
the number. The same goes for the average calories of a week nobody logged (`—`,
not 0 kcal), and the weight change when either week has no weigh-in. A day with
no meals is excluded from the calorie average, not counted as a day of eating
nothing: missing data is missing.

Which macro, and what counts as on target, are the coach's and the rule's:

| Macro | On target when | Why |
|---|---|---|
| Protein | at or above the target | a coach sets protein as a floor; eating more is not a miss |
| Carbs, fat | within ±10% of the target | amounts to land near, so overshooting is a miss |

The rule is one function, `CheckInWeeks.Hits`, so the server and a reader of the
doc agree on it. Protein-as-a-floor is a judgement; it is written down so a coach
who disagrees has something to point at.

## 7. A weigh-in is not a day marker

Sessions and meals are day markers: a local midnight, converted to UTC, read
through `ClientDayWindow`. It is tempting to read every date in the app that way.
A weigh-in is not one. `body_sync.dart` sends the record's local wall-clock time
with no offset and the server stores it as UTC as it stands, so its own calendar
fields *are* the client's day. Read through `ClientDayWindow` (which rounds to
the nearest UTC midnight) an evening weigh-in on Sunday lands on Monday and drops
out of the week it belongs to. The test seeds a Sunday 21:30 weigh-in and expects
it in the week.

The general lesson, from this document and the session-dates one together: a
column that records *when a day was chosen* and one that records *when something
happened* are both `DateTime`. Before reading either, find out which writer made
it.

## 8. Reminders: one-offs, not a weekly repeat

The obvious reminder is a local notification that repeats weekly
(`matchDateTimeComponents: dayOfWeekAndTime`). It is wrong in this app. The
notification plugin matches those components in the scheduled time's own
timezone, and this app only calls `tz.initializeTimeZones()`; `tz.local` stays
UTC. "18:00 on Sunday" would be matched in UTC and ring at 19:00 or 20:00 for a
client in Berlin, and an hour off again after the clocks change.

So `NotificationService.scheduleCheckInReminders` arms the next four check-in
days as separate one-off notifications at absolute instants. Each instant is
built from `DateTime`'s local calendar fields (`checkInReminderTimes`), which
know the device's offset on *that* date, so a week that spans a clock change
still rings at 18:00. Weeks are stepped by calendar day, never
`Duration(days: 7)`, which is 167 or 169 hours across a change. The reminder for
a week already answered is simply not armed.

What this costs, honestly:

- The reminders are re-armed when the app opens and when the check-in state is
  read. A client who never opens the app for four weeks runs out of reminders.
- A coach who turns check-ins off, or a client who leaves, doesn't stop
  reminders already armed until the next time the app reads its state (at most
  four weeks of one notification a week). Sign-out and account deletion disarm
  them at once.
- iOS has no local-notification setup in this app yet
  (`docs/push-notifications.md`), so this is Android-only today.
- The permission is not asked here. It is asked at sign-in, for the reason that
  document gives; without it Android shows nothing.

A server push was the alternative. It needs a scheduler that tolerates Cloud Run
scaling to zero (`ChatAttachmentReaper`'s own comments say a tick can be missed),
and a per-client time zone the server doesn't have. It was rejected for this
change, not for ever.

## 9. The console: a card in Client Detail, an inbox beside it

The first design was a new review screen. It was dropped because Client Detail
already has what a check-in is read against: the weight trend, 12 weeks of
attendance, strength, today's macros. A second screen would have been the same
facts in a second place. The check-in is a card at the top of that screen and
draws no charts of its own.

Three decisions in it that aren't obvious from the diff:

**The card has its own reads.** `ClientDetailProvider` loads three sections that
each fail independently. The check-in is a fourth, but it steps through weeks and
is written to, which the others aren't, so it has its own `PaneReads`. A failed
check-in read costs the card and shows a retry; the rest of the client's picture
stays up. A refresh (the console heard the client's data changed) keeps the week
the coach is looking at; a fresh load starts from the current one.

**A write's answer changes only what the server says.** "Mark reviewed" does not
flip the badge and hope. It asks, and the card changes to what comes back. A
failure leaves it exactly as the server last confirmed it, with the error shown
and the button still there. A lapsed licence (402) says the console is read-only,
because "try again" would be a lie.

**The inbox is the shell's, not the section's.** Its count is the nav badge and
the Dashboard's "to review" strip, and both have to be right whichever section
the console opened on, the way chat's unread count is. So `CheckInsProvider` lives
in `TrainerConsoleHome` and is read once on open (one row per client, a fixed
number of queries on the server whatever the roster's size; a test counts them). That is
one more request on open than before, deliberately, and `docs/trainer-console-loading.md`
is the document to read before adding another.

The inbox lists a client at their **oldest unreviewed answer**, not at their
current week. The first version listed everyone's current week only, and an
answer nobody reviewed dropped out of the inbox the moment the next check-in day
came round. Nothing failed: the week was simply no longer the current one. A test
now moves the clock past the next check-in day and expects the answer to still be
waiting.

A rejected alternative is worth recording. A server-side
`CheckInsToReview` on the dashboard KPIs was built first, counting every
unreviewed answer. It disagreed with the inbox's one-row-per-client count, and
the nav badge needed the inbox anyway. Two sources for one number was the bug
waiting to happen, so the KPI was removed and the inbox is the single source.

"Next client" replaces the Client Detail route rather than stacking another on
it, keyed by client id, so stepping through ten clients doesn't build a stack of
ten screens or reuse one client's provider for the next.

## 10. What the compiler and the tests could not see

| What went wrong, or nearly | Why nothing complained |
|---|---|
| Sunday's check-in day never matching | `(int)DayOfWeek` is an `int` like any other; the value is only wrong on Sundays |
| An evening weigh-in landing in the wrong week | `DateTime` in, `DateTime` out; right at UTC midnight, the only offset a lazy fixture seeds |
| A check-in's calorie total double-counting a repushed meal | the sum is correct for a clean database, which is what a hand-seeded test has |
| A reminder an hour off | the plugin accepts any `TZDateTime`; it is correct in the zone it was built in, which in a test is UTC |
| An unreviewed answer vanishing from the inbox | each row was right for its week; the week had just stopped being the one being asked about |
| A macro with no target reading as zero days | `int?` coalesced to `0` is one `??` away and reads fine on screen |

The tests that now guard these seed a Berlin offset (`day − 2 h`), a Sunday, a
repushed meal, a clock past the next check-in day, and a macro with no target.
Each was written to fail against the version that had the bug.

## 11. What this does not do

- **No browser check.** The wrap spec (`e2e/tests/text-wrap.spec.ts`) now lists
  the Check-ins section and its nav labels, but it needs a seeded API and a probe
  build, which weren't available when this was written. The widget tests cover
  German at 360 dp for the check-in screen, the Client Detail card and the inbox;
  the browser pass at 360 px in both languages is still owed.
- **The protein target comes from the trainer-targets work**
  (`docs/trainer-nutrition-targets.md`). A client whose coach has set no targets
  sees "No target" for the chosen macro, not a guess.
- **Check-ins aren't a premium feature.** Any trainer with an entitled licence
  has them, and their writes go through `RequireEntitledLicenceFilter`, so a
  lapsed licence is read-only. There is therefore nothing to add to
  `PaywallScreen._features()`.
- **The week is Monday to Sunday only in the sense that the coach picks the end
  day.** There is no per-client time zone; see §3.3.

## 12. The lesson that outlives the feature

A check-in is a thin layer over data that was already correct everywhere it was
already read. Every defect worth recording here came from making the layer *a
second reader of the same facts*: of a day (§3, §7), of a day's total (§5), of a
week that stops being current (§9), of a clock in a timezone the app can't
name (§8). Each time, the new reader was individually correct and compiled. The
safeguard is not carefulness. It is to find the existing reader, reuse it, and
write the test at an offset that is not zero.

## 13. After review: the console's side of the same rules

A review of the first version found that the rules in §3 were applied in full
by the client's endpoints and only partly by the trainer's. Each gap was a
second copy of a rule that left out a case. None of them was a type error, and
each copy passed the tests written from its own side.

### 13.1 A week the client answered that the console wouldn't open

`SubmitAsync` accepts a week that began up to a day ahead of the server's date
(§3.3). `BuildDetailAsync` worked out the "current week" from the server's date
alone and refused anything later. So take a Monday client in Sydney who answers
at 08:00 Monday local time, which is 22:00 Sunday UTC:

| Step                                   | What the server did                            | Result                       |
|----------------------------------------|------------------------------------------------|------------------------------|
| Client submits the week ending Mon 24th | 24th ≤ tomorrow, open                          | Stored, 201                  |
| `GET {id}/check-in?weekEnding=24th`    | 24th > current week (17th): `WeekNotOpen`      | **400** "That week hasn't started" |
| Previous week's detail                 | Next only up to the current week               | No way to step to it         |
| Trainer marks the 24th reviewed        | review saved, *then* the detail refused the week | **404**, and every retry 404s |

The last row is the worst. `MarkReviewedAsync` stores `ReviewedAt` and then
builds the answer, and the controller answers anything but `Ok` with 404. So a
review that had been saved came back as "not found".

The fix gives the trainer side the second date it was missing.
`CheckInWeeks.LatestOpenWeekEnding(serverToday, day)` is the latest week any
client can be in, by the same tolerance `Submit` uses. Then:

- **A week with a check-in always opens.** `BuildDetailAsync` reads the check-in
  first, and only a week *without* one is tested against the latest open week.
  A saved review can no longer come back as a refusal.
- **Next steps to the latest week only once someone answered it.** Otherwise a
  trainer in Berlin would see next week "due" a day before it began for anyone
  west of Sydney. Treating `serverToday + 1` as the console's current week
  outright was rejected for the same reason: every week would turn "due" a day
  early, and "missed" a day before its client had finished it.
- **The inbox shows the latest week once it is answered and reviewed**, rather
  than the server's week before it. An unreviewed answer was already listed by
  the inbox's own rule (§9). This needs no extra query: the inbox's second read
  starts from the earliest current week, and the latest weeks come after it.

### 13.2 Any date was a week

`GET check-in?weekEnding=` took any date. A Thursday, for a Sunday client, came
back as a "missed" week with figures for Friday to Thursday, and Previous and
Next kept stepping in Thursdays. Now a week **without** a check-in must end on
the client's check-in day, or it is `NoCheckIn` (404), just like a week before
they joined.

A week **with** one is exempt, because §9's inbox lists an unreviewed answer at
its own week. A trainer who moves a client's check-in day from Sunday to Monday
still has last Sunday's answer in the inbox, and it has to open. From such a week,
Previous and Next step back onto the current check-in day
(`WeekEndingOnOrBefore(week − 1, day)` and `WeekEndingOnOrBefore(week + 7, day)`,
which are just ±7 for a week already on it). Before this, the answer was listed
but its week couldn't be opened, so the inbox row and its nav badge couldn't be
cleared.

### 13.3 A meal row is not a meal

`DaysLogged` counted a day as logged when it had a meal row. The app keeps a meal
row after its last food is removed (`MealDao.deleteFoodFromMeal` deletes only the
`meal_food` row). So a snack logged and deleted again left a "logged" day at
0 kcal and 0 g protein. It pulled the average down, added a protein miss, and was
frozen into the copy the coach reviews: exactly the "missing data, not a day the
client ate nothing" case `CheckInWeekStatsDto` says it excludes. A day is now
logged when `FoodsEaten` returns something for it.

### 13.4 The fold, finished

§5 pulled out `FoodsEaten`, but `BuildLoggedMeal`, the Nutrition pane's per-meal
list further down the same file, kept its own copy of the same four steps. The
calorie ring came from that copy; the trend bar beside it and the check-in came
from `FoodsEaten`. They agreed only because the two copies happened to match.
`FoodsInCategory` is now the fold for one category's meals, `FoodsEaten` is that
over every category, and `BuildLoggedMeal` calls `FoodsInCategory` directly.

### 13.5 Two smaller ones

**The review time bypassed the clock.** `CheckInService` takes a `TimeProvider`
so a test can say what day it is, and `SubmittedAt` used it. The repository
stamped `ReviewedAt` with `DateTime.UtcNow`, so under a fixed clock a review
could come out earlier than the submission it reviewed. The repository now takes
the time from the service.

**The live update was recorded by hand.** `WeeklyCheckInRepository.AddAsync`
called `ChangedDataLog.RecordStatement` after its save. That method exists for
bulk statements the interceptor can't see. The next non-synced table that should
notify a trainer would have had to copy the call, and forgetting it fails
silently. `SyncChangeInterceptor.ChangedDataOf` now records an added
`WeeklyCheckIn` under `DataAreas.CheckIns` with every other change it sees.

### 13.6 The lesson

§12 says a new reader should reuse the existing one. The review found the same
mistake one level down: **one rule written twice inside the feature**. "Which
week is open" lived in `Submit` with the tolerance and in the console without
it. "What a week is" lived in `Submit` (on the check-in day) and in the detail
(any date). The client's tests submitted and saw their answer; the console's
tests opened weeks the server's date was in. Nothing asked one side's answer of
the other. The regression tests added here (`WeeklyCheckInTests`, from
`AWeekAClientAheadOfUtcAnsweredCanBeOpenedAndReviewed` on) each write as the
client and then read as the trainer.
