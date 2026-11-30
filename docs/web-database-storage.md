# The browser database: why the web app couldn't keep its own data

A walkthrough of blocker W1, written to be read on its own. In a fresh browser
profile the web app could not hold on to anything: a client with a week of
meals, weigh-ins and sessions on the server saw an empty dashboard, a new
user's first plan failed with a raw `QuotaExceededError`, an iPhone user's plan
and that day's finished workout never appeared, and after a reload the 7,140
bundled foods were gone while the app believed it had already loaded them.

Four symptoms, one cause. Line references are to the commit that introduced
this document.

---

## 1. Where the browser kept the database

On a phone the database is a file. In a browser, drift's legacy web backend
(`package:drift/web.dart`) runs SQLite compiled to WebAssembly (sql.js) *in
memory*, and after every write it exports the **whole database** as one byte
array and hands it to a `DriftWebStorage` to keep.

`app_database_connection_web.dart` used the one-argument constructor:

```dart
WebDatabase('fittracker_db')
```

and that constructor's storage is `localStorage`. The bytes are turned into a
Latin-1 string and written under `moor_db_str_fittracker_db`.

`localStorage` holds about 5 million characters per origin, and the same space
also holds the sign-in tokens (`flutter_secure_storage`) and every
`shared_preferences` key. Measured in Chromium against the built bundle, the
database right after the seeds is **5.28 MB**: 873 built-in exercises plus
7,140 verified foods, each with its micronutrient blob. That is more than the
whole of `localStorage` before a single meal is logged.

So the first write that pushed the database over the quota failed, and so did
every write after it.

## 2. Why it showed up as four different bugs

Drift saves the database in two places, and they fail differently
(`drift-2.28.1/lib/src/web/web_db.dart`):

| Write | How the save is made | What a quota failure does |
|---|---|---|
| A single `insert`/`update`/`delete` outside a transaction | `_handlePotentialUpdate` **awaits** `storage.store(...)` | The exception reaches the caller |
| A transaction or batch | the `isInTransaction` setter calls `_storeDb()` **without awaiting it** | The exception goes to the zone as an unhandled error; the caller sees success |

In both cases the in-memory database already holds the change. Only the copy
that survives a reload is missing.

- **The foods after a reload.** The verified-food seed is one batch. The save
  failed with nobody listening, the batch "succeeded", and the seed set its
  prefs gate (`verified_foods_seed_version` = 3). The gate lives in
  `shared_preferences`, a small key that still fit. After a reload the database
  came back from the last copy that fit (1.66 MB, from before the seed), and
  the gate said there was nothing to do. It never tried again.
- **Tobias's plan.** Creating a plan does single inserts, so the awaited save
  threw `QuotaExceededError` straight into the plan wizard. The wizard put
  `e.toString()` into its snackbar.
- **Robert's empty dashboard, Lena's missing plan and workout.** A pull
  into a database already over the quota either stopped at its first write
  made outside a transaction, which threw, or seemed to work until the next
  reload brought back a copy older than all of it. Either way the rows never
  stayed. Safari's `localStorage` limit is also about 5 MB, so the
  iPhone was no different.

Nothing in the build, analyzer or test suite could see any of this. `flutter
test` runs on the VM with `NativeDatabase`, which writes a file. The E2E suite
boots the app signed-out and checks only network hosts. Nothing ran a browser
long enough to fill the store, and nothing reloaded one. The quota is a fact
about a browser, so only a browser shows it.

## 3. The fix

### 3.1 IndexedDB, with the old copy moved over and removed

`connect()` now builds the database on drift's IndexedDB storage:

```dart
final inIndexedDb = await DriftWebStorage.supportsIndexedDb();
return WebDatabase.withStorage(
  inIndexedDb ? DriftWebStorage.indexedDb(_name) : DriftWebStorage(_name),
  setup: inIndexedDb ? (_) => /* remove the localStorage copy */ : null,
);
```

IndexedDB's quota is a share of the disk, not a fixed 5 MB, and it stores the
bytes as a `Blob` rather than a string twice their size.

Three details matter:

- **Existing browsers keep their data.** `DriftWebStorage.indexedDb` defaults
  to `migrateFromLocalStorage: true`. The first time it creates its object
  store it reads `moor_db_str_fittracker_db` and stores it in IndexedDB. Rows
  that never left the device, such as a meal logged offline, therefore survive
  the upgrade.
- **The old copy is deleted once it has been moved.** Drift copies it and
  leaves it in place. Left there, it would keep `localStorage` nearly full, and
  the sign-in tokens and prefs still live there. `setup` runs after the store
  is open (`_WebDelegate.open`: `storage.open()` and its migration, then
  `restore()`, then `setup`), so the removal never races the copy. It also runs
  after each save, where `removeItem` on a missing key does nothing.
- **The schema version comes from the file now.** The `localStorage` storage
  kept the version in a key of its own, `moor_db_version_fittracker_db`. The
  IndexedDB storage reads `PRAGMA user_version` from the database. Drift has
  always written both, so the migrated file carries its own version. If the
  last save before the upgrade failed, the version key and the stored bytes
  could disagree. The file's own version can't.

Where IndexedDB is missing (very old browsers, some locked-down profiles) it
falls back to `localStorage`, which is the old behaviour. Nothing better exists
there, and the fallback never deletes anything.

### 3.2 The food seed asks the table, not only its gate

`seedVerifiedFoodsIfNeeded` returned as soon as its prefs gate said "done". A
gate in one store that vouches for data in another can go wrong in exactly this
way: the two stores fail apart from each other. The gate now passes only if the
table also holds a row (`_hasAnyFood`, one `LIMIT 1` read on start).
Browsers already caught in the broken state, with the gate set and no foods,
seed again on their next start. `test/seed/verified_food_seed_test.dart` pins
this rule. It fails without the change.

The exercise seed keeps its gate as it is. It runs before anything else writes
and is small, so its save fit even in `localStorage`. A non-empty exercise
table would also prove nothing, because user-made exercises live there too.

### 3.3 No raw exception in the plan editors

The plan wizard (`create_view.dart`) and the workout editor
(`edit_single_view.dart`) showed `saveFailed(e.toString())`. CLAUDE.md asks for
recoverable, plain errors, never a raw exception. Both now log the error with
its stack and show `somethingWentWrongRetry`. The `saveFailed` string had no
other callers and was removed from both ARB files.

## 4. How it was checked

`flutter build web --release --no-web-resources-cdn`, served by
`e2e/tools/serve-web.mjs`, driven by Playwright in Chromium. The database was
read straight out of IndexedDB and opened with the bundle's own sql.js:

| Scenario | Before | After |
|---|---|---|
| Fresh profile (iPhone 13 viewport), start, reload | gate = 3, `localStorage` copy 1.66 MB, no foods | 5.28 MB in IndexedDB, 7,140 foods, 873 exercises, version 51, after the reload too |
| An old browser: database in `localStorage` with a marker table and no foods, gate = 3 | (the reported state) | marker table present in IndexedDB (the old database was migrated, not replaced), 7,140 foods seeded again, both `moor_db_*` keys gone from `localStorage` |

Not checked: real Safari/WebKit (only Chromium is installed here), and the
signed-in pull against an API. Neither is a separate path. The pull writes
through the same `connect()`, and the save that failed was the storage's, not
the pull's.

## 5. What it leaves behind

- **The browser database lives in IndexedDB.** Anything that reasons about
  web storage (`docs/legal-compliance-eu-de.md` §4, the privacy policy,
  `docs/device-encryption-and-pinning.md` §1.8) should say IndexedDB.
  `localStorage` holds only tokens and prefs.
- **A gate kept in one store must not vouch for data in another.** If the data
  can be lost without the gate, the gate checks the data.
- **A web save inside a transaction still fails silently.** That is drift's
  legacy backend, now in bugfix-only mode. On IndexedDB a full quota is far
  away, but the real fix is drift's WASM backend (`package:drift/wasm.dart`,
  OPFS or IndexedDB, in a worker), which writes pages rather than the whole
  file. It needs `sqlite3.wasm` and `drift_worker.js` served beside the bundle,
  and the CSP and E2E host checks updated. `docs/startup-performance.md` §4
  already lists it. Measure a large account first.
- **Test a web storage change by reloading.** An in-memory database answers
  every query correctly until the page is reloaded.
