import 'dart:io';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Schema 46: the settings row gets the sync status every other synced table
/// has. Before it, a first sign-in on a new device took the account's
/// settings without the theme, and the push that the pull's own write woke
/// sent the default `light` back over the account's `dark`.
/// docs/test-phone-findings-2026-10.md §8.1.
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

  Map<String, dynamic> serverSettings({
    String themeMode = 'dark',
    int calories = 2900,
  }) => {
    'id': '0b6f3c1e-0000-4000-8000-000000000001',
    'dailyCalorieGoal': calories,
    'themeMode': themeMode,
    'name': 'Jonas',
    'age': 34,
    'heightCm': 182,
    'sex': 'male',
    'activityLevel': 2,
    'goalType': 0,
    'startingWeight': 88.0,
    'goalWeight': 82.5,
  };

  List<dynamic> settingsPuts() => [
    for (final p in api.puts)
      if (p.path == 'api/UserSettings') p.data,
  ];

  test('a first pull takes every field, theme included, and sends nothing '
      'back', () async {
    api.changes['settings'] = serverSettings();

    await sync.pullAll();
    await sync.syncAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(s.themeMode, 'dark');
    expect(s.dailyCalorieGoal, 2900);
    expect(s.name, 'Jonas');
    expect(s.goalWeight, 82.5);
    expect(SyncStatus.fromDb(s.syncStatus), SyncStatus.synced);
    expect(settingsPuts(), isEmpty);
    expect(await db.countUnsyncedChanges(includeChat: false), 0);
  });

  test('a clean row takes the server\'s newer copy', () async {
    api.changes['settings'] = serverSettings(themeMode: 'light');
    await sync.pullAll();

    api.changes['settings'] = serverSettings(calories: 2500);
    await sync.pullAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(s.themeMode, 'dark');
    expect(s.dailyCalorieGoal, 2500);
  });

  test('a goal cleared on the server is cleared here too', () async {
    api.changes['settings'] = serverSettings();
    await sync.pullAll();

    api.changes['settings'] = {
      ...serverSettings(),
      'startingWeight': null,
      'goalWeight': null,
    };
    await sync.pullAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(s.startingWeight, isNull);
    expect(s.goalWeight, isNull);
  });

  test('an edit not yet sent survives the pull and is then pushed', () async {
    api.changes['settings'] = serverSettings();
    await sync.pullAll();
    await db.userSettingsDao.setCalorieGoal(2400);

    api.changes['settings'] = serverSettings(calories: 3100);
    await sync.pullAll();
    expect((await db.userSettingsDao.getSettings())!.dailyCalorieGoal, 2400);

    await sync.syncAll();
    final sent = settingsPuts().single as Map;
    expect(sent['dailyCalorieGoal'], 2400);
    expect(sent['themeMode'], 'dark');
    final s = (await db.userSettingsDao.getSettings())!;
    expect(SyncStatus.fromDb(s.syncStatus), SyncStatus.synced);
  });

  test('a row this device made is pushed once, then not again', () async {
    await db.userSettingsDao.updateThemeMode('dark');

    await sync.syncAll();
    await sync.syncAll();

    expect(settingsPuts(), hasLength(1));
  });

  test('an edit made while the PUT is in flight stays dirty', () async {
    await db.userSettingsDao.setCalorieGoal(2200);
    api.duringPut = (path) async {
      if (path == 'api/UserSettings') {
        await db.userSettingsDao.setCalorieGoal(2300);
      }
    };

    await sync.syncAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(s.dailyCalorieGoal, 2300);
    expect(SyncStatus.fromDb(s.syncStatus), isNot(SyncStatus.synced));
  });

  test('a failed PUT leaves the row to send next time', () async {
    await db.userSettingsDao.setCalorieGoal(2200);
    api.putStatuses['api/UserSettings'] = 500;

    await sync.syncAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(SyncStatus.fromDb(s.syncStatus), isNot(SyncStatus.synced));
  });

  test('a row holding a value the API refuses is still sent, inside its '
      'range, and leaves the phone', () async {
    // The questionnaire used to take an age of 5. Sent as stored, the API
    // answered 400 on every push and the row never left `pendingUpdate`.
    await db.userSettingsDao.updateProfile(age: 5, heightCm: 300);

    await sync.syncAll();

    final sent = settingsPuts().single as Map;
    expect(sent['age'], 13);
    expect(sent['heightCm'], 272);
    final s = (await db.userSettingsDao.getSettings())!;
    expect(SyncStatus.fromDb(s.syncStatus), SyncStatus.synced);
    expect(await db.countUnsyncedChanges(includeChat: false), 0);
  });

  group('a trainer\'s targets', () {
    // Server-owned: the device never sends them, and takes them from any
    // answer that names them, whatever state the row is in.
    // docs/trainer-nutrition-targets.md.
    const targetsJson = {
      'trainingDay': {
        'calories': 2800,
        'proteinG': 180,
        'carbsG': 340,
        'fatG': null,
      },
      'restDay': {
        'calories': 2200,
        'proteinG': 180,
        'carbsG': null,
        'fatG': null,
      },
    };
    const targets = NutritionTargets(
      trainingDay: DayTargets(calories: 2800, proteinG: 180, carbsG: 340),
      restDay: DayTargets(calories: 2200, proteinG: 180),
    );

    NutritionTargets? stored(UserSetting s) =>
        NutritionTargets.decode(s.trainerTargetsJson);

    test('arrive with the settings, and are never sent back', () async {
      api.changes['settings'] = {
        ...serverSettings(),
        'trainerTargets': targetsJson,
      };

      await sync.pullAll();
      await db.userSettingsDao.updateThemeMode('light');
      await sync.syncAll();

      final s = (await db.userSettingsDao.getSettings())!;
      expect(stored(s), targets);
      final sent = settingsPuts().single as Map;
      expect(sent.containsKey('trainerTargets'), isFalse);
      // The user's own goal is kept underneath.
      expect(s.dailyCalorieGoal, 2900);
    });

    test('arrive even while an edit of the user\'s own waits to be sent',
        () async {
      // The cursor moves past this answer either way: skipping the targets
      // with the rest would leave a theme switch holding back the trainer's
      // change until the settings next changed on the server.
      api.changes['settings'] = serverSettings();
      await sync.pullAll();
      await db.userSettingsDao.setCalorieGoal(2400);

      api.changes['settings'] = {
        ...serverSettings(calories: 3100),
        'trainerTargets': targetsJson,
      };
      await sync.pullAll();

      final s = (await db.userSettingsDao.getSettings())!;
      expect(stored(s), targets);
      expect(s.dailyCalorieGoal, 2400);
      expect(SyncStatus.fromDb(s.syncStatus), isNot(SyncStatus.synced));
    });

    test('writing them never marks the row as an edit to send', () async {
      api.changes['settings'] = serverSettings();
      await sync.pullAll();

      api.changes['settings'] = {
        ...serverSettings(),
        'trainerTargets': targetsJson,
      };
      await sync.pullAll();
      await sync.syncAll();

      expect(settingsPuts(), isEmpty);
      expect(await db.countUnsyncedChanges(includeChat: false), 0);
    });

    test('null clears them; an answer that doesn\'t name them leaves them',
        () async {
      api.changes['settings'] = {
        ...serverSettings(),
        'trainerTargets': targetsJson,
      };
      await sync.pullAll();

      // An older server's answer says nothing about them.
      api.changes['settings'] = serverSettings(calories: 2500);
      await sync.pullAll();
      expect(stored((await db.userSettingsDao.getSettings())!), targets);

      api.changes['settings'] = {
        ...serverSettings(),
        'trainerTargets': null,
      };
      await sync.pullAll();
      expect(stored((await db.userSettingsDao.getSettings())!), isNull);
    });
  });

  group('upgrade to 46', () {
    late Directory tempDir;
    late File file;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('forgeform_settings');
      file = File('${tempDir.path}/app.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('an existing row gains the columns and is sent once', () async {
      // A version-45 install: the settings table without the new columns.
      final old = AppDatabase.test(NativeDatabase(file));
      await old.customStatement('SELECT 1');
      // 45 had no trigger on the table, and it names the columns dropped here.
      await old.customStatement('DROP TRIGGER sync_user_settings_update');
      await old.customStatement(
        'ALTER TABLE user_settings DROP COLUMN sync_status',
      );
      await old.customStatement(
        'ALTER TABLE user_settings DROP COLUMN local_rev',
      );
      await old.customStatement(
        "INSERT INTO user_settings (daily_calorie_goal, theme_mode) "
        "VALUES (2700, 'dark')",
      );
      await old.customStatement('PRAGMA user_version = 45');
      await old.close();

      final upgraded = AppDatabase.test(NativeDatabase(file));
      addTearDown(upgraded.close);
      final s = (await upgraded.userSettingsDao.getSettings())!;
      expect(s.dailyCalorieGoal, 2700);
      expect(SyncStatus.fromDb(s.syncStatus), SyncStatus.pendingUpdate);

      // The trigger is installed on open, so an edit after the push dirties
      // the row again.
      await upgraded.customStatement(
        'UPDATE user_settings SET sync_status = 1',
      );
      await upgraded.userSettingsDao.updateThemeMode('light');
      final edited = (await upgraded.userSettingsDao.getSettings())!;
      expect(SyncStatus.fromDb(edited.syncStatus), SyncStatus.pendingUpdate);
    });
  });

  group('upgrade to 48', () {
    late Directory tempDir;
    late File file;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('forgeform_targets');
      file = File('${tempDir.path}/app.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('reads the settings once, for targets an older build skipped past',
        () async {
      // A version-47 install whose cursor already moved past the trainer's
      // targets: the older build ignored the field it didn't know.
      final old = AppDatabase.test(NativeDatabase(file));
      await old.customStatement('SELECT 1');
      await old.customStatement(
        'ALTER TABLE user_settings DROP COLUMN trainer_targets_json',
      );
      await old.customStatement(
        "INSERT INTO user_settings (daily_calorie_goal, theme_mode, "
        "sync_status) VALUES (2700, 'dark', 1)",
      );
      await old.customStatement('PRAGMA user_version = 47');
      await old.close();

      final upgraded = AppDatabase.test(NativeDatabase(file));
      addTearDown(upgraded.close);
      final upgradedSync = SyncService(
        db: upgraded,
        apiClient: api,
        mealTemplateDao: MealTemplateDao(upgraded),
      );
      api.getResponses['api/UserSettings'] = {
        ...serverSettings(calories: 2700),
        'trainerTargets': {
          'trainingDay': {'calories': 2600, 'proteinG': 170},
          'restDay': null,
        },
      };

      await upgradedSync.pullAll();

      final s = (await upgraded.userSettingsDao.getSettings())!;
      expect(
        NutritionTargets.decode(s.trainerTargetsJson),
        const NutritionTargets(
          trainingDay: DayTargets(calories: 2600, proteinG: 170),
        ),
      );
      expect(await upgraded.select(upgraded.syncRefetch).get(), isEmpty);

      // Once: the next pull doesn't ask again.
      await upgradedSync.pullAll();
      expect(
        api.gets.where((p) => p == 'api/UserSettings'),
        hasLength(1),
      );
    });
  });

  group('upgrade to 51', () {
    late Directory tempDir;
    late File file;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('forgeform_weights');
      file = File('${tempDir.path}/app.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    /// A version-50 install: the weights NOT NULL with the old defaults.
    Future<void> version50({required String rowValues, double? weighIn}) async {
      final old = AppDatabase.test(NativeDatabase(file));
      final ddl = (await old
              .customSelect(
                "SELECT sql FROM sqlite_master WHERE name = 'user_settings'",
              )
              .getSingle())
          .read<String>('sql');
      expect(ddl, contains('"starting_weight" REAL NULL'));
      expect(ddl, contains('"goal_weight" REAL NULL'));
      await old.customStatement('DROP TABLE user_settings');
      await old.customStatement(
        ddl
            .replaceFirst(
              '"starting_weight" REAL NULL',
              '"starting_weight" REAL NOT NULL DEFAULT 80.0',
            )
            .replaceFirst(
              '"goal_weight" REAL NULL',
              '"goal_weight" REAL NOT NULL DEFAULT 70.0',
            ),
      );
      await old.customStatement(
        'INSERT INTO user_settings (daily_calorie_goal, theme_mode, '
        'sync_status$rowValues',
      );
      if (weighIn != null) {
        await old.customStatement(
          'INSERT INTO weight_record (date, weight, server_id, sync_status) '
          "VALUES (0, $weighIn, 'w1', 1)",
        );
      }
      await old.customStatement('PRAGMA user_version = 50');
      await old.close();
    }

    test('the untouched defaults become "not set", and stay clean', () async {
      await version50(rowValues: ") VALUES (2700, 'dark', 1)", weighIn: 68.4);

      final upgraded = AppDatabase.test(NativeDatabase(file));
      addTearDown(upgraded.close);
      final s = (await upgraded.userSettingsDao.getSettings())!;
      expect(s.startingWeight, isNull);
      expect(s.goalWeight, isNull);
      expect(s.themeMode, 'dark');
      // The API clears the same rows itself.
      expect(SyncStatus.fromDb(s.syncStatus), SyncStatus.synced);
    });

    test('a real 80 → 70, logged as a weigh-in of 80, is kept', () async {
      await version50(
        rowValues: ", starting_weight, goal_weight) "
            "VALUES (2700, 'dark', 1, 80.0, 70.0)",
        weighIn: 80.0,
      );

      final upgraded = AppDatabase.test(NativeDatabase(file));
      addTearDown(upgraded.close);
      final s = (await upgraded.userSettingsDao.getSettings())!;
      expect(s.startingWeight, 80.0);
      expect(s.goalWeight, 70.0);
    });
  });
}
