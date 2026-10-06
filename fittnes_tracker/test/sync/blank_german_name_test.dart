import 'dart:io';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// An exercise with no German name is null on the device, whatever the API
/// holds for it.
///
/// The API stores none as `""` in a non-null column and refused a null, so
/// the push sent `""` and the pull stored the `""` it got back. Every reader
/// then had to know that blank meant missing; the one that didn't drew a
/// German phone's custom exercises with no name at all
/// (docs/test-phone-findings-2026-10.md §2). The reader was fixed first; this
/// is the data. docs/trainee-screens-audit-2026-10.md, "After the review".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeApiClient api;
  late SyncService sync;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncService.resetForTesting();
    db = AppDatabase.test(NativeDatabase.memory());
    api = FakeApiClient()..stubEmptyPull();
    sync = SyncService(
      db: db,
      apiClient: api,
      mealTemplateDao: MealTemplateDao(db),
    );
  });

  tearDown(() => db.close());

  Map<String, dynamic> serverExercise({
    required String id,
    required String name,
    String nameDe = '',
    String descriptionDe = '',
    bool isCustom = true,
  }) => {
    'id': id,
    'name': name,
    'description': 'Anti-rotation hold at the cable stack',
    'nameDe': nameDe,
    'descriptionDe': descriptionDe,
    'type': 0,
    'targetMuscleGroups': '6',
    'imageUrl': '',
    'isCustom': isCustom,
  };

  test('a pulled custom exercise with "" for its German name stores null',
      () async {
    api.changes['exercises'] = [
      serverExercise(
        id: '0b6f3c1e-0000-4000-8000-0000000000e1',
        name: 'Pallof Hold',
        descriptionDe: '   ',
      ),
      serverExercise(
        id: '0b6f3c1e-0000-4000-8000-0000000000e2',
        name: 'Cable Crunch',
        nameDe: 'Kabel-Crunch',
        descriptionDe: 'Kniend am Kabelzug',
      ),
    ];

    await sync.pullAll();

    final rows = await db.select(db.exerciseTable).get();
    final hold = rows.singleWhere((e) => e.name == 'Pallof Hold');
    expect(hold.nameDe, isNull);
    expect(hold.descriptionDe, isNull);
    final crunch = rows.singleWhere((e) => e.name == 'Cable Crunch');
    expect(crunch.nameDe, 'Kabel-Crunch');
    expect(crunch.descriptionDe, 'Kniend am Kabelzug');
  });

  test('a custom exercise with no German name pushes null, and a blank one '
      'too', () async {
    await db.exerciseDao.saveExercise(
      ExerciseTableCompanion.insert(
        name: 'Pallof Hold',
        type: 0,
        targetMuscleGroups: '6',
        isCustom: const Value(true),
      ),
    );
    await db.exerciseDao.saveExercise(
      ExerciseTableCompanion.insert(
        name: 'Landmine Press',
        type: 0,
        targetMuscleGroups: '2',
        isCustom: const Value(true),
        nameDe: const Value(' '),
      ),
    );

    await sync.syncAll();

    final sent = [
      for (final p in api.posts)
        if (p.path == 'api/Exercise/UserExercise') p.data as Map,
    ];
    expect(sent, hasLength(2));
    for (final body in sent) {
      expect(body['nameDe'], isNull, reason: '${body['name']}');
      expect(body['descriptionDe'], isNull, reason: '${body['name']}');
    }
  });

  group('upgrade to 47', () {
    late Directory tempDir;
    late File file;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('forgeform_name_de');
      file = File('${tempDir.path}/app.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('clears the "" a pull stored, and marks nothing to push', () async {
      // A version-46 install, its triggers installed, holding what the old
      // pull wrote: "" for a custom exercise's German name.
      final old = AppDatabase.test(NativeDatabase(file));
      await old.customStatement(
        'INSERT INTO exercise_table (name, type, target_muscle_groups, '
        "is_custom, name_de, description_de, server_id, sync_status) VALUES "
        "('Pallof Hold', 0, '6', 1, '', '  ', "
        "'0b6f3c1e-0000-4000-8000-0000000000e1', 1), "
        "('Cable Crunch', 0, '6', 1, 'Kabel-Crunch', '', "
        "'0b6f3c1e-0000-4000-8000-0000000000e2', 1)",
      );
      await old.customStatement('PRAGMA user_version = 46');
      await old.close();

      final upgraded = AppDatabase.test(NativeDatabase(file));
      addTearDown(upgraded.close);
      final rows = await upgraded.select(upgraded.exerciseTable).get();

      final hold = rows.singleWhere((e) => e.name == 'Pallof Hold');
      expect(hold.nameDe, isNull);
      expect(hold.descriptionDe, isNull);
      final crunch = rows.singleWhere((e) => e.name == 'Cable Crunch');
      expect(crunch.nameDe, 'Kabel-Crunch');
      expect(crunch.descriptionDe, isNull);

      for (final e in rows) {
        expect(
          SyncStatus.fromDb(e.syncStatus),
          SyncStatus.synced,
          reason: '${e.name}: the server holds no German name either way',
        );
      }
      expect(await upgraded.countUnsyncedChanges(includeChat: false), 0);
    });
  });
}
