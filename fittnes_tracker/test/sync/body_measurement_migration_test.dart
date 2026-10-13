import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// Schema 49: `body_measurement_record`, a day's waist, hips, chest, upper
/// arm, thigh and body fat.
///
/// `createAll()` at the top of `onUpgrade` makes a new table, so the upgrade
/// needs no `if (from < 49)` branch of its own. What nothing else exercises is
/// the part that is easy to forget: `schemaVersion` itself. Every other test
/// opens a fresh in-memory database, which takes `onCreate` and has the table
/// from the start, so an app whose version was never bumped passes all of them
/// and ships to every installed phone without the table.
void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('forgeform_measurements');
    file = File('${tempDir.path}/app.sqlite');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// A version-48 install: everything it had, and no measurements table.
  Future<void> givenAnInstallAt48() async {
    final old = AppDatabase.test(NativeDatabase(file));
    await old.customStatement('SELECT 1');
    await old.customStatement('DROP TABLE body_measurement_record');
    await old.customStatement(
      "INSERT INTO weight_record (date, weight, server_id, sync_status) "
      "VALUES (0, 80.4, 'server-wt1', 1)",
    );
    await old.customStatement('PRAGMA user_version = 48');
    await old.close();
  }

  test('an install at 48 gains the table and keeps what it had', () async {
    await givenAnInstallAt48();

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
    await db.bodyMeasurementDao.add(
      BodyMeasurementRecordCompanion.insert(
        date: DateTime(2026, 3, 2),
        waistCm: const Value(84.5),
      ),
    );
    final row = (await db.select(db.bodyMeasurementRecord).get()).single;
    expect(row.waistCm, 84.5);
    expect(row.hipsCm, isNull, reason: 'a measure nobody reported is null');
    expect((await db.select(db.weightRecord).get()), hasLength(1));
  });

  test('the upgraded table is tracked like the others: a new row mints its id '
      'and an edit of a synced one is marked dirty by the database', () async {
    await givenAnInstallAt48();
    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    final id = await db.bodyMeasurementDao.add(
      BodyMeasurementRecordCompanion.insert(
        date: DateTime(2026, 3, 2),
        waistCm: const Value(84.5),
      ),
    );
    final created = (await db.bodyMeasurementDao.getById(id))!;
    expect(created.serverId, isNotNull);
    expect(created.syncStatus, SyncStatus.pending.index);

    await db.customStatement(
      'UPDATE body_measurement_record SET sync_status = 1 WHERE id = $id',
    );
    await (db.update(db.bodyMeasurementRecord)
      ..where((t) => t.id.equals(id))).write(
      const BodyMeasurementRecordCompanion(waistCm: Value(83.0)),
    );
    final edited = (await db.bodyMeasurementDao.getById(id))!;
    expect(edited.syncStatus, SyncStatus.pendingUpdate.index);
    expect(edited.localRev, greaterThan(created.localRev));

    await db.bodyMeasurementDao.remove(id);
    expect(
      (await db.select(db.syncDeletionTable).get()).single.kind,
      'bodyMeasurement',
    );
  });

  test('schemaVersion is past the last version without the table', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    expect(db.schemaVersion, greaterThan(48));
  });
}
