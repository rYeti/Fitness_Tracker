import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/database/encrypted_database.dart';

/// docs/device-encryption-and-pinning.md §1.
///
/// The decision is tested on its own everywhere. The file half needs SQLCipher
/// on the test host: `libsqlcipher1` on Ubuntu (CI installs it), or a path in
/// `SQLCIPHER_LIB`. Without it those tests are skipped, and say so.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Before anything opens SQLite: package:sqlite3 binds the library once.
  final cipherLib = _loadSqlCipher();
  if (cipherLib != null) {
    open.overrideFor(OperatingSystem.linux, () => cipherLib);
  }

  group('planDatabaseOpen', () {
    DatabaseOpenPlan plan({
      bool cipher = true,
      bool plain = false,
      bool encrypted = false,
      DatabaseKeyState key = DatabaseKeyState.absent,
      bool foreground = true,
      bool unreadableIsLost = true,
    }) => planDatabaseOpen(
      cipherAvailable: cipher,
      plaintextExists: plain,
      encryptedExists: encrypted,
      key: key,
      foreground: foreground,
      unreadableKeyIsLost: unreadableIsLost,
    );

    test('a first start creates an encrypted database', () {
      expect(plan(), DatabaseOpenPlan.create);
    });

    test('an existing plaintext database is migrated in the foreground', () {
      expect(plan(plain: true), DatabaseOpenPlan.migrate);
      expect(
        plan(plain: true, key: DatabaseKeyState.present),
        DatabaseOpenPlan.migrate,
      );
    });

    test('the background isolate never migrates, creates or deletes', () {
      expect(plan(plain: true, foreground: false), DatabaseOpenPlan.plaintext);
      expect(plan(foreground: false), DatabaseOpenPlan.plaintext);
      for (final key in [
        DatabaseKeyState.absent,
        DatabaseKeyState.rejected,
        DatabaseKeyState.unreadable,
      ]) {
        expect(
          plan(encrypted: true, key: key, foreground: false),
          DatabaseOpenPlan.unavailable,
        );
      }
      expect(
        plan(encrypted: true, key: DatabaseKeyState.present, foreground: false),
        DatabaseOpenPlan.encrypted,
      );
    });

    test('the encrypted file wins once it exists', () {
      expect(
        plan(plain: true, encrypted: true, key: DatabaseKeyState.present),
        DatabaseOpenPlan.encrypted,
      );
    });

    test('a lost or wrong key starts fresh in the foreground', () {
      expect(plan(encrypted: true), DatabaseOpenPlan.startFresh);
      expect(
        plan(encrypted: true, key: DatabaseKeyState.rejected),
        DatabaseOpenPlan.startFresh,
      );
    });

    test('an unreadable keystore is a lost key only where it stays broken', () {
      expect(
        plan(encrypted: true, key: DatabaseKeyState.unreadable),
        DatabaseOpenPlan.startFresh,
      );
      expect(
        plan(
          encrypted: true,
          key: DatabaseKeyState.unreadable,
          unreadableIsLost: false,
        ),
        DatabaseOpenPlan.unavailable,
      );
      // Nothing encrypted yet: keep today's file and try again next start.
      expect(
        plan(plain: true, key: DatabaseKeyState.unreadable),
        DatabaseOpenPlan.plaintext,
      );
    });

    test('without SQLCipher a device keeps its plaintext file', () {
      expect(plan(cipher: false, plain: true), DatabaseOpenPlan.plaintext);
      expect(plan(cipher: false), DatabaseOpenPlan.plaintext);
      expect(
        plan(cipher: false, encrypted: true, key: DatabaseKeyState.present),
        DatabaseOpenPlan.unavailable,
      );
    });
  });

  late Directory dir;
  late _MemoryKeyStore keys;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ff_db_');
    keys = _MemoryKeyStore();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String path(String name) => '${dir.path}${Platform.pathSeparator}$name';
  File plainFile() => File(path(plaintextDatabaseName));
  File encryptedFile() => File(path(encryptedDatabaseName));

  /// The app's opener, on this isolate (drift's background isolate wouldn't
  /// carry the test's SQLCipher override).
  QueryExecutor openHere(File file, String? key) =>
      NativeDatabase(file, setup: (db) => configureConnection(db, key));

  Future<AppDatabase> openApp({
    bool foreground = true,
    bool? cipher,
    Future<void> Function()? onStartedFresh,
    Duration busyTimeout = const Duration(seconds: 5),
  }) async => AppDatabase.test(
    await openAppDatabaseExecutor(
      directory: dir,
      keys: keys,
      foreground: foreground,
      unreadableKeyIsLost: true,
      onStartedFresh: onStartedFresh,
      cipherAvailable: cipher == null ? null : () => cipher,
      openFile: openHere,
      busyTimeout: busyTimeout,
    ),
  );

  /// Today's install: a plaintext database holding one synced and one
  /// unsynced weigh-in.
  Future<void> givenAPlaintextInstall() async {
    final db = AppDatabase.test(NativeDatabase(plainFile()));
    await db.customStatement(
      'INSERT INTO weight_record (date, weight, sync_status) '
      'VALUES (1700000000, 81.5, 1)',
    );
    await db.customStatement(
      'INSERT INTO weight_record (date, weight, sync_status) '
      'VALUES (1700086400, 81.1, 0)',
    );
    await db.close();
  }

  Future<List<int>> syncStatuses(AppDatabase db) async =>
      (await db
              .customSelect('SELECT sync_status FROM weight_record ORDER BY id')
              .get())
          .map((r) => r.read<int>('sync_status'))
          .toList();

  bool isPlainSqlite(File file) =>
      String.fromCharCodes(file.readAsBytesSync().take(15)) ==
      'SQLite format 3';

  test('without SQLCipher the plaintext file is opened as before', () async {
    await givenAPlaintextInstall();

    final db = await openApp(cipher: false);
    addTearDown(db.close);

    expect(await syncStatuses(db), [1, 0]);
    expect(encryptedFile().existsSync(), isFalse);
    expect(await keys.read(), isNull, reason: 'no key made for nothing');
  });

  final skip =
      cipherLib == null
          ? 'SQLCipher is not installed on this host (apt install libsqlcipher1 '
              'or set SQLCIPHER_LIB); the file tests did not run'
          : null;

  group('with SQLCipher', () {
    setUpAll(() => expect(sqlCipherAvailable(), isTrue));

    test(
      'migrates a plaintext install, keeping every row and its state',
      () async {
        await givenAPlaintextInstall();

        final db = await openApp();
        addTearDown(db.close);

        expect(await syncStatuses(db), [1, 0], reason: 'the unsynced row too');
        expect(plainFile().existsSync(), isFalse);
        expect(encryptedFile().existsSync(), isTrue);
        expect(isPlainSqlite(encryptedFile()), isFalse);
        expect(await keys.read(), isNotNull);
        // The schema came along: the sync triggers still mark a write dirty.
        await db.customStatement(
          'UPDATE weight_record SET weight = 80 WHERE sync_status = 1',
        );
        expect(await syncStatuses(db), [2, 0]);
      },
    );

    test('the copy does not open without its key', () async {
      await givenAPlaintextInstall();
      final db = await openApp();
      await db.customSelect('SELECT 1').get();
      await db.close();

      expect(
        checkKey(encryptedFile().path, newDatabaseKey()),
        KeyCheck.wrongKey,
      );
      expect(
        checkKey(encryptedFile().path, (await keys.read())!),
        KeyCheck.opens,
      );
    });

    test('a locked database is not a wrong key, and is never touched',
        () async {
      // The WorkManager isolate mid-commit when the user opens the app.
      await givenAPlaintextInstall();
      final first = await openApp();
      await first.customSelect('SELECT 1').get();
      await first.close();
      final key = (await keys.read())!;
      final writer = raw.sqlite3.open(encryptedFile().path);
      writer.execute(keyPragma(key));
      writer.execute('BEGIN EXCLUSIVE');
      writer.execute('UPDATE weight_record SET weight = 79');
      addTearDown(writer.dispose);

      expect(
        checkKey(
          encryptedFile().path,
          key,
          busyTimeout: const Duration(milliseconds: 50),
        ),
        KeyCheck.failed,
      );
      await expectLater(
        openApp(busyTimeout: const Duration(milliseconds: 50)),
        throwsA(isA<DatabaseUnavailableException>()),
      );
      expect(await keys.read(), key, reason: 'the key is not replaced');
      writer.execute('ROLLBACK');
      final db = await openApp();
      addTearDown(db.close);
      expect(await syncStatuses(db), [1, 0]);
    });

    test(
      'a copy an interrupted start left behind is discarded and redone',
      () async {
        await givenAPlaintextInstall();
        File('${encryptedFile().path}.tmp').writeAsStringSync('half a copy');

        final db = await openApp();
        addTearDown(db.close);

        expect(await syncStatuses(db), [1, 0]);
        expect(File('${encryptedFile().path}.tmp').existsSync(), isFalse);
      },
    );

    test(
      'a start that swapped the copy in but kept the original deletes it',
      () async {
        await givenAPlaintextInstall();
        final key = newDatabaseKey();
        await keys.write(key);
        // What a crash between the rename and the delete leaves.
        final copy = raw.sqlite3.open(plainFile().path);
        copy.execute('ATTACH DATABASE ? AS enc KEY ?', [
          encryptedFile().path,
          "x'$key'",
        ]);
        copy.select("SELECT sqlcipher_export('enc')");
        copy.execute(
          'PRAGMA enc.user_version = '
          '${copy.select('PRAGMA user_version').first.values.first}',
        );
        copy.dispose();

        final db = await openApp();
        addTearDown(db.close);

        expect(await syncStatuses(db), [1, 0]);
        expect(plainFile().existsSync(), isFalse);
      },
    );

    test('a migration that fails leaves the plaintext file working', () async {
      await givenAPlaintextInstall();
      // The copy can't be written: its path is a directory.
      Directory('${encryptedFile().path}.tmp').createSync();
      addTearDown(() => Directory('${encryptedFile().path}.tmp').deleteSync());

      expect(
        () => migrateToEncrypted(
          plaintextPath: plainFile().path,
          encryptedPath: encryptedFile().path,
          key: newDatabaseKey(),
        ),
        throwsA(anything),
      );
      expect(encryptedFile().existsSync(), isFalse);
      final check = raw.sqlite3.open(plainFile().path);
      expect(
        check.select('SELECT holder FROM sync_lease_table').first['holder'],
        isNull,
        reason: 'the lease is released, so the app can sync again',
      );
      expect(
        check.select('SELECT count(*) AS n FROM weight_record').first['n'],
        2,
      );
      check.dispose();
    });

    test('a sync run holding the lease postpones the migration', () async {
      await givenAPlaintextInstall();
      final running = raw.sqlite3.open(plainFile().path);
      running.execute(
        'UPDATE sync_lease_table SET holder = ?, expires_at = ?',
        ['background-run', DateTime.now().millisecondsSinceEpoch + 60000],
      );
      running.dispose();

      final db = await openApp();
      addTearDown(db.close);

      expect(encryptedFile().existsSync(), isFalse);
      expect(plainFile().existsSync(), isTrue);
      expect(await syncStatuses(db), [1, 0]);
    });

    test(
      'the background isolate opens plaintext and leaves it alone',
      () async {
        await givenAPlaintextInstall();

        final db = await openApp(foreground: false);
        addTearDown(db.close);

        expect(await syncStatuses(db), [1, 0]);
        expect(encryptedFile().existsSync(), isFalse);
        expect(await keys.read(), isNull);
      },
    );

    test(
      'the background isolate opens the encrypted file with the same key',
      () async {
        await givenAPlaintextInstall();
        final app = await openApp();
        await app.customSelect('SELECT 1').get();
        await app.close();

        final background = await openApp(foreground: false);
        addTearDown(background.close);

        expect(await syncStatuses(background), [1, 0]);
      },
    );

    test('a lost key starts an empty database and says so', () async {
      await givenAPlaintextInstall();
      final app = await openApp();
      await app.customSelect('SELECT 1').get();
      await app.close();
      keys.value = null; // keystore wiped, or a backup restored elsewhere

      var startedFresh = false;
      final db = await openApp(onStartedFresh: () async => startedFresh = true);
      addTearDown(db.close);

      expect(startedFresh, isTrue);
      expect(await syncStatuses(db), isEmpty);
      expect(await keys.read(), isNotNull);
      expect(isPlainSqlite(encryptedFile()), isFalse);
    });

    test('a key that does not open the file is treated as lost', () async {
      await givenAPlaintextInstall();
      final app = await openApp();
      await app.customSelect('SELECT 1').get();
      await app.close();
      keys.value = newDatabaseKey();

      var startedFresh = false;
      final db = await openApp(onStartedFresh: () async => startedFresh = true);
      addTearDown(db.close);

      expect(startedFresh, isTrue);
      expect(await syncStatuses(db), isEmpty);
    });

    test(
      'the background isolate with no key throws instead of deleting',
      () async {
        await givenAPlaintextInstall();
        final app = await openApp();
        await app.customSelect('SELECT 1').get();
        await app.close();
        keys.value = null;

        await expectLater(
          openApp(foreground: false),
          throwsA(isA<DatabaseUnavailableException>()),
        );
        expect(encryptedFile().existsSync(), isTrue);
      },
    );

    test('a first start creates an encrypted database', () async {
      final db = await openApp();
      addTearDown(db.close);
      await db.customSelect('SELECT 1').get();

      expect(isPlainSqlite(encryptedFile()), isFalse);
      expect(plainFile().existsSync(), isFalse);
    });
  }, skip: skip);
}

class _MemoryKeyStore implements DatabaseKeyStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String key) async => value = key;
}

DynamicLibrary? _loadSqlCipher() {
  final candidates = [
    if (Platform.environment['SQLCIPHER_LIB'] case final path?) path,
    'libsqlcipher.so.1',
    'libsqlcipher.so.0',
    'libsqlcipher.so',
  ];
  for (final candidate in candidates) {
    try {
      return DynamicLibrary.open(candidate);
    } catch (_) {}
  }
  return null;
}
