
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/settings/user_settings_limits.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart' show ThemeMode;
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

  test('a theme nobody chose follows the system, here and on the server',
      () async {
    // A row made by something other than the theme setting.
    await db.userSettingsDao.setCalorieGoal(2200);
    await sync.syncAll();

    final s = (await db.userSettingsDao.getSettings())!;
    expect(UserSettingsLimits.themeModeOf(s.themeMode), ThemeMode.system);
    expect((settingsPuts().single as Map)['themeMode'], 'system');

    // And the server's "system" is taken, not dropped as unknown.
    api.changes['settings'] = serverSettings(themeMode: 'system');
    await db.userSettingsDao.updateThemeMode('dark');
    await sync.syncAll();
    await sync.pullAll();
    expect((await db.userSettingsDao.getSettings())!.themeMode, 'system');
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

}
