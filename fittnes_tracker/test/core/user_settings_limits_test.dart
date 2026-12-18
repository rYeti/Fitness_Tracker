import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/settings/user_settings_limits.dart';
import 'package:ForgeForm/l10n/app_localizations_de.dart';
import 'package:ForgeForm/l10n/app_localizations_en.dart';

/// The API's ranges for settings, where the request body is built and on
/// the screens. A value it refuses held every setting on the phone: the row
/// stayed dirty, the push retried every ten minutes, and the pull stopped
/// taking anyone else's changes. docs/trainee-screens-audit-2026-10.md.
void main() {
  UserSetting row({
    int age = 30,
    int heightCm = 170,
    int calories = 2000,
    double? start = 80,
    double? goal = 70,
    String theme = 'dark',
    String sex = 'female',
    int activity = 1,
    int goalType = 1,
    String name = 'Robert',
  }) => UserSetting(
    id: 1,
    dailyCalorieGoal: calories,
    themeMode: theme,
    name: name,
    age: age,
    heightCm: heightCm,
    sex: sex,
    activityLevel: activity,
    goalType: goalType,
    startingWeight: start,
    goalWeight: goal,
    syncStatus: 2,
    localRev: 0,
  );

  test('a row inside every range is sent as stored', () {
    expect(UserSettingsLimits.requestBody(row()), {
      'dailyCalorieGoal': 2000,
      'themeMode': 'dark',
      'name': 'Robert',
      'age': 30,
      'heightCm': 170,
      'sex': 'female',
      'activityLevel': 1,
      'goalType': 1,
      'startingWeight': 80.0,
      'goalWeight': 70.0,
    });
  });

  test('weights nobody set are sent as null, never a stand-in', () {
    final body = UserSettingsLimits.requestBody(row(start: null, goal: null));
    expect(body['startingWeight'], isNull);
    expect(body['goalWeight'], isNull);
  });

  test('every field outside the API range is moved to its nearest end', () {
    final body = UserSettingsLimits.requestBody(
      row(
        age: 5,
        heightCm: 300,
        calories: 100,
        start: 0,
        goal: 5000,
        theme: 'sepia',
        sex: '',
        activity: 9,
        goalType: -1,
        name: 'x' * 150,
      ),
    );
    expect(body['age'], 13);
    expect(body['heightCm'], 272);
    expect(body['dailyCalorieGoal'], 500);
    expect(body['startingWeight'], 1.0);
    expect(body['goalWeight'], 1000.0);
    expect(body['themeMode'], 'system');
    expect(body['sex'], 'male');
    expect(body['activityLevel'], 4);
    expect(body['goalType'], 0);
    expect((body['name'] as String).length, 100);
  });

  group('screens refuse out loud, with the range', () {
    final en = AppLocalizationsEn();
    final de = AppLocalizationsDe();

    test('age', () {
      expect(UserSettingsLimits.ageError('30', en), isNull);
      expect(UserSettingsLimits.ageError('5', en), 'Age must be between 13 and 120');
      expect(UserSettingsLimits.ageError('', en), isNotNull);
      expect(
        UserSettingsLimits.ageError('5', de),
        'Das Alter muss zwischen 13 und 120 liegen',
      );
    });

    test('height, calorie goal and weight', () {
      expect(UserSettingsLimits.heightError('300', en), contains('272'));
      expect(UserSettingsLimits.heightError('182', en), isNull);
      expect(UserSettingsLimits.calorieGoalError('100', en), contains('500'));
      expect(UserSettingsLimits.calorieGoalError('2900', en), isNull);
      expect(UserSettingsLimits.weightError('0', en), isNotNull);
      // A decimal comma is a weight, not an error.
      expect(UserSettingsLimits.weightError('82,5', de), isNull);
      expect(UserSettingsLimits.parseWeight('82,5'), 82.5);
    });
  });
}
