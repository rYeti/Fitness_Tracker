import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// Schema 45: what the pull needs to stop downloading the whole account when
/// a row is held back (docs/mobile-data-usage.md) — `sync_refetch`, and
/// `sync_meta.catalogue_fetched_at`.
///
/// A new table is made on upgrade by `createAll()`. A new column on a table
/// that already exists is not: `CREATE TABLE IF NOT EXISTS` leaves the old
/// table as it was, and only the `ALTER` in `if (from < 45)` adds it. Every
/// test that opens an in-memory database takes `onCreate`, which has the
/// column from the start — which is exactly how a missing `ALTER` ships.
void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('forgeform_refetch');
    file = File('${tempDir.path}/app.sqlite');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// A version-44 install that has pulled once: `sync_meta` holds a cursor,
  /// without the new column, and there is no `sync_refetch`.
  Future<void> givenAnInstallAt44() async {
    final old = AppDatabase.test(NativeDatabase(file));
    await old.customStatement('SELECT 1');
    await old.customStatement('DROP TABLE sync_refetch');
    await old.customStatement(
      'ALTER TABLE sync_meta DROP COLUMN catalogue_fetched_at',
    );
    await old.customStatement(
      "INSERT INTO sync_meta (id, changes_cursor) VALUES (1, '2026-09-30T10:00:00Z')",
    );
    await old.customStatement('PRAGMA user_version = 44');
    await old.close();
  }

  test('an upgraded install keeps its cursor and gains both', () async {
    await givenAnInstallAt44();

    final db = AppDatabase.test(NativeDatabase(file));
    addTearDown(db.close);

    final fetchedAt = DateTime(2026, 9, 30, 12);
    await db
        .into(db.syncMeta)
        .insertOnConflictUpdate(
          SyncMetaCompanion(
            id: const Value(1),
            catalogueFetchedAt: Value(fetchedAt),
          ),
        );
    await db
        .into(db.syncRefetch)
        .insert(SyncRefetchCompanion.insert(entityType: 'meal', serverId: 'm1'));

    final meta = await db.select(db.syncMeta).getSingle();
    expect(meta.changesCursor, '2026-09-30T10:00:00Z');
    expect(meta.catalogueFetchedAt, fetchedAt);
    // Beside the meal, the settings schema 48 asks to be read once, for
    // trainer targets an older build skipped past
    // (docs/trainer-nutrition-targets.md).
    expect(
      [for (final r in await db.select(db.syncRefetch).get()) r.entityType],
      unorderedEquals(['meal', 'settings']),
    );
  });

  test('schemaVersion stays ahead of the last version without them', () async {
    final db = AppDatabase.test(NativeDatabase.memory());
    addTearDown(db.close);

    expect(db.schemaVersion, greaterThan(44));
  });
}
