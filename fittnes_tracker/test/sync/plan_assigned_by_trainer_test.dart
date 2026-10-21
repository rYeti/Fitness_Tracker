import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';

import 'fakes.dart';

/// Schema 50: `workout_plan_table.assigned_by_trainer`, whether a trainer gave
/// the user the plan (docs/trainer-plan-schedules.md).
///
/// It is the server's column, like the trainer's nutrition targets: the pull
/// writes it and the push never sends it. Every rule below is one a green
/// build cannot see — a flag that is pulled but is held back by a dirty row
/// leaves the Free-choice switch on a coach's plan for as long as the user
/// has an unsent rename, and a flag that marks the row dirty makes every pull
/// wake a push.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pull', () {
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

    Map<String, dynamic> serverPlan({String name = 'Block 1', bool? coach = true}) => {
      'id': 'server-p1',
      'name': name,
      'description': null,
      'startDate': '2026-10-26T00:00:00Z',
      'createdAt': '2026-10-20T00:00:00Z',
      'isActive': true,
      'cyclePatternJson': '[]',
      'isFreeChoice': false,
      'durationDays': 84,
      'workoutIds': <String>[],
      if (coach != null) 'assignedByTrainer': coach,
    };

    Future<WorkoutPlanTableData> plan() async =>
        (await db.workoutPlanDao.getPlanByServerId('server-p1'))!;

    test('a new plan arrives knowing whose it is', () async {
      api.changes['workoutPlans'] = [serverPlan()];

      await sync.pullAll();

      expect((await plan()).assignedByTrainer, isTrue);
    });

    test('a clean plan takes it when a trainer is given a plan the user had', () async {
      api.changes['workoutPlans'] = [serverPlan(coach: false)];
      await sync.pullAll();
      expect((await plan()).assignedByTrainer, isFalse);

      api.changes['workoutPlans'] = [serverPlan()];
      await sync.pullAll();

      expect((await plan()).assignedByTrainer, isTrue);
    });

    test('a plan with an unsent change still takes it, and stays unsent', () async {
      api.changes['workoutPlans'] = [serverPlan(coach: false)];
      await sync.pullAll();
      final before = await plan();
      // The user renames it; the push has not run.
      await (db.update(db.workoutPlanTable)..where((t) => t.id.equals(before.id)))
          .write(const WorkoutPlanTableCompanion(name: Value('My name')));
      final dirty = await plan();
      expect(SyncStatus.fromDb(dirty.syncStatus), SyncStatus.pendingUpdate);

      api.changes['workoutPlans'] = [serverPlan(name: 'Server name')];
      await sync.pullAll();

      final after = await plan();
      expect(after.assignedByTrainer, isTrue, reason: 'whose it is is not the user\'s to hold');
      expect(after.name, 'My name', reason: 'the rest waits for the push');
      expect(SyncStatus.fromDb(after.syncStatus), SyncStatus.pendingUpdate);
      expect(after.localRev, dirty.localRev, reason: 'writing it is not an edit');
    });

    test('an answer that does not name it leaves it as it was', () async {
      api.changes['workoutPlans'] = [serverPlan()];
      await sync.pullAll();

      // An older server's answer.
      api.changes['workoutPlans'] = [serverPlan(name: 'Renamed', coach: null)];
      await sync.pullAll();

      final after = await plan();
      expect(after.name, 'Renamed');
      expect(after.assignedByTrainer, isTrue);
    });

    test('writing it never wakes a push, and a push never carries it', () async {
      api.changes['workoutPlans'] = [serverPlan(coach: false)];
      await sync.pullAll();
      api.changes['workoutPlans'] = [serverPlan()];
      await sync.pullAll();
      await sync.syncAll();

      expect(
        [for (final p in api.puts) if (p.path.startsWith('api/WorkoutPlan/')) p],
        isEmpty,
      );
      expect(await db.countUnsyncedChanges(includeChat: false), 0);

      // And when the user's own change does push, the flag is not in it.
      await (db.update(db.workoutPlanTable)).write(const WorkoutPlanTableCompanion(name: Value('Mine')));
      await sync.syncAll();
      final bodies = [
        for (final p in api.puts)
          if (p.path == 'api/WorkoutPlan/server-p1') p.data as Map,
      ];
      expect(bodies, isNotEmpty);
      expect(bodies.every((b) => !b.containsKey('assignedByTrainer')), isTrue);
    });

    test('saving the plan on the device does not clear it', () async {
      api.changes['workoutPlans'] = [serverPlan()];
      await sync.pullAll();
      final stored = await plan();

      final complete = (await db.workoutPlanDao.getCompletePlanById(stored.id))!;
      expect(complete.assignedByTrainer, isTrue);
      await db.workoutPlanDao.saveWorkoutPlan(complete.copyWith(name: 'Edited here'));

      expect((await plan()).assignedByTrainer, isTrue);
    });
  });

  group('the upgrade to 50', () {
    late Directory tempDir;
    late File file;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('forgeform_plan_coach');
      file = File('${tempDir.path}/app.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    /// A version-49 install: it pulled its plans without the column, and moved
    /// its cursor past them.
    Future<void> givenAnInstallAt49() async {
      final old = AppDatabase.test(NativeDatabase(file));
      await old.customStatement('SELECT 1');
      await old.customStatement('ALTER TABLE workout_plan_table DROP COLUMN assigned_by_trainer');
      Future<void> addPlan(String name, String? serverId, int status) => old.customStatement(
        "INSERT INTO workout_plan_table (name, start_date, created_at, is_active, "
        "cycle_pattern_json, server_id, sync_status) "
        "VALUES ('$name', 0, 0, 0, '[]', ${serverId == null ? 'NULL' : "'$serverId'"}, $status)",
      );
      await addPlan('synced', 'srv-synced', 1);
      await addPlan('edited', 'srv-edited', 2);
      await addPlan('not sent yet', 'srv-new', 0);
      await old.customStatement('PRAGMA user_version = 49');
      await old.close();
    }

    test('an install at 49 gains the column, false for every plan it had', () async {
      await givenAnInstallAt49();

      final db = AppDatabase.test(NativeDatabase(file));
      addTearDown(db.close);

      final plans = await db.select(db.workoutPlanTable).get();
      expect(plans, hasLength(3));
      expect(plans.every((p) => !p.assignedByTrainer), isTrue);
    });

    test('and remembers the plans the server has, to read each once', () async {
      await givenAnInstallAt49();

      final db = AppDatabase.test(NativeDatabase(file));
      addTearDown(db.close);

      final remembered = [
        for (final r in await db.select(db.syncRefetch).get())
          if (r.entityType == 'workoutPlan') r.serverId,
      ];
      // A plan the server has never seen has nothing to learn.
      expect(remembered, unorderedEquals(['srv-synced', 'srv-edited']));
    });

    test('schemaVersion is past the last version without the column', () async {
      final db = AppDatabase.test(NativeDatabase.memory());
      addTearDown(db.close);

      expect(db.schemaVersion, greaterThan(49));
    });
  });
}
