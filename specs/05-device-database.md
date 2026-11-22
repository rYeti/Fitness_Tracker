# Device database — spec

Prefix `DB` · Status: as-built 2026-11-22 · Code: `lib/core/app_database.dart` (schema 51), `lib/core/database/{tables,daos}/`, `lib/core/dao/meal_template_dao.dart`, `lib/core/sync/sync_triggers.dart`, `encrypted_database.dart`, `app_database_connection*.dart`

## 1. Purpose
The app's local source of truth: every trainee screen reads and writes the device database,
and sync moves it to and from the API. It must survive offline use, two isolates, an app
upgrade and a lost key without losing data.

## 2. Scope
In: drift schema and migrations, the sync bookkeeping columns and triggers, SQLCipher
encryption, the DAOs' write rules.
Out: what sync does with dirty rows (`SYNC`), the chat outbox's delivery rules (`CHAT`).

## 3. Domain model
- Synced drift tables (each has `id` minted on the device, `sync_status`, `local_rev`):
  `exercise_table` (custom only), `workout_table`, `workout_exercise_table`,
  `scheduled_workout_table`, `scheduled_workout_exercise_table`, `workout_plan_table`,
  `food_item`, `meal_table`, `weight_record`, `body_measurement_record`, `user_settings`.
  Sets (`workout_set_table`, `workout_set_template_table`) and meal foods travel with their
  owner.
- Bookkeeping: `sync_deletion` (pending server DELETEs), `sync_meta` (cursor,
  `catalogue_fetched_at`), `sync_refetch`, `sync_lease`, `sync_apply_guard`.
- Local-only: `verified_food`, `search_cache`, `chat_outbox`, `user` (cached profile).
- **Meal templates are not in drift**: `MealTemplateDao` keeps them as a SharedPreferences
  blob with its own `dirty` flag.
- `SyncStatus`: `synced`, `pending`, `pendingUpdate`, …, `retired` (4, workout exercises
  only).

## 4. Requirements

**Sync bookkeeping**
- DB-R1 A write to a pushed column of a synced table SHALL mark the row dirty by itself,
  through triggers generated from the one list in `sync_triggers.dart`. A new pushed column
  SHALL be added there and nowhere else.
- DB-R2 Deleting a synced row with an id SHALL record a server DELETE in `sync_deletion`,
  pushed or not.
- DB-R3 Every tracked write SHALL bump `local_rev`, so marking a row synced is a
  compare-and-set.
- DB-R4 The sync engine's own writes SHALL go through `AppDatabase.untracked` and SHALL
  never await the network inside it.
- DB-R5 Statuses SHALL be read with `SyncStatus.fromDb`, never `values[i]`.
- DB-R6 "On the server yet" SHALL be asked only via `SyncStatus.isOnServer`; a row SHALL
  never be re-queued by nulling its id.
- DB-R7 Every row's id SHALL be minted on insert (`newSyncId`).
- DB-R8 Enum ordinals SHALL be clamped where they enter the database.
- DB-R9 A server-owned column (trainer targets, `assigned_by_trainer`) SHALL NOT be in
  `sync_triggers.dart`.

**Integrity**
- DB-R10 Foreign keys are not enforced on the device; a DAO that deletes a row SHALL delete
  or move its dependents by hand. A row history references SHALL be retired, never deleted.
- DB-R11 A delete-then-insert that replaces children SHALL run inside one transaction.
- DB-R12 Listings SHALL order by `orderPosition` then `id`.
- DB-R13 A lookup by name SHALL take the oldest row.

**Migrations**
- DB-R14 A schema change SHALL bump `schemaVersion` (`createAll()` runs only in
  `onUpgrade`, so an unbumped version passes every test).
- DB-R15 IF a migration needs a row dirty, THEN it SHALL set `sync_status` itself (drift runs
  `onUpgrade` before `beforeOpen` installs the triggers).
- DB-R16 `clearAllUserData` SHALL clear every user table and the sync cursor.

**Encryption (phones)**
- DB-R17 WHERE the platform is a phone, the database SHALL be SQLCipher-encrypted. The
  encrypted file SHALL appear only by renaming a checked copy; the plaintext source SHALL be
  deleted only on a later start that opened the encrypted file with the stored key. The copy
  SHALL hold the sync lease.
- DB-R18 The background isolate SHALL never migrate, make a key or delete a file.
- DB-R19 Only `SQLITE_NOTADB` SHALL mean "wrong key"; a locked or unreadable file SHALL be
  retried, never replaced. An unreadable key SHALL never delete anything; a fresh start SHALL
  store a new key, read it back, and set the old file aside as `.lost-<time>` before
  re-pulling.
- DB-R20 A build without SQLCipher SHALL never ship after one with it.

**Web**
- DB-R21 WHERE the platform is web, no integer shift of 32 bits or more SHALL be used (it is
  0 under dart2js).

## 5. Invariants
- DB-I1 A `syncStatus` left unchanged is an edit that never leaves the device
  (`docs/sync-account-switch-duplication.md`, `docs/workout-exercise-order.md`).
- DB-I2 Indexing `values[i]` past `retired` once stopped every pull (`docs/sync-architecture.md`).
- DB-I3 `1 << 32` is 0 on the web and stopped browser sync (`docs/text-wrap-check.md`).

## 6. Interfaces
`AppDatabase` (in `sl`), DAOs per table, `AppDatabase.untracked`, `newSyncId`,
`SyncStatus.fromDb/isOnServer`, `connect()` / `AppDatabase(background:)`.

## 7. Non-functional
- File tests run only with `SQLCIPHER_LIB` (CI installs `libsqlcipher1`).
- `build_runner` needs a temporary analyzer upgrade on the locked toolchain
  (`docs/trainer-body-measurements.md` §10).

## 8. Acceptance criteria
- Given a clean row whose pushed column is updated by any DAO, the row reads as
  `pendingUpdate` afterwards (DB-R1).
- Given a pending row deleted locally, a `sync_deletion` row exists for its id (DB-R2).
- Given a stored key that cannot be read, no database file is deleted (DB-R19).

## 9. Open questions
- Q-DB-1 Meal templates live in SharedPreferences with their own `dirty` flag, outside the
  triggers and `local_rev`. Keep that, or move them into drift so they follow DB-R1–R3 like
  every other synced root?

## 10. Sources
`docs/sync-architecture.md`, `docs/device-encryption-and-pinning.md`,
`docs/workout-exercise-order.md`, `docs/sync-dangling-references.md`,
`docs/sync-concurrent-runs.md`, `docs/trainer-body-measurements.md` §6/§10.
