# Body measurements

> **Note (2026-11-16):** `body_measurement_migration_test`, `EveryTombstoneTypeHasAnArea` are named below but no longer exist. They were removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rules they checked still stand; no test enforces them any more.

A trainee can now record a day's waist, hips, chest, upper arm and thigh in
centimetres and body fat in percent, and a trainer sees them on the client's
Client Detail page. It is Premium. Until now the console had one number to show
for a client who is losing weight, the weight sparkline, and the scale is the
measure a person trying to change shape trusts least.

Almost none of this is a screen. A measurement is a new synced table, and a
synced table in this codebase is mostly a list of places that have to learn it
exists, none of which the compiler or the tests will tell you about. This
document is about those places, about the one decision that took thought (what
"Premium" means when a refused write can wedge a phone), and about what a
nullable column has to be careful of on its way to a chart.

---

## 1. What was needed

| Need | Where it lives |
| --- | --- |
| A row per day, six optional values, a note | `BodyMeasurement` (API), `body_measurement_record` (device, drift schema 49) |
| The trainee's entry, list and chart | `body_measurements_screen.dart`, reached from the weight screen |
| Adding it is Premium | `PremiumGate` on the add action; one line in `PaywallScreen._features()` |
| The trainer sees it | `GET api/TrainerConsole/{clientId}/measurements`; `_MeasurementsCard` in Client Detail |
| It refreshes while the trainer watches | a data area of its own, `measurements` |
| It is the user's data | CSV export in Settings, never gated; deletion cascades with the account |

The write endpoint, the changes feed and the device's push and pull are the
weight record again, field for field. `WeightTracking` was the template, end to
end, and where this document does not say otherwise a rule here is that rule.

## 2. Nullable all the way down

Every one of the six values is nullable, on the server column, in the request
DTO, in the drift column, in the form and in the console model. A person who
measures their waist on Monday and their hips on Thursday has two entries with
one value each, not two entries with a zero in them.

The zero is the dangerous value, and nothing complains about it. A `double`
column that defaults to 0 type-checks, saves, syncs and draws, and what it draws
is a hips line that falls to the floor every time the waist was measured on its
own. So absence is carried explicitly at each step where it could be turned into
a number:

- The entry form saves an empty field as null (`MeasurementEntry.toCompanion`
  writes every column, null included).
- The push sends a measure the entry does not hold as an explicit `null`, and
  the PUT is a whole-row write, so a value the user took back is cleared on the
  server rather than left standing.
- The pull writes every field of a clean row, null included, for the same
  reason: "absent" would leave a value another device cleared in place here.
- The latest value, the change since the first entry and the chart each ignore
  an entry that did not record the measure; a measure with one reading has a
  value and no trend.
- The console model has no slot for a missing value at all (`values` is a map
  holding only what was reported), and a locked answer is a model with no
  entries.

An entry with no value at all is accepted by the server, on purpose. Refusing it
would be one more way for a dirty row to be refused for good (section 4), and the
form does not offer to save one.

## 3. Premium, in three places that answer three different questions

The obvious design is a gate on the feature. It does not survive contact with a
sync engine, because the feature is not one thing: there is a screen that adds,
an endpoint that stores, and a screen that a second person reads, and a lapsed
subscription has to mean something different at each.

| Place | Rule | Why |
| --- | --- | --- |
| The add action on the device | behind `PremiumGate` / `hasPremiumAccess` | Nothing to pay for if you cannot reach it. The paywall lists it, because a feature invisible to free users and absent from the paywall has no way back to itself. |
| `POST` / `PUT` / `DELETE api/BodyMeasurement` | **never refused for premium** | A dirty row the API refuses never leaves the phone and holds back every pull of that table (`docs/mobile-data-usage.md`). A subscription that lapses between saving an entry and syncing it must not wedge the sync. |
| The console's read | gated server-side on **the client's** entitlement, values absent when locked | The console is a UX guard, never the boundary (CLAUDE.md). |

Editing, deleting and exporting what the user already recorded are not gated
either. The data is theirs (see the comment above `PaywallScreen._features`),
and a lapsed user who can no longer add should still be able to correct a typo
in their own history.

### The console read

`GetClientMeasurementsAsync` starts with `IsActiveTrainerOfAsync`, like every
console read, and then asks one question: is the client entitled?
`DerivesProAsync(clientId)` (a paying trainer's licence or their own) **or**
`IRevenueCatService.IsEntitledAsync(clientId)` (their own app-store purchase).
The trainer needs no Pro of their own. If the answer is no, the response is
`{"locked": true, "entries": null}` and nothing else: the values are absent from
the payload, not merely hidden by a card that has them.

The nutrition summary's micronutrients (`docs/trainer-console-micronutrients.md`)
check both parties. That is deliberately not copied: there the trainer's licence
is what buys the trainer a view; here the question is whether the client has
paid for the feature the trainer is looking at. The consequence is the one to
know about: a free client of a free-plan trainer has measurements locked in the
console, and the card says why, in words.

Rejected, with what each would have cost:

- **Gate the write.** Cleanest to explain, and it wedges a phone: the refused
  row stays dirty, is retried forever, and holds back the pull of every
  measurement from other devices.
- **Hide the card, send the data.** The values would be in every response a
  trainer's browser receives. CLAUDE.md rules this out for relationship data and
  premium data alike.
- **Unlock for any Pro-holding side**, or `|| isTrainerClient`. Invite codes are
  free to mint, so a relationship-based grant makes Pro free to anyone with a
  spare email (`docs/trainer-licensing.md`).
- **Gate on the trainer's licence.** Then a client with their own subscription
  and a free trainer would pay and still not be seen.

## 4. The ranges, and where they are kept

The API's ranges (`[Range]` on `BodyMeasurementRequestDto`: 20 to 300 cm for
waist, hips and chest, 5 to 100 for the upper arm, 10 to 200 for the thigh, 1 to
75 percent for body fat, a note of 1,000 characters) are kept in the two places
`docs/mobile-data-usage.md` gives food items and `docs/trainee-screens-audit-2026-10.md`
gives settings:

- Where the request body is built (`BodyMeasurementLimits.requestBody`): a value
  outside the range is moved to the nearest end, and a value that is not finite
  is dropped, because a refused body would hold the row on the phone for good.
  This is for a row that already holds a bad value; it is not how a bad value
  is kept out.
- On the entry form, which **refuses out loud** and says which range ("Waist
  must be between 20 and 300 cm"). Never a silent clamp: a measurement the user
  did not take must not be saved in their name.

Never in the DAO, which also stores what the server sent.

The form checks a field when it is left, not while it is typed: "8" on the way to
"84,5" is below the range and is not an error.

## 5. A new data area, not `weight`

`DataAreas` names the console panes a change should refresh, and the weight's
area already existed. Reusing it would have worked and been wrong: a trainer
watching Client Detail while a client logs a waist would re-read the weight
trend, the workout summary and the nutrition summary, because Client Detail
listens to every area and refreshes everything on any of them. A new area costs a
constant and a row in a table, and lets the live-update tests say what an
event for measurements refreshes. A test pins that the weight and the
measurement of one client are reported under different areas.

## 6. The places the compiler cannot see

A synced root is a list. These are the entries on it, with what forgetting each
one looks like, because every one of them compiles and most of them pass the
suite that was there before.

**API**

| Place | If forgotten |
| --- | --- |
| `SyncChangeInterceptor.BuryAsync`: `case BodyMeasurement` | A delete leaves no tombstone. Other devices never learn of it, and the next create naming the id succeeds instead of answering 410. `EveryTombstoneTypeHasAnArea` stays green, because that test checks the type table, not the switch. |
| `DataAreas` row | The trainer is not told of a change. A test checks every `ISyncRoot` has a row, so this one is caught. |
| `SyncFeedService` and `SyncChangesDto` | The row is never in the changes answer, so a second device never gets it. |
| `DbFixture.Backdate` | Hand-listed. A root left out keeps its fresh `UpdatedAt`, so a "changed since the cursor" test sees a row that did not change. |
| `SyncChangeTrackingTests.DeletingEachRootWritesItsTombstone` | Hand-listed. The only test that exercises the `BuryAsync` case. |
| DI in `Program.cs`; the constructor of the console service the new read belongs to | A runtime failure, not a compile error, for the DI. (This row used to name the one `TrainerConsoleService` constructor, whose thirteen arguments were the reason ten test files changed. Since the split into four services, a new dependency touches only the tests of the service that takes it.) |

**Device**

| Place | If forgotten |
| --- | --- |
| `schemaVersion` 48 to 49 | `createAll()` makes the table, but only inside `onUpgrade`, which only runs when the version rises. Every test opens a fresh in-memory database, which takes `onCreate` and has the table from the start, so an unbumped version passes the whole suite and ships to every installed phone without the table. `body_measurement_migration_test.dart` opens a file database at 48 with the table dropped. |
| `sync_triggers.dart`: the entity, with the pushed columns, and `SyncDeletionKind` | The row is never marked dirty by an edit (an edit silently never leaves the phone), or a delete is never recorded. |
| `_tombstoneTypeOf`, `_goneElsewhere`, `_deletionPath`, the tombstone order list | A 410 or a tombstone is "recorded by a newer server" and ignored; a recorded DELETE has nowhere to go and is dropped. |
| The pull step | The feed carries rows the device never reads. |
| `SyncScheduler.onAllTables` | A local edit does not wake a push; the row waits for the next resume. |
| `sync_dedup.dart` | Twins left by an old bug are never folded. By `serverId`, never by content (`docs/trainer-console-duplicate-rows.md`). |
| `countUnsyncedChanges` | The sign-out warning does not know unsent measurements exist, and the wipe discards them. |
| `clearAllUserData` | The next account to sign in on the phone sees the last one's body. |
| The fake changes feed (`FakeApiClient.emptyChanges`) | Tests that stub a pull silently stop covering the new list. |

The deletion kind is stored by name (`asNameMap()`), so appending to the enum
needs no migration.

## 7. Dates

A weigh-in's date is the device's wall-clock time sent with no offset, which the
server stamps UTC as it stands. The date it echoes back is therefore the
device's date moved by its time-zone offset, and written over a record logged
here, west of Greenwich, it would move the entry to the day before. Measurements
follow the same rule: the pull writes every field **except** the date, and the
console never calls `toLocal()` on one (`docs/trainer-console-session-dates.md`).

A row pulled **new** (a second device, a reinstall) has no local date to keep, so it
takes the echoed one, but not as the instant it parses to: `DateTime.parse('…Z')` is
UTC, and stored as that instant the day reads one earlier at UTC-5. The pull rebuilds
the same clock face in the device's zone (`_wallClock`). The test asserts the day, and
only fails outside UTC (`TZ=America/New_York flutter test …`), which CI is not.

## 8. The trainee screen

The provider reads the database as a stream (`watchAll`), where the weight
provider loads once and has to be told to `reload()` after every pull. Nothing
calls reload for measurements, so a pull that brings an entry from another
device, a delete elsewhere, or a row marked `pendingDelete` all reach the screen
unasked.

States are loading (a skeleton), error (before empty: a failed read must not
say "you have never measured anything"), empty, and populated. The empty state
says why when the user cannot add. Targets are 44 px; the entry form is one
column so an error sits under its field and no label has half a box to wrap in;
numbers go through `DisplayFormat` (`cm`, `percentValue`, `signed`, which joins
the unit with a no-break space so a narrow row never wraps it onto its own line)
and a stored value goes into the field through `DisplayFormat.field`, which
never rounds. The change since the first entry is an arrow and a signed number,
never a colour: whether down is good depends on the measure (a waist, yes; an
arm, rarely), so it has no good or bad tone.

## 9. The console card

`_MeasurementsCard` has five states, each with words as well as an icon: loading
(the screen's own skeleton; the four sections settle together), error with a
retry of its own, locked, empty, and populated. It has its own failure flag
because one failing endpoint must cost its card and not the client's whole
picture, and a failed refresh keeps what was shown. The chart is the existing
sparkline painter.

## 10. How the generated files were made

`build_runner` could not run on the locked toolchain: `analyzer` 7.7.1 throws
`Missing implementation of visitDotShorthandPropertyAccess` on the Flutter 3.47
sources. The generated files were made with a temporary `flutter pub upgrade
drift drift_dev build_runner analyzer source_gen` (drift 2.31, analyzer 8.4.1),
after which `pubspec.lock` was restored. The newer generator adds a `managers`
class to every DAO mixin, which the checked-in files do not have, so those files
were left as they were and the new DAO's `.g.dart` was trimmed to the same
shape. `app_database.g.dart` changed additively (plus one doc comment the source
had already changed). The tree compiles and its tests pass against the locked
drift 2.28.1. Anyone who adds a table next will meet the same wall.

## 11. How it was checked

- **Server:** 573 tests pass (544 before), including the hand-listed ones,
  create idempotence, 409, 410, owner-only writes, the ranges, a stranger and an
  ended relationship, a locked answer that carries no values, and unlocked by a
  paid licence and by an app-store entitlement. `dotnet ef migrations
  has-pending-model-changes` reports none.
- **Device and console:** sync push and pull (id minted at insert, whole-row
  PUT with a cleared value as null, 409 and 410, a lost create answer, an edit
  during the PUT, a dirty row held back, a tombstone), the migration from 48,
  the limits, `DisplayFormat`, the provider, the screen in English and in German
  at 360 dp, and Client Detail's card in every state.
- **Real Postgres 16:** the migration applies on boot. Over HTTP: a create under
  the app's id, a retry that updates and clears a value, 409 for another user's
  id, 400 for an out-of-range value, a write by a user with no licence, 404 for
  another user's update, the feed carrying the row and then its tombstone, 410
  on re-creating a deleted id. The console read for a free client of the seeded
  free trainer is `{"locked":true,"entries":null}` with no value anywhere in the
  payload; after the trainer's licence is made a paid tier the same call returns
  the four seeded entries oldest first, with the nulls intact. The seed is
  idempotent (a second run adds nothing). The app-store entitlement route is
  covered by a unit test only.

## 12. What is deliberately not here

Progress photos (a separate plan: private storage, access control, no
end-to-end encryption), imperial units (centimetres only), measurements entered
by a trainer on a client's behalf, per-side limbs, goals and targets for a
measure, and any derived figure such as a waist-to-hip ratio.

## 13. The general lesson

A feature that crosses a sync system is mostly a list of other places. The
compiler checks the places that call the new code; it does not check the places
the new code should have been called from, and a test suite that opens fresh
databases cannot see the one that matters to an installed app. Writing the list
down, with what each omission looks like, is the only guard there is.

And premium is a property of an endpoint, not of a feature. Ask of each one what
a refusal costs: refusing a read costs a card; refusing a write the sync engine
retries costs the phone.
