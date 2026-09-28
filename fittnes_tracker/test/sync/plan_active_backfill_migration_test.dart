import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// The one-off backfill in `onUpgrade`'s `if (from < 44)` branch.
///
/// `is_active` on a workout plan starts being pushed and pulled here instead
/// of staying device-only. Until now the server made every plan it ever
/// created `IsActive = true` and never cleared it, so a plan this device
/// shows as inactive is the one case where the two sides actually disagree —
/// the server still claims it's active. The upgrade re-queues exactly those
/// rows so the ordinary pending-update push corrects the server's copy; a
/// plan already active locally already matches what the server holds, so
/// it's left alone.
///
/// Uses a file for the same reason as `logged_set_backfill_migration_test.dart`:
/// an in-memory database always takes `onCreate`, and `onUpgrade` never runs.
void main() {
  late Directory tempDir;
  late File file;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('forgeform_plan_backfill');
    file = File('${tempDir.path}/app.sqlite');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  /// A version-43 install holding one plan per row in [plans], each given as
  /// `(name, isActive, serverId, syncStatus)`.
  Future<void> givenAnInstallAt43(
    List<(String, bool, String?, int)> plans,
  ) async {
    final old = AppDatabase.test(NativeDatabase(file));
    await old.customStatement('SELECT 1');
    var id = 1;
    for (final (name, isActive, serverId, syncStatus) in plans) {
      await old.customStatement(
        'INSERT INTO workout_plan_table '
        '(id, name, start_date, created_at, is_active, cycle_pattern_json, '
        'server_id, sync_status) VALUES (?, ?, 0, 0, ?, ?, ?, ?)',
        [id++, name, isActive ? 1 : 0, '[]', serverId, syncStatus],
      );
    }
    await old.customStatement('PRAGMA user_version = 43');
    await old.close();
  }

  Future<Map<String, int>> syncStatusByName(AppDatabase db) async {
    final rows = await db.select(db.workoutPlanTable).get();
    return {for (final r in rows) r.name: r.syncStatus};
  }

  test(
    'a synced plan the device shows as inactive is queued for pushing',
    () async {
      await givenAnInstallAt43([
        ('Base Block', false, 's1', 1),
        ('Peak Block', true, 's2', 1),
      ]);

      final db = AppDatabase.test(NativeDatabase(file));
      addTearDown(db.close);

      expect(await syncStatusByName(db), {'Base Block': 2, 'Peak Block': 1});
    },
  );

  test(
    'a plan that never synced, or is being deleted, is left as it was',
    () async {
      await givenAnInstallAt43([
        // Not on the server yet: its create push will carry isActive anyway.
        ('Draft Block', false, null, 0),
        // Queued for deletion: re-flagging it as an edit would bring it back.
        ('Old Block', false, 's3', 3),
      ]);

      final db = AppDatabase.test(NativeDatabase(file));
      addTearDown(db.close);

      expect(await syncStatusByName(db), {'Draft Block': 0, 'Old Block': 3});
    },
  );

  test(
    'schemaVersion stays ahead of the last version without the backfill',
    () async {
      final db = AppDatabase.test(NativeDatabase.memory());
      addTearDown(db.close);

      expect(db.schemaVersion, greaterThan(43));
    },
  );
}
