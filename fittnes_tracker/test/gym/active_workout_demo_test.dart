import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/theme_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';

import '../exercise_demo/demo_fakes.dart';
import 'active_workout_harness.dart';

/// Where the trainee finds their trainer's demo while training, and that the
/// button costs the screen nothing when there is none.
void main() {
  late AppDatabase db;
  late ThemeProvider themes;
  late FakeExerciseDemoApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({'rest_timer_enabled': false});
    db = AppDatabase.test(NativeDatabase.memory());
    themes = ThemeProvider(db);
    api = FakeExerciseDemoApi();
  });

  tearDown(() => db.close());

  testWidgets('opening the workout asks for its demos to be fetched ahead', (
    tester,
  ) async {
    // The Wi-Fi rule and the download live in the provider (its own tests);
    // here, only that the workout hands it its exercises once the list is in.
    final scheduled =
        (await tester.runAsync(() => givenAWorkoutOfTwoSets(db)))!;
    final squat =
        (await tester.runAsync(
          () => db.select(db.exerciseTable).get(),
        ))!.single;
    api.forMeList = [clientMedia(exerciseId: squat.serverId!)];
    final demos = _SpyDemos(api);
    addTearDown(demos.dispose);

    await pumpActiveWorkout(
      tester,
      db,
      scheduled,
      theme: themes.lightTheme,
      demos: demos,
    );
    await tester.pump();

    expect(demos.prefetched, [
      [squat.serverId],
    ]);
    expect(demos.hasAny, isTrue, reason: 'after the list was read, not before');
    await tester.pump(const Duration(seconds: 1));
  });
}

class _SpyDemos extends ClientDemoProvider {
  _SpyDemos(FakeExerciseDemoApi api) : super(api: api);
  final List<List<String?>> prefetched = [];

  @override
  Future<void> prefetch(Iterable<String?> serverIds) async {
    expect(hasAny, isTrue);
    prefetched.add(serverIds.toList());
  }
}
