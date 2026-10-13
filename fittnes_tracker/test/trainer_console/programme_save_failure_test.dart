import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/data/trainer_console_api.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';

import '../sync/fakes.dart';

/// A programme save the API refuses with a 400 is an exercise the trainer can't use only when
/// the body says so (`unknownExerciseIds`); a model-validation 400 (a 15th day, a 201-character
/// name) is any other failed save, not a hunt for an exercise that was never deleted.
void main() {
  Future<Object?> failureOf(Object? body) async {
    const path = 'api/TrainerConsole/programmes';
    final client = FakeApiClient()
      ..postStatuses[path] = 400
      ..postErrorBodies[path] = body;
    try {
      await TrainerConsoleRepository(api: TrainerConsoleApi(client: client)).createProgramme(
        id: 'p1',
        name: 'Block',
        days: const [],
      );
    } catch (e) {
      return e;
    }
    return null;
  }

  test('a 400 naming exercises is an unknown exercise', () async {
    final e = await failureOf({'unknownExerciseIds': ['ex-1']});
    expect(e, isA<WorkoutSaveException>());
    expect((e as WorkoutSaveException).failure, WorkoutSaveFailure.unknownExercise);
  });

  test('any other 400 is left as the refusal it is', () async {
    final e = await failureOf({
      'errors': {'Days': ['too long']},
    });
    expect(e, isA<DioException>());
  });
}
