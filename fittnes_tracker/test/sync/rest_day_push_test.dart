import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:ForgeForm/core/workouts/workout_limits.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// The plan wizard made the shared "Rest Day" with a 0-minute duration, which
/// `WorkoutRequestDto`'s `[Range(1, 1440)]` refuses. The workout stayed
/// pending for ever, and every rest day of the plan waited behind it
/// (docs/mobile-data-usage.md §11).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _ValidatingApiClient api;
  late SyncService sync;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncService.resetForTesting();
    db = AppDatabase.test(NativeDatabase.memory());
    api = _ValidatingApiClient()..stubEmptyPull();
    sync = SyncService(
      db: db,
      apiClient: api,
      mealTemplateDao: MealTemplateDao(db),
    );
  });

  tearDown(() => db.close());

  test('a Rest Day stored with 0 minutes is sent with 1, and its rest days '
      'follow it in the same push', () async {
    final planId = await db.into(db.workoutPlanTable).insert(
      WorkoutPlanTableCompanion.insert(
        name: 'Block',
        startDate: DateTime(2026, 10, 19),
        cyclePatternJson: '["Push","Rest Day"]',
        isActive: const Value(true),
        durationDays: const Value(14),
      ),
    );
    final restId = await db.into(db.workoutTable).insert(
      WorkoutTableCompanion.insert(
        name: 'Rest Day',
        difficulty: 0,
        isTemplate: const Value(true),
        estimatedDurationMinutes: const Value(0),
      ),
    );
    await db.into(db.scheduledWorkoutTable).insert(
      ScheduledWorkoutTableCompanion.insert(
        workoutId: restId,
        templateWorkoutId: Value(restId),
        scheduledDate: DateTime(2026, 10, 20),
        workoutPlanId: Value(planId),
      ),
    );

    await sync.syncAll();

    final sent =
        api.posts.singleWhere((p) => p.path == 'api/Workout').data as Map;
    expect(sent['estimatedDurationMinutes'], 1);
    final rest =
        await (db.select(db.workoutTable)
          ..where((w) => w.id.equals(restId))).getSingle();
    expect(rest.syncStatus, SyncStatus.synced.index);
    expect(rest.estimatedDurationMinutes, 0, reason: 'the device keeps it');
    expect(api.posts.where((p) => p.path == 'api/ScheduledWorkout'), hasLength(1));
  });

  test('every field of a workout is sent inside the API ranges', () {
    WorkoutTableData row({
      String name = 'Push',
      String? description,
      int difficulty = 1,
      int minutes = 60,
    }) => WorkoutTableData(
      id: 1,
      name: name,
      description: description,
      difficulty: difficulty,
      estimatedDurationMinutes: minutes,
      isTemplate: true,
      syncStatus: 0,
      localRev: 0,
    );

    expect(WorkoutLimits.requestBody(row(minutes: 0))['estimatedDurationMinutes'], 1);
    expect(WorkoutLimits.requestBody(row(minutes: 1440))['estimatedDurationMinutes'], 1440);
    expect(WorkoutLimits.requestBody(row(minutes: 5000))['estimatedDurationMinutes'], 1440);
    expect(WorkoutLimits.requestBody(row(difficulty: 3))['difficulty'], 2);
    expect(WorkoutLimits.requestBody(row(name: '  '))['name'], 'Workout');
    expect(WorkoutLimits.requestBody(row(name: 'x' * 250))['name'], hasLength(200));
    expect(
      WorkoutLimits.requestBody(row(description: 'y' * 2500))['description'],
      hasLength(2000),
    );
    expect(WorkoutLimits.requestBody(row())['description'], isNull);
  });

  test('two workouts with the same name: the lookup returns the oldest, '
      'and does not throw', () async {
    // One device's own Rest Day, and another device's, pulled once both push.
    final first = await db.into(db.workoutTable).insert(
      WorkoutTableCompanion.insert(name: 'Rest Day', difficulty: 0),
    );
    await db.into(db.workoutTable).insert(
      WorkoutTableCompanion.insert(name: 'Rest Day', difficulty: 0),
    );

    expect((await db.workoutDao.getWorkoutByNameOrNull('Rest Day'))!.id, first);
  });
}

/// Answers a workout create outside `WorkoutRequestDto`'s ranges with the 400
/// the API's model validation gives it.
class _ValidatingApiClient extends FakeApiClient {
  @override
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    final minutes = data is Map ? data['estimatedDurationMinutes'] : null;
    if (path == 'api/Workout' && minutes is int && (minutes < 1 || minutes > 1440)) {
      posts.add((path: path, data: data));
      final options = RequestOptions(path: path);
      throw DioException(
        requestOptions: options,
        response: Response<dynamic>(requestOptions: options, statusCode: 400),
      );
    }
    return super.post(path, data: data, queryParameters: queryParameters);
  }
}
