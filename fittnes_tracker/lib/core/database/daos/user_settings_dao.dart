import 'package:drift/drift.dart';
import '../../app_database.dart';

part 'user_settings_dao.g.dart';

/// The one settings row.
///
/// Every writer here inserts the row when there is none — as `pending`, the
/// column's default — and otherwise writes only the fields it changes. It
/// never writes the row back whole: `sync_status` and `local_rev` belong to
/// the sync engine and the database's triggers (`sync_triggers.dart`), and a
/// whole-row write would put back whatever they were when the row was read.
@DriftAccessor(tables: [UserSettings])
class UserSettingsDao extends DatabaseAccessor<AppDatabase>
    with _$UserSettingsDaoMixin {
  UserSettingsDao(super.db);

  Future<UserSetting?> getSettings() async {
    final rows = await (select(userSettings)..limit(1)).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Inserts [insert] when there is no row, else writes [changes] to it.
  Future<int> _upsert(
    UserSettingsCompanion insert,
    UserSettingsCompanion changes,
  ) async {
    final settings = await getSettings();
    if (settings == null) return into(userSettings).insert(insert);
    await (update(userSettings)
      ..where((t) => t.id.equals(settings.id))).write(changes);
    return 1;
  }

  Future<int> setCalorieGoal(int goal) => _upsert(
    UserSettingsCompanion.insert(dailyCalorieGoal: Value(goal)),
    UserSettingsCompanion(dailyCalorieGoal: Value(goal)),
  );

  /// The user's own goals, all of them: the training-day calories into the
  /// calorie goal, the rest into `own_goals_json` (docs/own-nutrition-goals.md).
  Future<int> setOwnGoals(String encoded, int calories) => _upsert(
    UserSettingsCompanion.insert(
      dailyCalorieGoal: Value(calories),
      ownGoalsJson: Value(encoded),
    ),
    UserSettingsCompanion(
      dailyCalorieGoal: Value(calories),
      ownGoalsJson: Value(encoded),
    ),
  );

  // Update profile fields (name, age, heightCm, sex, activityLevel, goalType)
  Future<int> updateProfile({
    String? name,
    int? age,
    int? heightCm,
    String? sex,
    int? activityLevel,
    int? goalType,
    double? startingWeight,
    double? goalWeight,
  }) => _upsert(
    UserSettingsCompanion.insert(
      dailyCalorieGoal: const Value(2000),
      name: Value(name ?? ''),
      age: Value(age ?? 30),
      heightCm: Value(heightCm ?? 170),
      sex: Value(sex ?? 'male'),
      activityLevel: Value(activityLevel ?? 1),
      goalType: Value(goalType ?? 1),
      startingWeight: Value(startingWeight ?? 80.0),
      goalWeight: Value(goalWeight ?? 70.0),
    ),
    UserSettingsCompanion(
      name: Value.absentIfNull(name),
      age: Value.absentIfNull(age),
      heightCm: Value.absentIfNull(heightCm),
      sex: Value.absentIfNull(sex),
      activityLevel: Value.absentIfNull(activityLevel),
      goalType: Value.absentIfNull(goalType),
      startingWeight: Value.absentIfNull(startingWeight),
      goalWeight: Value.absentIfNull(goalWeight),
    ),
  );

  // Update weight goals specifically
  Future<int> updateWeightGoals({
    required double startingWeight,
    required double goalWeight,
  }) => _upsert(
    UserSettingsCompanion.insert(
      dailyCalorieGoal: const Value(2000),
      startingWeight: Value(startingWeight),
      goalWeight: Value(goalWeight),
    ),
    UserSettingsCompanion(
      startingWeight: Value(startingWeight),
      goalWeight: Value(goalWeight),
    ),
  );

  Future<void> updateThemeMode(String mode) => _upsert(
    UserSettingsCompanion.insert(themeMode: Value(mode)),
    UserSettingsCompanion(themeMode: Value(mode)),
  );
}
