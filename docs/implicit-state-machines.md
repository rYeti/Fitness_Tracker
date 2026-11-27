# Implicit state machines: where a lifecycle hides in loose fields

A walkthrough of an audit, written to be read on its own. The question was
simple: where does ForgeForm keep a lifecycle (invited, active, expired; due,
done, skipped) in a handful of booleans, nullable timestamps and timers rather
than in one value that names the state? Four of the places it found were worth
fixing. This document says what each was, why nothing complained about it, what
was chosen and what was rejected, and what the full list looks like for the next
person who touches one.

Line references are to the commit that introduced this document.

---

## 1. Why this shape of bug is invisible

An implicit state machine is not wrong by itself. `IsCompleted` and `IsSkipped`
are a perfectly good way to store "done", "skipped" and "neither". What goes
wrong is that the type allows more than the domain means. Two booleans allow
four combinations; a status plus an expiry date allows "Pending" to mean two
different things depending on the clock. Every individual read and write is well
typed, so the compiler has nothing to say. Tests usually exercise one field at a
time ("skipping marks it skipped", "an expired code is refused"), so they pass
while the rule that matters, which is about the *pair*, goes unchecked.

There are three ways the rule then decays:

| Decay | What it looks like | Found here |
|---|---|---|
| A combination the domain doesn't mean gets written | Two flags set at once | §2: a session both completed and skipped |
| A derived state is re-derived in several places | The same comparison copied by hand | §3: "expired invite"; §4: "redeemable link" |
| A state is inferred from something that isn't state | A display name read as a kind | §5: a rest day recognised by its name |

The fix is the same in every case: give the state one home. Make the bad
combination impossible where you can, and where you can't, enforce it at every
write and pick one precedence for every read. A state that is derived instead of
stored needs one definition just as a column would.

---

## 2. A session that was both completed and skipped

A scheduled workout records its outcome in two columns, `IsCompleted` and
`IsSkipped`, on the server (`FitTracker.Api/Models/ScheduledWorkout.cs`) and on
the device (`workout_tables.dart`). Two booleans have four combinations, and the
feature only means three: not done yet, done, skipped. The fourth, done *and*
skipped, was never written on purpose, but nothing ruled it out. The device's
`completeSession` set `isCompleted` and left `isSkipped` as it was, so a user who
skipped Tuesday's session and then trained it anyway ended up with both. The API
stored whatever pair a client sent. Once such a row existed, each reader decided
for itself what it meant. The Gym tab checked skipped first and showed a finished
session greyed out as skipped, with no way to open its log. The Trainer
Console's session fold (`TrainerClientProgressService`, the `IsSkipped = … &&
!…IsCompleted` line) let completed win and showed the same row as done. The two
clients disagreed about one row, and both were following their own rule
correctly.

The compiler had nothing to say because a `bool` and another `bool` may hold any
values; the type says nothing about which pairs make sense. The tests were
silent for a quieter reason: each exercised a single flag. The rule was about the
pair, and no test ever wrote one flag and then the other. The divergence also
sat between two codebases: the Gym tab's precedence was in a Dart widget, the
console's in a C# fold, and no single test sees both.

We kept the two columns. Replacing them with one status column would make the
bad state unrepresentable, but it changes a pushed column on both sides of the
sync, a DTO that shipped apps send, and every reader, and it needs a migration
on every device and on the server for a state only a few rows hold. Instead each
write keeps the pair valid. On the device, `completeSession` clears the skip and
`skipWorkout` refuses to touch a completed row (its `where` adds
`isCompleted = false`). On the server, create, update and complete store
`IsSkipped` only when `IsCompleted` is false, because an older app can still send
both. Completed wins because a completed session has logged sets behind it: that
is history, and a skip is only an intention. No migration rewrites the rows
already stored as both. The one reader that read skipped first, the Gym tab's
card, now reads completed first; every other reader either already did, or ORs
the flags, where order doesn't matter. A rewrite would have changed stored data
to fix what one line of reading fixes.

`ScheduledWorkoutStateTests` sends a create and an update with both flags set
and checks the server stores a completed, unskipped session (it fails without
the fix). On the device, a `completeSession` test skips, completes and skips
again, and the session stays completed and unskipped. Not checked by hand: the
Gym tab on a phone.

---

## 3. An expired invite was three comparisons, not a state

A trainer's invite has three stored statuses, Pending, Active and Revoked. An
expired invite is not one of them. It is worked out on every read by comparing
`ExpiresAt` with the current time, and `TrainerClientRepository` wrote that
comparison out three times: in the seat count ("a seat is an Active relationship
or an unexpired Pending invite", `docs/trainer-licensing.md`), in the list of
outstanding invites, and at redemption. They agreed, but by coincidence. If
someone had added a grace minute at redemption, or written `>=` in the seat
count, the compiler would have accepted it, and the tests, which put invites a
day either side of the boundary and never on it, would most likely have stayed
green. A code could then be redeemable while not counted against the seat limit,
which is exactly the loophole "enforced at mint *and* redemption" exists to
close.

The definition now lives beside the column it reads, as
`TrainerClient.LiveInviteAt(now)`. It is an `Expression` rather than a method
because two of the three sites are queries: EF can translate an expression tree
to SQL but can't see inside a compiled method. Redemption checks a row already in
memory, so it compiles the same expression rather than keeping a copy. The seat
count needs "Active *or* a live invite", so it joins the two with the `OrElse`
helper `ReplaceListAsync` already used (now `internal`), which keeps it one SQL
statement. Rejected: two counts added together (two round trips), an instance
method beside the expression (two definitions again), and a mapped database
function (a migration-shaped answer to a code-shaped problem).

The clock was the less obvious part. Inside an EF query, `DateTime.UtcNow` is not
evaluated in C#: EF translates it to the database's own `now()`. So the old
queries read the database server's clock while redemption read the API's, and
redemption relied on the seat count including the very invite it had just judged
live (it subtracts one for it). With the clocks a moment apart at an invite's
expiry, that subtraction could remove a seat the count had never included. Now
`now` is a parameter, read once per operation and passed to every check in it,
so "live" means the same instant everywhere. That is the one behaviour change:
invite expiry follows the API's clock in the queries too, not Postgres's. The
existing tests (`IgnoresExpiredPendingInvites`,
`DistinguishesAnExpiredCodeFromAnUnknownOne`) cover it and pass; nothing was run
against a live Postgres.

The lesson that outlives this: `DateTime.UtcNow` inside a LINQ lambda is a
database call, not a variable.

---

## 4. "Is this link still usable?" was written four times

Three of the API's tokens are the same kind of thing: a password-reset link, an
email-change link and an address-confirmation link each work once and until
they expire (`ExpiresAt`, `UsedAt`). `AuthService` checked that by hand four
times, three times on a row already read and once as an EF predicate written the
other way round. The copies agreed, but nothing made them agree, and the
boundary itself (`<=` against `>`) is a rule no test asserts at the exact
instant. A fifth token type, or a decision that a link dies a second early,
would have had to find every copy by hand.

The rule now has one home: `ISingleUseToken` (`ExpiresAt`, `UsedAt`), which the
three models implement, and one expression, `SingleUseTokens.Redeemable<T>()`
(`FitTracker.Api/Models/ISingleUseToken.cs`). A query uses the expression; a row
already read uses `IsRedeemable()`, which runs the same expression compiled once.
`ToQueryString` on Npgsql and SQLite showed the shared expression produces
exactly the SQL the hand-written one did, including its use of the database's
clock, so unlike §3 nothing about which clock is read changed. The rejected
alternative was folding the check into each lookup's `WHERE`, so a used or
expired link simply isn't found: that would have quietly moved the in-memory
checks from the API's clock to the database's.

Three sites were left alone on purpose, because they ask a different question:
`CancelEmailChangesAsync` drops every *unused* link, expired ones too; the
retention sweeper deletes by expiry; and refresh tokens are not single-use links
but a rotating chain, spent by a conditional update
(`docs/security-low-findings-auth.md`). Giving them the same interface would
invite someone to "simplify" that spend back into the read-then-write it
replaced.

Two things the audit noticed and did not change:

- The reset check, split over two `if`s, looked as if it tested only the expiry.
  It didn't: the line above tests `UsedAt`. A rule written out by hand is easy to
  misread, in both directions.
- These three links are spent read-then-write, so two requests carrying the same
  link at the same instant could both pass. That is benign today, because no
  redemption hands the caller anything new (a reset returns a bool; the others a
  result). It stops being benign the day one of them issues a session, and then
  it must be spent by a conditional update the way `RefreshAsync` is.

No test redeems an expired or already-used *reset* link (the email-change and
confirmation tests do cover an expired link).

---

## 5. A rest day recognised by its name

`docs/trainer-nutrition-targets.md` §11 took the name check out of the dashboard
and wrote down the rule: a training day is a session in the current programme
whose workout has an exercise it hasn't retired, "never a name". The Gym tab's
session card kept its own copy of the question, `item.workout?.name == 'Rest
Day'`, and that one line decided whether the card could be tapped, which icon it
showed and which actions its menu offered. It answered wrongly whenever a name
and its contents disagreed: a rest day renamed by its owner, one created on a
German phone, a trainer's day called "Recovery" — each opened an empty active
workout — or a real workout someone had called "Rest Day", which couldn't be
started at all.

Nothing reported it, because nothing could. A string compared with a literal is
valid Dart, and its result is a `bool` like any other. The training-day rule
itself lived in `ScheduledWorkoutDao` and was tested there, correctly; the card
never asked it. As in §11, the defect was not in either rule but in there being
two of them.

The content half of the rule ("has an exercise it hasn't retired", `EXISTS …
sync_status NOT IN (3, 4)`) is now one SQL fragment, `_hasLiveExercise`, used by
`_trainingSessions` and by the Gym tab's own watch, which selects it as
`has_live_exercise` and hands the answer to the card on the row it already
builds (`ScheduledWorkoutWithDetails.hasLiveExercise`; null on reads that didn't
ask for it, rather than a default nobody supplied). The watch now also listens to
`workout_exercise_table`, because adding or retiring an exercise changes the
answer. Two alternatives were rejected. Calling `trainingSessionIdsOn` would
have brought along the current-programme half, but the Gym tab by design lists
every session while no plan is active (`_onGymTab`), so those sessions would all
have read as rest days. Reading `exercises.isEmpty` off the workout the card
already fetches would have been a second copy of the rule in Dart, and that list
doesn't leave out retired rows anyway. A test in `gym_tab_sessions_test.dart`
reads three sessions through the Gym tab's read: "Rest Day" with a live exercise
is training; "Recovery" with only a retired exercise, and a workout with none,
are rest.

The lesson: once a concept has a definition, every screen that shows it reads
that definition. If the definition is a query, share the fragment and carry the
answer with the data, rather than re-deriving it at the edge from a field that
only looks as if it means the same thing.

Three name checks remain, found and deliberately not changed here:

- The Free-choice picker in `scheduled_workouts_view.dart` (`_pickAndScheduleWorkout`)
  drops `w.name != 'Rest Day'`, so a real workout called "Rest Day" is hidden
  from it and a renamed rest workout is offered. It is the closest relative of
  this bug.
- `WorkoutPlanDao._workoutIdFor` maps the slot `'Rest Day'` to
  `getWorkoutByNameOrNull('Rest Day')`, so a user's own workout of that name is
  reused as every plan's rest day.
- The plan wizard (`create_view.dart`) uses "Rest Day" as the name-based rest
  slot of the app's own cycle format (`docs/trainer-plan-schedules.md`); a user
  workout of that name collides with it.

---

## 6. The rest of the list

The audit found these too. None is broken today; each is a cluster of fields
that together encode a lifecycle, and the next change to one should know that.

| Where | Encoded as | States in practice |
|---|---|---|
| `TrainerLicence` | `Status` + `Tier` + `GraceEndsAt` (+ now). Stripe's side is the explicit `LicenceStateMachine`; `IsEntitled` also depends on the clock | healthy, in grace, read-only, free |
| `RefreshToken` | `ExpiresAt` + `RevokedAt` + `ReplacedByTokenId` | live, rotated, revoked, expired |
| `ChatAttachment` / `TrainerExerciseMedia` | `CommittedAt` / `ConfirmedAt` + a filtered unique index | uploaded but unsent, committed, reaped / pending, live, replaced |
| Weekly check-in | `CheckInDay` + `SubmittedAt` + `ReviewedAt`, turned into `CheckInStatus` on read | not scheduled, upcoming, due/missed, submitted, reviewed |
| `SyncStatus` (device) | An explicit enum whose transitions live in the triggers, the DAOs and `_markSent` | `docs/sync-architecture.md` |
| Chat outbox | `ChatMessageStatus` × `AttachmentUploadStatus`, separate on purpose | combinations like "sent, still uploading" mean nothing |
| `SignalRHubChatClient` | `_connecting`, `_restartTimer`, `_lostConnection`, `_stopped`, `_generation`; then per-round joins (`_trainerJoined`, `_trainerJoining`, `_joinRetry`, `_joinFailureToSay`) | five connection states behind a three-value `ChatConnectionStatus` |
| `ApiClient` | `_sessionEnded` + `_endedToken` | alive, ended, reopened by a new sign-in |
| `SyncScheduler`, `SyncLease` | `_timer`, `_failures`, `_foreground`; `_lost` | idle, scheduled, backing off, background |
| `AccessProvider` | `_initialized`, `_roleFromCache`, `_roleResolved` | not loaded, restored from cache, confirmed — confusing the last two once flashed the trainee questionnaire at a trainer |
| Post-sign-in routing (`main.dart`) | `_showTraineeApp`, `ProfileSetupGate`'s `bool? _needsSetup` + `_showingDone`, the consent and email gates | a chain spread across nested widgets |
| `WorkoutBuilderProvider`, `ProgrammeLibraryProvider` | Eleven-plus `_is…ing` flags, per-area errors, a generation counter, draft vs. saved snapshot | which writes may overlap is decided by which flags each checks |
| `PaneReads`, `ConsoleLiveUpdates`, `LiveRefreshPane` | Counters, debounce and cooldown timers, `_liveShown`/`_liveStale` | shared on purpose; see `docs/sync-architecture.md` part four |
| Settings, active workout, chat composer, smaller forms | Independent busy flags | e.g. nothing says whether "Sync now" and "Pull" may run together |

For comparison, these already name their states, which is the shape the others
lack: the importers' `_ImportState`, the demo sheet's `_Phase`,
`AttachmentPhase`, `DemoUploadPhase`, the paywall's `_LoadState`,
`RefreshOutcome`, `DatabaseOpenPlan`/`KeyCheck`, `LicenceStateMachine` and
`CheckInStatus`.
