# Device encryption and certificate pinning

Two findings from the November 2026 security review, both rated Low or
Informational, both implemented because the owner decided they should be:

- **FF-SEC-023** (issue #189) — the health database on a phone or desktop was a
  plain SQLite file, and in a browser plain `localStorage`.
- **FF-SEC-027** (issue #190) — the app trusted every certificate authority the
  operating system trusts, so a phone with an extra root installed would hand
  its API traffic to whoever owns that root.

Neither is a bug in the usual sense. Nothing was broken; the app did what it
was written to do. That is exactly why the compiler and the test suite had
nothing to say: both properties are about what an attacker with a particular
foothold can do, and no test was ever written from the attacker's side. The
interesting parts of this document are therefore not "what was wrong" but the
ways each control can hurt the people it protects — a migration that loses
unsynced data, a key that goes missing, a pin set that stops matching — and
how the implementation is shaped so none of those can brick an installed app.

Line references are to the commit that introduced this document.

---

## 1. The database is encrypted at rest (FF-SEC-023)

### 1.1 What it protects against, and what it doesn't

On a phone the database already sat in the app's private directory, which the
OS sandbox protects. Encryption adds protection against someone who gets the
*file* without getting the *running app*: a rooted phone, a forensic image of
the storage, a desktop install where every process of the same user (or an
administrator) can read `AppData`, and any backup that copies files (Android
backup is off; an iOS device backup is not). The review's scenario was a
trainer on a shared Windows PC.

It does **not** protect against malware running as the app, or on a rooted
phone that can read the keystore as well as the file, or against anyone who
can unlock the phone and open the app. The key sits in the same device as the
data; it is guarded by the platform keystore (Android Keystore, iOS Keychain,
macOS Keychain, Windows DPAPI/Credential Locker, libsecret on Linux), and that
is the whole of the protection. That is what MASVS-STORAGE asks for, and it is
what is claimed here, no more.

### 1.2 The pieces

| Piece | Where |
| --- | --- |
| SQLCipher in place of plain SQLite | `pubspec.yaml`: `sqlcipher_flutter_libs: ^0.6.8` replaces `sqlite3_flutter_libs` |
| The one opener every connection goes through | `openAppDatabaseExecutor` in `lib/core/database/encrypted_database.dart:397` |
| The decision, apart from files and keystore | `planDatabaseOpen`, same file, line 87 |
| The copy | `migrateToEncrypted`, line 262 |
| The key | `SecureDatabaseKeyStore`, line 130: 32 random bytes, hex, in `flutter_secure_storage` |
| The app and the WorkManager isolate | `connect({background})` in `app_database_connection_native.dart`; `AppDatabase(background: true)` in `main.dart`'s dispatcher |

`sqlcipher_flutter_libs` 0.6.x is the line that works with the `sqlite3` 2.x
this app already resolves (0.7 is marked end-of-life: from `sqlite3` 3 on, the
same choice is made through build hooks instead). It registers the same plugin
class names as `sqlite3_flutter_libs`, so the two must never both be in the
dependency graph — `pubspec.lock` shows only SQLCipher, and the comment above
the dependency says so for the next person.

`package:sqlite3` loads `libsqlite3.so` on Android by default, which no longer
ships, so `useSqlCipher()` points it at `libsqlcipher.so`. It has to be called
in every isolate that opens the database; drift's own background isolate gets
it through `isolateSetup`. Other platforms need no override.

### 1.3 Two files, not one rewritten in place

The plaintext database is `fittracker.sqlite`, as before. The encrypted one is
`fittracker.encrypted.sqlite`. Using a second name is the decision the rest of
this section leans on: *which files exist tells the next start how far the
last one got*.

| Files on disk | What happened | What the next start does |
| --- | --- | --- |
| plaintext only | an older build, or a migration that failed or was postponed | migrate (in the app, never in the background task) |
| plaintext + `….tmp` | a copy was being made when the app died | delete the `.tmp`, migrate again |
| plaintext + encrypted | the checked copy was swapped in; the original is kept for one more start | open the encrypted file with the stored key, and only then delete the original |
| encrypted only | done | open it |
| neither | a new install | make a key, create an encrypted database |

The encrypted file only ever comes into existence by `rename()` of a copy that
has already been checked, and a rename on one filesystem is atomic. There is
no state in which the name `fittracker.encrypted.sqlite` refers to half a
database. That is the property that makes an interrupted migration harmless:
whatever moment the app is killed at, the files left behind are one of the
rows above, and every row has a safe next step.

### 1.4 The migration

`migrateToEncrypted` does this, on the plaintext file's own connection:

1. Delete any `….tmp` an earlier start left.
2. `ATTACH` a new database at `….tmp` with the key, then `BEGIN EXCLUSIVE`.
3. Inside that transaction, look at `sync_lease_table`. If a sync run holds a
   live lease, roll back and return false: the app opens the plaintext file as
   before and tries again next start. Otherwise take the lease itself.
4. `SELECT sqlcipher_export('enc')` — SQLCipher's own copy of every table,
   index and trigger (the sync triggers come along; drift's `beforeOpen`
   would reinstall them anyway).
5. Copy `user_version`, which is drift's schema version. A copy without it
   would be "created" again on first open, on top of the copied tables.
6. Release the lease *in the copy*, so the encrypted database starts free.
7. Compare `count(*)` of every table between the original and the copy, and
   throw if any differs.
8. `COMMIT`, `DETACH`, open the copy on its own with the key to prove it
   opens, then rename it into place.

The plaintext file is not deleted in that start. It goes (with its
`-journal`/`-wal`/`-shm`) on the *next* start, once the encrypted file has
been opened with the key read back from the keystore — until then it is the
fallback if the key never reached the disk (§1.11). If any step throws, the `.tmp` is deleted, the lease
is released in the plaintext file, the error is logged, and the app opens the
plaintext file exactly as an older build would. The user notices nothing, and
the next start tries again.

**Why the lease.** The WorkManager task (`_backgroundSyncDispatcher`) opens
its own connection from its own isolate, possibly while the app is starting.
`BEGIN EXCLUSIVE` stops it writing *during* the copy, but not after: once the
copy has been made, anything the background run writes to the plaintext file
is written to a file about to be deleted. Every write a sync run makes happens
while it holds the sync lease (`SyncLease.run`, `docs/sync-architecture.md`),
so taking the lease inside the same transaction as the copy closes the gap: a
background run that already had the file open finds the lease taken and stops
with `SyncBusyException`. The lease is taken for ten minutes, not forever, so a
crash between the commit and the rename can't stop the plaintext file syncing
for good; a later migration treats its own holder name as free.

**Why rows that haven't synced are safe.** They are rows, and the copy has
every row. `sync_status`, `local_rev`, `sync_deletion_table`, `sync_refetch`,
the pull cursor in `sync_meta` and the chat outbox are all ordinary tables. The
test `migrates a plaintext install, keeping every row and its state` checks a
pending row survives with its status, and that the sync triggers still mark a
synced row dirty after the move.

**Why it runs on the UI isolate.** The copy is synchronous `package:sqlite3`
work, done once, during the native splash screen (which `main()` holds until
the first frame). Moving it to an isolate would have meant re-applying the
SQLCipher override there and passing results back for a one-off that takes
well under a second for a database of a few megabytes. Flutter's UI isolate is
not Android's main thread, so a slow copy delays the first frame; it does not
trigger an ANR.

### 1.5 The key

A random 256-bit key, made once per install by `Random.secure()`, hex-encoded
and stored under `database_key_v1` with the same `flutter_secure_storage` the
session tokens and the chat private key use (`docs/chat-encryption.md`). It is
handed to SQLCipher as a *raw* key (`PRAGMA key = "x'…'"`), which skips
SQLCipher's 256,000 rounds of PBKDF2: that derivation exists to stretch a
human passphrase, and this key is already random, so it would only add time to
every start.

On iOS the item is stored with `first_unlock_this_device`. *After first unlock*
because the background task may run with the phone locked, and a key readable
only while unlocked would turn every locked background run into a failure.
*This device* because a key must never travel in an iCloud or iTunes backup
beside the data it protects: restoring onto a new phone should give a database
without its key (§1.6), not a database and its key together.

A new key is written, then read back; if the keystore won't keep it, a
device that has no encrypted database yet stays on plaintext (the old
behaviour) rather than encrypt with a key it may not be able to read next
time. A device that already has one never falls back to plaintext (§1.6).

### 1.6 When the key is lost, and when it only looks lost

The database can't be opened without its key, and nothing can bring the key
back. A key is really gone when the keystore is wiped, when an iOS device
backup is restored onto a different phone (the file comes back, the
`this_device` key doesn't), or when the file and key belong to different
installs. The first version of this code handled that — and also treated
three things that merely *look* like a lost key the same way, each of which
would have destroyed a healthy database with unsynced rows in it. A review
found them before release; §1.11 tells that story. The rules now are:

**Only two things mean the key is lost.** The keystore *answered* and had no
key (`absent`), or it had one and SQLite said `SQLITE_NOTADB` — "file is not a
database", which is what SQLCipher reports for a wrong key (`rejected`).
Nothing else counts:

| What happened | What it is | What the app does |
| --- | --- | --- |
| The keystore throws (iOS before first unlock; an Android Keystore fault) | `unreadable` — the key may well still be there | throws `DatabaseUnavailableException`, touches nothing |
| The file is locked (the WorkManager task holds a write lock at start), or any I/O error | `KeyCheck.failed` — says nothing about the key | waits five seconds for the lock like any connection, then throws, touches nothing |
| The keystore answers "no key" | `absent` | starts again (below) |
| `SQLITE_NOTADB` with the key that was read | `rejected` | starts again (below) |

**Starting again never deletes.** In this order:

1. Make a new key, write it, read it back. If that fails, stop: a keystore
   that can't keep a key now can't be trusted to have lost the old one, so
   the app throws and nothing is touched. It does not fall back to a new
   plaintext database.
2. Rename the encrypted file to `fittracker.encrypted.sqlite.lost-<ms>`. It
   is set aside, not deleted: if the old key ever turns up, the data is still
   on the device. Only the two newest such files are kept.
3. If a plaintext file is still there, it is the source of a recent migration
   (§1.4 keeps it for one more start): migrate from it again with the new key.
   Everything it held comes back, unsynced rows included; only what was
   written to the encrypted file since is missing.
4. Otherwise open an empty encrypted database and reset what outside the
   database describes the old one — the exercise and verified-food seed gates
   in SharedPreferences (otherwise the catalogue would never be seeded into
   the new file), `last_pull_timestamp` (so the first start pulls at once) and
   the active-workout pointers (they name rows that no longer exist). With no
   cursor in `sync_meta` the pull asks for the whole account, and everything
   the server holds comes back. Nothing is pushed, because an empty database
   has nothing to push.

**What is lost in case 4: every change that had not reached the server** — a
workout logged offline, an unsent chat message. This is acceptable because the
key is truly gone there (the keystore itself said so, and a new key could be
stored), so the only choices are an app that never opens again or an app that
opens with what the server has; and the old file is still on disk under its
`.lost-` name.

**The cost of refusing to guess.** A keystore that throws on *every* start —
a permanently broken Android Keystore entry — now leaves the app unable to
open its database until the keystore recovers or the user clears the app's
data. That is a deliberate trade: flutter_secure_storage 9 swallows a keystore
initialisation failure and then throws on each read, a state that is usually
transient, and Android backup is off, so a keystore fault is nearly the only
way to reach this code on Android at all. Deleting a database on the most
common, most recoverable fault to spare the rarest one would be the wrong way
round.

**"Unavailable" is retried.** drift's `LazyDatabase` remembers a failed open
for good, so an iOS start before first unlock (a push-launched process) would
have left the database failing until the app was killed. `connect()` returns a
`RetryingLazyDatabase`: drift asks `ensureOpen` before every statement, and
after a `DatabaseUnavailableException` the next statement opens afresh.

**The background task never decides.** In the WorkManager isolate the plan is
never `migrate`, `create` or `startFresh`. It opens the encrypted file with the
key if it can, opens the plaintext file if that is all there is, and otherwise
throws. Two isolates each making a key would encrypt with two different keys,
and a background task moving a database the app has open would pull it from
under the user's hands. The task's run fails and WorkManager tries later.

**No message to the user.** The app says nothing when it starts again. In the
restore case the user is usually signing in on a new phone anyway. It is
logged.

### 1.7 What each platform gets

| Platform | Encrypted? | Notes |
| --- | --- | --- |
| Android | Yes | Precompiled `libsqlcipher.so` from Zetetic's `sqlcipher-android`, loaded by `openCipherOnAndroid`. Key in the Android Keystore. This is the platform that ships today. |
| iOS / macOS | Yes, if SQLCipher is really linked | Through the `SQLCipher` pod. The plugin warns that another pod linking the system SQLite (`firebase_messaging` is one) can make the app load plain SQLite instead. `sqlCipherAvailable()` (`PRAGMA cipher_version`) catches that, and the device then stays on plaintext rather than "encrypt" into a plain file (plain SQLite ignores `PRAGMA key` silently). Before the first iOS release, check `cipher_version` on a device; if it is empty, add `-framework SQLCipher` to *Other Linker Flags*. Not tested on a device. |
| Windows / Linux | Yes | The plugin builds SQLCipher with OpenSSL linked statically; building needs OpenSSL's development files (`choco install openssl`, `apt install libssl-dev`). No CI job builds these targets. |
| Web | **No** | See §1.8. |

One rule follows for every platform, because of the `unavailable` row above: once
a device holds an encrypted database, **a build without SQLCipher cannot open
it** and will not replace it either (that would delete the user's data). It
throws instead. Shipping a build in which SQLCipher silently stopped loading
would therefore stop the app. The check is in the code; the protection against
the regression is to keep `sqlcipher_flutter_libs` and nothing linking plain
SQLite in the graph.

### 1.8 The browser

The web build keeps drift's `WebDatabase` in IndexedDB (`localStorage` until
W1, `docs/web-database-storage.md`), unencrypted. That
is a decision, not an omission. In a browser the key would have to live in the
same origin as the script that reads the data — `localStorage`, IndexedDB, a
non-extractable `CryptoKey` — and anything that can read the data (a script on
the page, someone with the browser profile) can use the key just as well. An
encrypted store with the key beside it is a fake, and the review asked for
none. The real mitigation already exists: signing out empties the database
(`clearAllUserData`, `sign_out.dart`), and the privacy policy should tell
trainers on shared computers to sign out (`docs/legal-compliance-eu-de.md` §4).
Closing a tab without signing out leaves the data; nothing here changes that.

### 1.9 Tests, and what was not run

`test/core/encrypted_database_test.dart` has two halves.

The decision table (`planDatabaseOpen`) is tested everywhere: first start,
migration, the background isolate never migrating or deleting, the encrypted
file winning, lost and wrong keys, an unreadable keystore never being a lost
key, and no SQLCipher. `RetryingLazyDatabase` opening on a later query is
tested there too.

The file half runs against real files in a temporary directory with real
SQLCipher: migration keeping every row and its sync state, the copy refusing
another key, a half-written copy discarded and redone, a crash between rename
and delete, a migration that fails leaving the plaintext file working with its
lease released, a sync run holding the lease postponing the migration, the
background isolate opening plaintext and leaving it alone and opening the
encrypted file with the same key, the plaintext file kept by the migration and
deleted by the next start, a locked file being neither a wrong key nor
touched, a lost key and a wrong key starting an empty database with the old
file set aside (and calling the reset), an unreadable keystore touching
nothing, a keystore that can't store a new key touching nothing, a key that
never reached the disk recovered from the kept plaintext file, only the two
newest set-aside files kept, the background isolate refusing to start again,
and a first start creating an encrypted file. `flutter test` runs on the host VM,
which has only plain SQLite, so these tests load `libsqlcipher` from the system
(`libsqlcipher-dev` on Ubuntu; CI's `web.yml` installs it before `flutter test`)
or from `SQLCIPHER_LIB`, and skip with a message saying so when neither exists.

Not run: the app on a phone. No Android SDK was available, so `flutter build
apk` was not tried, and nothing here has opened a database on Android, iOS,
macOS or Windows. Before release, on an Android phone that has an older build
installed and some unsynced data: install this build, start it, check the data
is there, and check `fittracker.sqlite` is gone and `fittracker.encrypted.sqlite`
does not begin with `SQLite format 3`. The review's own check (`file` on the
database) is the same thing.

### 1.10 The lesson

A security control that touches stored data is a data migration first. The
encryption itself is one pragma; everything difficult here is about the
moments in between — the crash mid-copy, the other isolate with the file
open, the key that can't be read right now versus the key that is gone. The
shape that handles them is the same one every safe migration has: build the
new thing beside the old, check it, switch with one atomic step, and remove the
old only after the new one has been used. A design in which the file is
rewritten in place has a moment in which neither the old nor the new database
exists, and a phone will find that moment.

### 1.11 After the review: three ways the first version deleted a healthy database

The first version of this work passed every test it had and was wrong in the
way that matters most for a migration: it could delete an encrypted database
holding unsynced rows. An independent review found it. Each defect had the
same shape — an *absence of proof* read as *proof of absence* — and none could
have been found by the tests written beside the code, because those tests
shared the code's assumption.

**A busy file counted as a wrong key.** The check that the key opens the file
caught `SqliteException` and returned false. `SQLITE_BUSY` is a
`SqliteException`. The WorkManager task holding a write lock while the user
opened the app was enough: "doesn't open" became "wrong key", "wrong key"
became "lost", and the file was deleted. `checkKey` now returns three answers,
only `SQLITE_NOTADB` (26) is `wrongKey`, and the check sets a busy timeout
like every other connection. The test holds an exclusive lock on the file and
expects an exception and an untouched file.

**A keystore fault counted as a lost key.** On Android a read that threw three
times in 600 ms was "lost". The new key's write would then usually fail too,
and the app opened a new *plaintext* database beside the wreck. Now a throwing
keystore is never a lost key, a new key must be stored and read back before
anything moves, and the old file is renamed, not deleted.

**The key might not be on disk yet.** flutter_secure_storage saves with
`SharedPreferences.Editor.apply()`, which returns before the write reaches
the disk. The first version deleted the plaintext file straight after the
migration; a process killed in that window would start again with an
encrypted file and no key. The plaintext file is now kept until a *later*
start has opened the encrypted file with the key read back from the keystore,
which also means the rename has long since reached the disk (Dart can't fsync
a directory, so waiting a start is the durability step). The price is that
the plaintext copy lives one start longer.

Smaller things from the same review: `sqlCipherAvailable` opened its probe
outside its `try`, so a library that failed to load would have crashed every
start instead of leaving the device on plaintext; and starting fresh left the
active-workout prefs pointing at rows that were gone.

The lesson is narrower than §1.10's and more useful: in recovery code, list
every way the "broken" branch can be reached and ask of each whether it proves
the thing is broken. A `catch` that returns false is a claim that every
exception means the same thing. And a destructive step should need a positive
fact (the keystore said "no key", SQLite said "not a database", a new key was
stored) rather than the failure of an attempt.

---

## 2. The API's certificates are pinned on phones (FF-SEC-027)

### 2.1 What it protects against, and what it doesn't

Without pinning, the app accepts any certificate chain that ends in a root the
phone trusts. That includes roots a user or an organisation installed — a
school's or employer's monitoring profile, a debugging proxy, malware that
talked the user into installing a profile — and any public CA that mis-issues
a certificate for the API's host. Any of those can read and change API traffic,
including the access token. With pinning, the API's connections from a phone
trust only Google Trust Services' root keys.

It does not protect against a compromised phone (an attacker who can patch the
app removes the pin), against Google's own CA mis-issuing, or anything once
the data is on the server. It is MASVS-NETWORK's L2 control, and a defence for
the user on a device someone else administers.

### 2.2 How a pin is enforced in Dart, and why not the obvious way

The review's suggestion — Android's `network_security_config.xml` with a
`<pin-set>` — does nothing for this app. That file configures the platform's
Java/Kotlin networking stack. Flutter's `dart:io` does its own TLS with
BoringSSL and never consults it, so a pin set there would protect only the
plugins that make their own native requests (Firebase), not one API call.

The other obvious way, a check on each connection's certificate chain, is not
possible either: `dart:io` gives a connection only the *leaf* certificate
(`X509Certificate`), never the chain, and pinning the leaf would break every
few weeks when Cloud Run renews it.

So the pin is enforced as a **trust store**. `pinnedSecurityContext`
(`lib/core/network/api_pinning_io.dart:13`) builds a `SecurityContext` with
`withTrustedRoots: false` — no system roots, no user-installed roots — and adds
only the pinned CA certificates. BoringSSL then does its ordinary path
building and validation, and a chain succeeds only if it ends in one of those
keys. That is the guarantee SPKI pinning gives, enforced by the TLS library
instead of by our own code. Each pin still carries its SPKI SHA-256
(`api_pins.dart`), because that is the form a person compares against
`openssl` output or a published list, and `api_pins_test.dart` checks each
certificate in the file carries exactly the key its hash names.

### 2.3 Which keys

The API is `fittracker-api-soav3zyeaa-ey.a.run.app`, a Cloud Run `*.a.run.app`
host. Cloud Run's certificates are issued by Google Trust Services
intermediates (WR2 for RSA, WE1/WE2 for ECDSA) chaining to GTS Root R1 and GTS
Root R4. The pin set is:

| Pin | Key | SPKI SHA-256 (base64) | Role |
| --- | --- | --- | --- |
| GTS Root R1 | RSA 4096 | `hxqRlPTu1bMS/0DITB1SSu0vd4u/8l8TjPgfaAp63Gc=` | current RSA chains |
| GTS Root R4 | ECDSA P-384 | `mEflZT5enoR1FuXLgYYGqnVEoZvmf9c2bVBpiOjYQ0c=` | current ECDSA chains |
| GTS Root R2 | RSA 4096 | `Vfd95BwDeSQo+NUYxVEEIlvkOlWY2SalKK1lPhzOx78=` | backup (RSA) |
| GTS Root R3 | ECDSA P-384 | `QXnt2YHvdHR3tJYmQIr0Paosp6t/nggsEGD4QJZ3Q0g=` | backup (ECDSA) |

All four are valid until 22 June 2036. Roots, not intermediates: Google
rotates its intermediates (WR1 to WR2 happened in 2024), and an intermediate
pin would break on Google's schedule, not ours. Never the leaf. Four
independent keys — all of Google Trust Services' roots — so the set survives Google moving Cloud Run from one root to
another.

**Where they came from.** The task was to read the live chain with
`openssl s_client -showcerts`. That was not possible from the environment this
was built in: its egress proxy refused to connect to the API's host at all
(HTTP 403 on `CONNECT`), and refused `pki.goog` too, so neither the served
chain nor Google's published bundle could be fetched. The certificates come
from the Mozilla root store as shipped by Ubuntu's `ca-certificates` and by
Python's `certifi`, which agree byte for byte. GTS Root R2 is no longer in
either; it comes from the older Mozilla store in three vendored `certifi`
copies on the same machine (pip's and two in the Google Cloud SDK), identical
to each other. The old GlobalSign Root CA that cross-signs R1 is not pinned. **The served chain has not been
checked against the pins.** Before a release, check from any normal network:

```sh
H=fittracker-api-soav3zyeaa-ey.a.run.app
openssl s_client -showcerts -servername $H -connect $H:443 </dev/null 2>/dev/null \
  | grep -E '^ *[0-9] s:|i:'
```

The last issuer must be GTS Root R1, R2, R3 or R4. A chain served with the
GlobalSign cross-sign at the end is fine: BoringSSL stops at the first
certificate it trusts, and the self-signed GTS Root R1 in the pin set is that.

### 2.4 Where it applies

Only on Android and iOS, only over https, and only to `pinnedApiHost`
(`pinsApplyTo`, `api_pins.dart:154`).

- **Not on the web.** The browser does TLS and gives a page no hook into it.
- **Not on desktop.** The console's desktop users are trainers at a
  workstation, which is exactly where a company proxy re-signs TLS; a pin
  there would turn a corporate network into a broken console. The threat the
  pin answers is the phone with an unexpected root.
- **Not on any other host.** A build pointed at a local API
  (`--dart-define=FORGE_API_URL=http://127.0.0.1:5080/`, or https to
  localhost) is not pinned, so development works as before. R2's presigned
  URLs, RevenueCat, Firebase, Stripe and OpenFoodFacts are never pinned: they
  are different companies' certificates, and none of their requests go through
  the API's client.

Every API request already goes through one place: `sharedHttpAdapter`
(`docs/mobile-data-usage.md` §10), the connection pool every `ApiClient` and
`AccessProvider`'s status check uses. Its `HttpClient` now comes from
`newApiHttpClient`, which is the pinned one when `pinsApplyTo` says so. The
other Dios in the app (`ChatAttachmentTransfer`, `CatalogueImages`, the food
APIs) talk to other hosts and keep their own clients.

**SignalR** needed two more hooks, because `signalr_hub` makes its own clients.
The WebSocket goes through `HttpConnectionOptions.webSocketChannelFactory`
(`apiWebSocketFactory`), which opens it with the pinned `HttpClient`. The
negotiate request, and the long-polling and server-sent-events fallbacks, use
`package:http`'s `Client()`, which signalr_hub creates itself; the connection's
`start()` therefore runs inside `withApiHttp`, which is `package:http`'s own
`runWithClient` and makes every `Client()` created inside it the pinned one.
That zone reaches the hub's message callbacks too, so any `package:http`
client created there would be pinned as well; nothing in the app creates one.
`http` and `web_socket_channel` were already in the graph through
signalr_hub and are now declared, because this code imports them.

### 2.5 Adding a pin before the CA changes

A pin set that no longer matches the served chain breaks **every installed
build** at once: each API request fails the handshake, the app looks offline,
and only an update from the store fixes it. Users who don't update stay
broken. There is no remote kill switch, deliberately: anything that can switch
pinning off from the network can be used by the attacker pinning is meant to
stop. So pins are changed ahead of the CA, never after it.

To add a key:

1. Get the new CA certificate from the CA itself (for Google,
   <https://pki.goog/repository/>), or from the served chain once it is live
   on another Google host.
2. Compute its SPKI hash:
   `openssl x509 -in new.pem -pubkey -noout | openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | base64`
3. Add an `ApiPin(name, hash, pem)` to `apiPins`. Keep the old ones.
4. Run `flutter test test/core/api_pins_test.dart`: it fails if the PEM's key
   doesn't match the hash, or if the certificate expires before the review date.
5. Ship the build, and wait until nearly everyone has updated before the
   server's chain moves. Remove an old pin only once no supported build needs
   it.

If the API moves to another host (a custom domain such as `api.forgeform.de`)
or another CA, `pinnedApiHost` moves with it in the same change; a test fails
if production's default address and the pinned host disagree.

**The review date.** `pinsReviewBy` is 1 November 2027, and
`api_pins_test.dart` fails from that day. That is meant: it is the reminder to
re-run the `openssl` check in §2.3 and move the date on a year. Failing CI on a
date is unusual; a pin set nobody looks at until it breaks every phone is
worse.

### 2.6 Tests

`test/core/api_pins_test.dart`:

- `pinsApplyTo`: production on a phone is pinned; the same host on the web or
  desktop is not; local and review APIs (http, https to localhost, the
  emulator's `10.0.2.2`) are not; R2, RevenueCat, OpenFoodFacts and FCM are
  not; and the pinned host is the default production address.
- The pin set: at least two distinct keys; each certificate's SPKI hashes to
  the value recorded beside it (read with a small DER walker in the test); each
  is self-signed and outlives the review date; the review date hasn't passed.
- A real TLS handshake against a local `HttpServer.bindSecure`, with
  certificates generated for the test (`test/core/pinning_fixtures/`, a test
  root and an "interceptor" root, each with a `localhost` leaf, valid for a
  century; their private keys are test material and protect nothing): a chain
  ending in the pinned root succeeds, so does a root → intermediate → leaf
  chain with only the root pinned (the shape Cloud Run serves), a chain ending in any other root fails
  with `HandshakeException`, and the production pins refuse a certificate
  Google didn't issue.

Not run: a phone with a proxy CA installed (the review's own verification).
Do that once before release: install a mitmproxy or Charles root on an
Android test phone, start the app, and see that the API's requests fail while
the rest of the phone's traffic goes through the proxy.

### 2.7 The lesson

A pin is a promise about the future made by every installed copy of the app,
and only the server side can change. That is why the useful questions were not
"how do I pin" but "what will the server present in two years" and "what does
a user see when the answer was wrong". Pin what changes least (a root key),
pin more than one, put the date on which someone must look again into the
suite, and make the bypasses — the dev host, other hosts, other platforms —
explicit decisions in one function rather than accidents of which client a
request happened to use.
