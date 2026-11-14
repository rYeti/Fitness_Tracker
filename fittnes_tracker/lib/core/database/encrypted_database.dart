import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import '../utils/app_logger.dart';

/// The database every build before encryption wrote, and the one a device
/// keeps using when it can't encrypt (no SQLCipher, no keystore).
const plaintextDatabaseName = 'fittracker.sqlite';

/// The SQLCipher database. A different name, not the same file rewritten, so
/// which of the two a device holds says how far a migration got: the
/// encrypted file only ever appears by an atomic rename of a copy that was
/// already checked. docs/device-encryption-and-pinning.md §1.
const encryptedDatabaseName = 'fittracker.encrypted.sqlite';

/// What reading the database key from the keystore found.
enum DatabaseKeyState {
  present,
  absent,

  /// The keystore threw. On iOS that is a locked phone that hasn't been
  /// unlocked since boot, which passes; it is not a lost key.
  unreadable,

  /// A key was read and SQLite said the file is not a database with it
  /// (`SQLITE_NOTADB`). Nothing else counts: a locked or unreadable file says
  /// nothing about the key.
  rejected,
}

/// What opening the encrypted file with a key found.
enum KeyCheck {
  opens,

  /// `SQLITE_NOTADB`: this key does not decrypt this file.
  wrongKey,

  /// Anything else — busy, locked, I/O, can't open. Try again later; never a
  /// reason to touch the file.
  failed,
}

/// What this start does with the database files.
enum DatabaseOpenPlan {
  /// Open the plaintext file as every build before encryption did.
  plaintext,

  /// Open the encrypted file with the key that was read.
  encrypted,

  /// Copy the plaintext file into an encrypted one, then open that.
  migrate,

  /// A first start: make a key and an empty encrypted database.
  create,

  /// The encrypted file exists and the keystore answered that it has no key
  /// for it (or one SQLite says is wrong): store a new key and read it back,
  /// *then* set the file aside (renamed, never deleted) and start again — from
  /// the plaintext file if a recent migration left one, otherwise empty, for
  /// the pull to refill. If the new key can't be stored, nothing is touched.
  startFresh,

  /// Nothing can be opened right now without destroying something; throw and
  /// let a later start (in the foreground, or once the phone is unlocked) try.
  unavailable,
}

/// The whole decision, apart from the files and the keystore, so it can be
/// tested on its own.
///
/// [foreground] is false for the WorkManager isolate: it never migrates,
/// never makes a key (two isolates making one at once would each encrypt with
/// their own) and never moves a database, because the app may have the same
/// file open.
///
/// A keystore that *throws* is never a lost key, on any platform: on iOS it is
/// a phone not unlocked since boot, on Android a keystore fault that is often
/// transient. The key may well still be there, so the file is left alone.
DatabaseOpenPlan planDatabaseOpen({
  required bool cipherAvailable,
  required bool plaintextExists,
  required bool encryptedExists,
  required DatabaseKeyState key,
  required bool foreground,
}) {
  if (!cipherAvailable) {
    // A build that can't read the encrypted file must not replace it either.
    return encryptedExists
        ? DatabaseOpenPlan.unavailable
        : DatabaseOpenPlan.plaintext;
  }
  if (encryptedExists) {
    return switch (key) {
      DatabaseKeyState.present => DatabaseOpenPlan.encrypted,
      DatabaseKeyState.absent || DatabaseKeyState.rejected =>
        foreground ? DatabaseOpenPlan.startFresh : DatabaseOpenPlan.unavailable,
      DatabaseKeyState.unreadable => DatabaseOpenPlan.unavailable,
    };
  }
  // No encrypted file. Anything that can't keep a key keeps today's file and
  // tries again next start.
  if (!foreground || key == DatabaseKeyState.unreadable) {
    return DatabaseOpenPlan.plaintext;
  }
  return plaintextExists ? DatabaseOpenPlan.migrate : DatabaseOpenPlan.create;
}

/// Where the database key lives.
abstract interface class DatabaseKeyStore {
  /// The key, null when there is none. Throws when the keystore can't be read.
  Future<String?> read();
  Future<void> write(String key);
}

/// The key in the platform keystore, through the same `flutter_secure_storage`
/// the session tokens and the chat key use.
///
/// iOS: `first_unlock_this_device` — readable by a background task once the
/// phone has been unlocked since boot, and never copied to another device by
/// a backup (a restored database then has no key, which is §1's start-fresh
/// path, rather than a key travelling beside the data it protects).
class SecureDatabaseKeyStore implements DatabaseKeyStore {
  const SecureDatabaseKeyStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _keyName = 'database_key_v1';

  @override
  Future<String?> read() async {
    // A keystore can fail once and answer the next time; only a read that
    // keeps failing reaches the caller as unreadable.
    for (var attempt = 0; ; attempt++) {
      try {
        return await _storage.read(key: _keyName);
      } catch (_) {
        if (attempt >= 2) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  }

  @override
  Future<void> write(String key) => _storage.write(key: _keyName, value: key);
}

/// Thrown by the opener when the database can't be opened this start.
class DatabaseUnavailableException implements Exception {
  const DatabaseUnavailableException(this.reason);
  final String reason;

  @override
  String toString() => 'Database unavailable: $reason';
}

/// Points `package:sqlite3` at SQLCipher. Android loads `libsqlite3.so` by
/// default, which no longer ships; every isolate that opens the database
/// calls this first (the plugin's other platforms need nothing).
void useSqlCipher() {
  open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
}

/// Whether the loaded library is SQLCipher. Plain SQLite ignores `PRAGMA key`
/// without an error, so without this check a build that lost SQLCipher would
/// "encrypt" into a plaintext file.
bool sqlCipherAvailable() {
  Database? db;
  try {
    // Inside the try: a library that fails to load must leave the device on
    // plaintext, not crash every start.
    db = sqlite3.openInMemory();
    final rows = db.select('PRAGMA cipher_version;');
    return rows.isNotEmpty && '${rows.first.values.first}'.isNotEmpty;
  } catch (_) {
    return false;
  } finally {
    db?.dispose();
  }
}

/// A new random 256-bit key, hex-encoded. It is used as a raw key (`x'…'`),
/// so SQLCipher skips its 256 000 rounds of PBKDF2 on every open: the key is
/// already random, and a passphrase derivation would only slow the start.
String newDatabaseKey() {
  final random = Random.secure();
  return List.generate(
    32,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Must be the first statement on a connection to the encrypted file.
String keyPragma(String key) => "PRAGMA key = \"x'$key'\";";

/// Whether [path] opens with [key]: SQLCipher only finds out on the first read.
///
/// Only `SQLITE_NOTADB` (26) means the key is wrong. The WorkManager isolate
/// may hold a write lock when the app starts, so the check waits for it like
/// every other connection ([busyTimeout]); a lock it still can't get, or any
/// other error, is [KeyCheck.failed] — which once read as "wrong key" and
/// deleted a healthy database.
KeyCheck checkKey(
  String path,
  String key, {
  Duration busyTimeout = const Duration(seconds: 5),
}) {
  Database? db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
    db.execute('PRAGMA busy_timeout = ${busyTimeout.inMilliseconds};');
    db.execute(keyPragma(key));
    db.select('SELECT count(*) FROM sqlite_master;');
    return KeyCheck.opens;
  } on SqliteException catch (e) {
    return (e.extendedResultCode & 0xff) == _sqliteNotADb
        ? KeyCheck.wrongKey
        : KeyCheck.failed;
  } catch (_) {
    return KeyCheck.failed;
  } finally {
    db?.dispose();
  }
}

const _sqliteNotADb = 26;

/// Deletes a database file and whatever SQLite left beside it.
void deleteDatabaseFiles(String path) {
  for (final suffix in const ['', '-journal', '-wal', '-shm']) {
    final file = File('$path$suffix');
    if (file.existsSync()) file.deleteSync();
  }
}

/// Who holds `sync_lease_table` while the copy is made. See [migrateToEncrypted].
const migrationLeaseHolder = 'database-encryption';

/// Copies [plaintextPath] into a new encrypted database at [encryptedPath].
///
/// Returns false, changing nothing, when a sync run holds the lease (the app
/// tries again next start). Throws when anything else fails; the plaintext
/// file is untouched either way, and only a checked copy is ever renamed into
/// place.
///
/// The copy is made inside an exclusive transaction on the plaintext file, so
/// no other connection writes while it is read, and the same transaction takes
/// the sync lease in the plaintext file: the WorkManager isolate may already
/// have that file open, and once the copy exists anything it wrote there would
/// be lost with the file. Holding the lease makes such a run stop at
/// `SyncLease.run` instead (it only writes while it holds one).
bool migrateToEncrypted({
  required String plaintextPath,
  required String encryptedPath,
  required String key,
}) {
  final tmpPath = '$encryptedPath.tmp';
  deleteDatabaseFiles(tmpPath); // a copy an earlier start didn't finish

  final db = sqlite3.open(plaintextPath);
  var leaseTaken = false;
  try {
    db.execute('PRAGMA busy_timeout = 5000;');
    db.execute("ATTACH DATABASE ? AS enc KEY ?;", [tmpPath, "x'$key'"]);
    db.execute('BEGIN EXCLUSIVE;');
    try {
      final hasLease =
          db
              .select(
                "SELECT 1 FROM main.sqlite_master "
                "WHERE type = 'table' AND name = 'sync_lease_table';",
              )
              .isNotEmpty;
      if (hasLease) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final held = db.select(
          'SELECT 1 FROM main.sync_lease_table WHERE id = 1 '
          'AND holder IS NOT NULL AND holder != ? AND expires_at >= ?;',
          [migrationLeaseHolder, now],
        );
        if (held.isNotEmpty) {
          db.execute('ROLLBACK;');
          return false;
        }
        // Ten minutes, not forever: a crash between here and the rename
        // must not stop the plaintext file syncing for good.
        db.execute(
          'INSERT INTO main.sync_lease_table (id, holder, expires_at) '
          'VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET '
          'holder = excluded.holder, expires_at = excluded.expires_at;',
          [
            migrationLeaseHolder,
            now + const Duration(minutes: 10).inMilliseconds,
          ],
        );
        leaseTaken = true;
      }

      db.select("SELECT sqlcipher_export('enc');");
      // drift reads its schema version from user_version: a copy without it
      // would be "created" again on open, over the copied tables.
      final version = db.select('PRAGMA main.user_version;').first.values.first;
      db.execute('PRAGMA enc.user_version = $version;');
      if (hasLease) {
        db.execute(
          'UPDATE enc.sync_lease_table SET holder = NULL, expires_at = 0;',
        );
      }

      final tables = db.select(
        "SELECT name FROM main.sqlite_master "
        "WHERE type = 'table' AND name NOT LIKE 'sqlite_%';",
      );
      for (final row in tables) {
        final name = '"${(row['name'] as String).replaceAll('"', '""')}"';
        final plain = db.select('SELECT count(*) FROM main.$name;');
        final copy = db.select('SELECT count(*) FROM enc.$name;');
        if (plain.first.values.first != copy.first.values.first) {
          throw StateError('Row counts differ in $name after the copy');
        }
      }
      db.execute('COMMIT;');
    } catch (_) {
      if (!db.autocommit) db.execute('ROLLBACK;');
      leaseTaken = false; // rolled back with everything else
      rethrow;
    }
    db.execute('DETACH DATABASE enc;');

    if (checkKey(tmpPath, key) != KeyCheck.opens) {
      throw StateError('The encrypted copy does not open with its key');
    }
    File(tmpPath).renameSync(encryptedPath);
    leaseTaken = false; // the plaintext file is about to go
    return true;
  } catch (_) {
    deleteDatabaseFiles(tmpPath);
    rethrow;
  } finally {
    if (leaseTaken) {
      // The copy was not swapped in: the plaintext file stays the database,
      // so it must be able to sync again at once.
      try {
        db.execute(
          'UPDATE main.sync_lease_table SET holder = NULL, expires_at = 0 '
          'WHERE id = 1 AND holder = ?;',
          [migrationLeaseHolder],
        );
      } catch (_) {}
    }
    db.dispose();
  }
}

/// How drift opens a database file: [key] null for the plaintext one.
typedef DatabaseFileOpener = QueryExecutor Function(File file, String? key);

/// The app's own opener: drift's background isolate, SQLCipher in it, the key
/// first, then the busy timeout the WorkManager isolate needs.
QueryExecutor openDatabaseFileInBackground(File file, String? key) =>
    NativeDatabase.createInBackground(
      file,
      isolateSetup: useSqlCipher,
      setup: (db) => configureConnection(db, key),
    );

/// What every connection runs before anything else.
///
/// The busy timeout: the WorkManager task opens a second connection to this
/// same file from its own isolate. SQLite lets only one connection write at a
/// time, and its default is to fail a write that finds the file locked rather
/// than wait — so a save made while the background sync held a transaction
/// threw "database is locked". Waiting up to five seconds covers any
/// transaction this app runs.
void configureConnection(Database db, String? key) {
  if (key != null) db.execute(keyPragma(key));
  db.execute('PRAGMA busy_timeout = 5000;');
}

/// Opens the app's database in [directory] — the one path every connection
/// the app makes goes through (the app at start, and the WorkManager isolate).
///
/// [onStartedFresh] runs after a lost key replaced the database with an empty
/// one, so whatever outside the database describes its contents (the seed
/// gates and the active-workout pointers in SharedPreferences) can be reset.
/// [cipherAvailable], [openFile] and [busyTimeout] are for tests.
Future<QueryExecutor> openAppDatabaseExecutor({
  required Directory directory,
  required DatabaseKeyStore keys,
  required bool foreground,
  Future<void> Function()? onStartedFresh,
  bool Function()? cipherAvailable,
  DatabaseFileOpener openFile = openDatabaseFileInBackground,
  Duration busyTimeout = const Duration(seconds: 5),
}) async {
  final plain = File(
    '${directory.path}${Platform.pathSeparator}$plaintextDatabaseName',
  );
  final encrypted = File(
    '${directory.path}${Platform.pathSeparator}$encryptedDatabaseName',
  );

  useSqlCipher();
  final cipher = (cipherAvailable ?? sqlCipherAvailable)();

  String? key;
  DatabaseKeyState keyState;
  try {
    key = await keys.read();
    keyState = key == null ? DatabaseKeyState.absent : DatabaseKeyState.present;
  } catch (e) {
    AppLogger.w('Database key unreadable: $e');
    keyState = DatabaseKeyState.unreadable;
  }

  DatabaseOpenPlan plan() => planDatabaseOpen(
    cipherAvailable: cipher,
    plaintextExists: plain.existsSync(),
    encryptedExists: encrypted.existsSync(),
    key: keyState,
    foreground: foreground,
  );

  var decided = plan();
  if (decided == DatabaseOpenPlan.encrypted) {
    switch (checkKey(encrypted.path, key!, busyTimeout: busyTimeout)) {
      case KeyCheck.opens:
        break;
      case KeyCheck.wrongKey:
        keyState = DatabaseKeyState.rejected;
        decided = plan();
      case KeyCheck.failed:
        decided = DatabaseOpenPlan.unavailable;
    }
  }

  switch (decided) {
    case DatabaseOpenPlan.plaintext:
      return openFile(plain, null);

    case DatabaseOpenPlan.unavailable:
      throw DatabaseUnavailableException(
        'cipher: $cipher, key: ${keyState.name}, foreground: $foreground',
      );

    case DatabaseOpenPlan.encrypted:
      // The plaintext file a migration copied from is kept until a later
      // start has opened the encrypted file with the key read back from the
      // keystore — this one. Until then it is the fallback if the key never
      // reached the disk (flutter_secure_storage writes it asynchronously).
      if (foreground && plain.existsSync()) deleteDatabaseFiles(plain.path);
      return openFile(encrypted, key);

    case DatabaseOpenPlan.startFresh:
      // The new key first: a keystore that can't keep one now can't be
      // trusted to have lost the old one either, so nothing is touched.
      final fresh = await _storeNewKey(keys);
      if (fresh == null) {
        throw const DatabaseUnavailableException('no key could be stored');
      }
      AppLogger.w(
        'Database key lost (${keyState.name}); setting the file aside',
      );
      setAsideLostDatabase(encrypted.path);
      if (plain.existsSync()) {
        // A recent migration's source: what it held comes back, and only
        // what was written to the encrypted file since is missing.
        return _migrate(plain, encrypted, fresh, openFile);
      }
      await onStartedFresh?.call();
      return openFile(encrypted, fresh);

    case DatabaseOpenPlan.create:
      final created = key ?? await _storeNewKey(keys);
      return created == null
          ? openFile(plain, null)
          : openFile(encrypted, created);

    case DatabaseOpenPlan.migrate:
      final migrationKey = key ?? await _storeNewKey(keys);
      if (migrationKey == null) return openFile(plain, null);
      return _migrate(plain, encrypted, migrationKey, openFile);
  }
}

QueryExecutor _migrate(
  File plain,
  File encrypted,
  String key,
  DatabaseFileOpener openFile,
) {
  try {
    final done = migrateToEncrypted(
      plaintextPath: plain.path,
      encryptedPath: encrypted.path,
      key: key,
    );
    if (!done) return openFile(plain, null);
  } catch (e, st) {
    AppLogger.e('Database encryption failed; staying on plaintext', e, st);
    return openFile(plain, null);
  }
  // The plaintext file stays until the next start (see the encrypted case).
  return openFile(encrypted, key);
}

/// How many set-aside databases are kept; older ones are deleted.
const keptLostDatabases = 2;

/// Renames a database whose key is gone to `<path>.lost-<ms since epoch>`
/// (with its journal), instead of deleting it: if the key turns up again —
/// a keystore that recovers — the data is still on the device. Only the
/// [keptLostDatabases] newest are kept, so a device that keeps losing its key
/// doesn't fill up.
void setAsideLostDatabase(String path) {
  final stamp = DateTime.now().millisecondsSinceEpoch;
  for (final suffix in const ['', '-journal', '-wal', '-shm']) {
    final file = File('$path$suffix');
    if (file.existsSync()) file.renameSync('$path.lost-$stamp$suffix');
  }
  final dir = File(path).parent;
  final prefix = '${File(path).uri.pathSegments.last}.lost-';
  final lost =
      dir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.startsWith(prefix))
          .map((n) => n.substring(prefix.length))
          .where((s) => int.tryParse(s) != null)
          .map(int.parse)
          .toList()
        ..sort();
  for (final old in lost.take(max(0, lost.length - keptLostDatabases))) {
    deleteDatabaseFiles('$path.lost-$old');
  }
}

/// Makes a key, stores it and reads it back, or null when the keystore won't
/// keep it.
Future<String?> _storeNewKey(DatabaseKeyStore keys) async {
  final key = newDatabaseKey();
  try {
    await keys.write(key);
    if (await keys.read() == key) return key;
  } catch (e) {
    AppLogger.w('Database key could not be stored: $e');
  }
  return null;
}

/// A [LazyDatabase] that tries again after [DatabaseUnavailableException].
///
/// drift's `LazyDatabase` keeps a failed open forever, so an iOS start before
/// first unlock (a push-launched app, say) would leave the database failing
/// until the app was killed. drift asks [ensureOpen] before every statement,
/// so replacing the inner `LazyDatabase` after that one failure is enough for
/// the next query to open it afresh. Any other failure stays as drift has it.
class RetryingLazyDatabase extends QueryExecutor {
  RetryingLazyDatabase(this._opener) : _current = LazyDatabase(_opener);

  final DatabaseOpener _opener;
  LazyDatabase _current;

  @override
  SqlDialect get dialect => SqlDialect.sqlite;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) async {
    final attempt = _current;
    try {
      return await attempt.ensureOpen(user);
    } on DatabaseUnavailableException {
      if (identical(_current, attempt)) _current = LazyDatabase(_opener);
      rethrow;
    }
  }

  @override
  QueryExecutor beginExclusive() => _current.beginExclusive();

  @override
  TransactionExecutor beginTransaction() => _current.beginTransaction();

  @override
  Future<void> runBatched(BatchedStatements statements) =>
      _current.runBatched(statements);

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) =>
      _current.runCustom(statement, args);

  @override
  Future<int> runDelete(String statement, List<Object?> args) =>
      _current.runDelete(statement, args);

  @override
  Future<int> runInsert(String statement, List<Object?> args) =>
      _current.runInsert(statement, args);

  @override
  Future<List<Map<String, Object?>>> runSelect(
    String statement,
    List<Object?> args,
  ) => _current.runSelect(statement, args);

  @override
  Future<int> runUpdate(String statement, List<Object?> args) =>
      _current.runUpdate(statement, args);

  @override
  Future<void> close() => _current.close();
}
