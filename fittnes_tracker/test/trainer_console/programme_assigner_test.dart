import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';

import 'fakes.dart';

/// Assigning a programme is one request that makes a whole plan, so the one thing
/// that must hold is that asking twice never makes two. The console gives the
/// copy an id, and a retry names the same one — but only when the first request
/// may have made it. After a refusal a kept id would be refused again on every
/// tap until the console was reloaded; after a timeout a fresh one would leave
/// the client two plans.
void main() {
  const programme = Programme(
    id: 'prog-1',
    name: 'Strength Block',
    description: '',
    days: [],
  );

  FakeTrainerConsoleRepository repo() =>
      FakeTrainerConsoleRepository(programmes: const [programme]);

  DioException answered(int status) {
    final options = RequestOptions(path: 'api/TrainerConsole');
    return DioException(
      requestOptions: options,
      response: Response(requestOptions: options, statusCode: status),
    );
  }

  DioException timedOut() => DioException(
    requestOptions: RequestOptions(path: 'api/TrainerConsole'),
    type: DioExceptionType.receiveTimeout,
  );

  test('an assign answers with the plan the client now has', () async {
    final repository = repo();
    final assigner = ProgrammeAssigner(repository: repository);

    final outcome = await assigner.assign('prog-1', 'client-1', makeActive: true);

    expect(outcome, isA<ProgrammeAssigned>());
    final plan = (outcome as ProgrammeAssigned).plan;
    expect(plan.name, 'Strength Block');
    expect(repository.assigned.single.planId, plan.id);
    expect(repository.assigned.single.makeActive, isTrue);
  });

  test('making it the current plan is the caller\'s choice', () async {
    final repository = repo();
    final assigner = ProgrammeAssigner(repository: repository);

    await assigner.assign('prog-1', 'client-1', makeActive: false);

    expect(repository.assigned.single.makeActive, isFalse);
  });

  group('the id the copy is sent under', () {
    Future<({String first, String second})> assignTwice(Object failure) async {
      final repository = repo()..assignFailure = failure;
      final assigner = ProgrammeAssigner(repository: repository);
      await assigner.assign('prog-1', 'client-1', makeActive: true);
      await assigner.assign('prog-1', 'client-1', makeActive: true);
      return (
        first: repository.assigned[0].planId,
        second: repository.assigned[1].planId,
      );
    }

    test('is kept when the request may have made the plan', () async {
      for (final failure in [timedOut(), answered(503)]) {
        final ids = await assignTwice(failure);

        // The retry resolves to the plan the first attempt may have made.
        expect(ids.second, ids.first, reason: '$failure');
      }
    });

    test('is dropped when the server refused it', () async {
      // 409: the id is someone else's. 410: the client deleted that copy. 404, 402,
      // 400: nothing was made. A kept id would only be refused the same way.
      for (final status in [400, 402, 404, 409, 410]) {
        final ids = await assignTwice(answered(status));

        expect(ids.second, isNot(ids.first), reason: '$status');
      }
    });

    test('is dropped once an assign is answered, so the next one is a new copy', () async {
      final repository = repo();
      final assigner = ProgrammeAssigner(repository: repository);

      await assigner.assign('prog-1', 'client-1', makeActive: true);
      await assigner.assign('prog-1', 'client-1', makeActive: true);

      expect(repository.assigned[1].planId, isNot(repository.assigned[0].planId));
    });

    test('is its own for each client', () async {
      final repository = repo();
      final assigner = ProgrammeAssigner(repository: repository);

      await assigner.assign('prog-1', 'client-1', makeActive: true);
      await assigner.assign('prog-1', 'client-2', makeActive: true);

      expect(repository.assigned[1].planId, isNot(repository.assigned[0].planId));
    });
  });

  test('a second tap while the first is in flight sends nothing', () async {
    final gate = Completer<void>();
    final repository = repo()..assignGate = gate;
    final assigner = ProgrammeAssigner(repository: repository);

    final first = assigner.assign('prog-1', 'client-1', makeActive: true);
    expect(assigner.isAssigning('prog-1', 'client-1'), isTrue);
    final second = await assigner.assign('prog-1', 'client-1', makeActive: true);

    expect(second, isA<ProgrammeAssignAlreadyRunning>());
    gate.complete();
    expect(await first, isA<ProgrammeAssigned>());
    expect(repository.assigned, hasLength(1));
    expect(assigner.isAssigning('prog-1', 'client-1'), isFalse);
  });

  group('what a failure is called', () {
    Future<ConsoleError> failureOf(Object failure) async {
      final repository = repo()..assignFailure = failure;
      final outcome = await ProgrammeAssigner(
        repository: repository,
      ).assign('prog-1', 'client-1', makeActive: true);
      return (outcome as ProgrammeAssignFailed).error;
    }

    test('a lapsed licence says so, since trying again cannot help', () async {
      expect(await failureOf(answered(402)), ConsoleError.licenceLapsed);
    });

    test('a programme naming an exercise that is gone says so', () async {
      expect(
        await failureOf(const WorkoutSaveException(WorkoutSaveFailure.unknownExercise)),
        ConsoleError.programmeMissingExercise,
      );
    });

    test('anything else is a failed assign', () async {
      expect(await failureOf(answered(500)), ConsoleError.assignProgramme);
      expect(await failureOf(timedOut()), ConsoleError.assignProgramme);
    });
  });
}
