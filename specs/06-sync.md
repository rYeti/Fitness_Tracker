# Sync — spec

Prefix `SYNC` · Status: as-built 2026-11-22 · Code: `lib/core/sync/` (`sync_service.dart`, `*_sync.dart`, `sync_lease.dart`, `sync_scheduler.dart`, `foreground_pull.dart`, `push_pending.dart`, `sync_dedup.dart`); API `Controllers/SyncController.cs`, `Services/SyncFeedService.cs`, `Services/ClientIds.cs`, `Data/` interceptor

## 1. Purpose
Keep a user's data the same on every device and the server, offline-first, without
duplicating, losing or resurrecting rows, and with as little mobile data as possible.

## 2. Scope
In: push of dirty rows and deletions, the changes feed pull, tombstones, refetch of held
roots, run serialisation, scheduling and foreground pulls, the catalogue fetch.
Out: local bookkeeping columns and triggers (`DB`), live console refresh (`CON`), the data
push that wakes a pull (`PUSH-R4`).

## 3. Domain model
- Roots: exercise (custom), workout (+ exercises, set templates), plan (+ plan workouts),
  scheduled workout (+ exercises, sets), meal (+ foods), food item, meal template, settings,
  weight, body measurement.
- **Cursor** in `sync_meta`; **tombstone** `(entityType, entityId)`; **refetch** entry
  `(type, id)` in `sync_refetch`; **lease** in `sync_lease`.
- Feed: `GET api/Sync/changes?since=` returns changed aggregates and tombstones; the server
  overlaps windows by 2 minutes.

## 4. Requirements

**Runs**
- SYNC-R1 Runs SHALL be serialised across isolates by `SyncLease`; a second run on the same
  isolate SHALL join the one in flight.
- SYNC-R2 Pushes SHALL be scheduled on change by `SyncScheduler`.
- SYNC-R3 WHERE the app is open and has no push channel (web, a build without Firebase),
  `HomeScreen` SHALL pull every minute under `ForegroundPull`'s interval; never where push is
  available.
- SYNC-R4 Settings' "Sync now" SHALL push and pull, then reload the goals before the Food
  tab.

**Push**
- SYNC-R5 Every create and batch item SHALL send the device-minted id.
- SYNC-R6 A row SHALL leave `pending` the moment its create is answered (`_markSent(…, -1)`).
- SYNC-R7 IF a create is answered with a different id, THEN the device SHALL keep that id and
  leave the row `pendingUpdate`.
- SYNC-R8 A batch answer SHALL be paired by `requestedId`, never by position, slot or name.
- SYNC-R9 A reference SHALL be sent only once its target is on the server
  (`_serverIdIfPushed`); until then the referring row SHALL wait, dirty, never sent with
  null.
- SYNC-R10 A meal's foods SHALL be upserted by id (`POST api/Meal/{id}/foods/batch`) with
  each removal its own DELETE; a plan's workouts go whole (`PUT api/WorkoutPlan/{id}/workouts`).
- SYNC-R11 An exercise's logged sets SHALL be sent whole, and the server's sets batch SHALL
  replace them.
- SYNC-R12 Request bodies SHALL be built by the limit helpers (`FoodItemLimits`,
  `WorkoutLimits.requestBody`, `UserSettingsLimits.requestBody`, `BodyMeasurementLimits`) so
  the API never refuses a dirty row; screens refuse out loud instead of clamping.
- SYNC-R13 IF a session has ended, THEN the push SHALL stop at the first proof (`NET-R4`).

**Pull**
- SYNC-R14 The pull SHALL read `GET api/Sync/changes` from the stored cursor; the cursor
  SHALL be stored only once every step applied, and a record that fails to apply SHALL hold
  it.
- SYNC-R15 IF the server refuses a DELETE, THEN the cursor SHALL be dropped so the next pull
  asks for everything.
- SYNC-R16 A deletion SHALL be known only from a tombstone or a 410 answering a create, never
  from a row's absence; both SHALL go through `_goneElsewhere`, which deletes the row under
  `untracked` or, when local history needs it, gives it a fresh id and keeps it pending.
- SYNC-R17 Deletions SHALL be applied after the answer's aggregates, children before
  parents.
- SYNC-R18 A dirty row the pull skips (`_holdBack`) SHALL NOT hold the cursor; its root SHALL
  be recorded in `sync_refetch` in the same transaction as the cursor and read alone
  (`GET api/<type>/{id}`) once the device has sent its change.
- SYNC-R19 A clean owner SHALL mirror the server's child list on pull.
- SYNC-R20 A server-owned column SHALL be written by the pull even over a dirty row, only when
  the answer names it.
- SYNC-R21 A server null SHALL be written as null (no default substituted).
- SYNC-R22 The built-in catalogue SHALL be fetched only when an answer names an unknown
  exercise, or at most once a day for a workout waiting on an unlinked built-in; never just
  because there is no cursor.
- SYNC-R23 A pull SHALL never overwrite a measurement's date.
- SYNC-R24 A stale server copy of a session log SHALL be healed by re-queuing the device's
  log, never by pulling it down.

**Server side**
- SYNC-R25 A new API create SHALL take an optional `Id` through `ClientIds` (`PLAT-R17`); the
  API SHALL still de-duplicate meals, sessions and workout-exercise slots by content.
- SYNC-R26 A new synced root SHALL have `UpdatedAt`, a tombstone on delete, a place in the
  feed, a data area, and on the device an apply method, a hold for a dirty copy and a case in
  `_goneElsewhere` (full list: `docs/trainer-body-measurements.md` §6).

## 5. Invariants
- SYNC-I1 Holding the cursor for a dirty row cost a phone its whole account on every app open
  (214 MB in a month, `docs/mobile-data-usage.md`).
- SYNC-I2 A name, a position or a response index is not an identity
  (`docs/sync-architecture.md`).
- SYNC-I3 `continue` on a stale reference drops everything downstream
  (`docs/sync-dangling-references.md`).
- SYNC-I4 Two overlapping runs logged every set twice (`docs/sync-concurrent-runs.md`).

## 6. Interfaces
`SyncService.syncAll/pullAll`, `SyncScheduler`, `SyncLease`, `ForegroundPull`;
`GET api/Sync/changes`; per-root CRUD endpoints in each feature spec.

## 7. Non-functional
- Mobile data: a start without changes downloads only the feed answer.
- Web: no 64-bit shifts (`DB-R21`).

## 8. Acceptance criteria
- Given a dirty meal the pull skips, the cursor still advances and a refetch entry exists
  (SYNC-R18).
- Given a row missing from a feed answer with no tombstone, the row stays (SYNC-R16).
- Given a batch answer in a different order, every row is linked to its own id (SYNC-R8).
- Given two devices adding foods to one meal, neither removes the other's foods (SYNC-R10).

## 9. Open questions
None beyond `Q-DB-1`.

## 10. Sources
`docs/sync-architecture.md` (parts one–four), `docs/mobile-data-usage.md`,
`docs/sync-account-switch-duplication.md`, `docs/sync-dangling-references.md`,
`docs/sync-concurrent-runs.md`, `docs/logged-set-sync.md`, `docs/trainer-exercise-notes.md`.
