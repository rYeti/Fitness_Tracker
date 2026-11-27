import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/nutrition_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/workout_builder_provider.dart';

import 'fakes.dart';

/// A refresh against a pane that also loads and writes: which answer wins,
/// what a changed plan does to the Workout Builder, and what a day switch
/// does to a pin still being saved. `docs/sync-architecture.md` §52–§53.
///
/// Every test here uses only what the providers exposed before the fixes,
/// and each was run against the code before them and failed there — except
/// the three that say they held before too.

/// Answers a held read with what the server held when the request arrived,
/// once released: a read whose answer is still on its way back when a later
/// change is committed.
class _HeldRepository extends FakeTrainerConsoleRepository {
  _HeldRepository({
    super.workoutSummary,
    super.clientWorkouts,
    super.saveWorkoutFailure,
  });

  /// Holds each workouts read from now on, until [release]d.
  bool holdWorkouts = false;
  final _held = <Completer<void>>[];

  /// Holds each workout save from now on, until completed.
  Completer<void>? saveGate;

  void release(int read) => _held[read].complete();

  /// What the server holds from now on.
  void serverHolds(List<ClientWorkout> workouts) {
    clientWorkouts
      ..clear()
      ..addAll(workouts);
  }

  @override
  Future<List<ClientWorkout>> getClientWorkouts(String clientId) async {
    final atArrival = List.of(await super.getClientWorkouts(clientId));
    if (holdWorkouts) {
      final held = Completer<void>();
      _held.add(held);
      await held.future;
    }
    return atArrival;
  }

  @override
  Future<ClientWorkout> updateClientWorkout(
    String clientId,
    String workoutId, {
    required String name,
    String? description,
    required int difficulty,
    required int estimatedDurationMinutes,
    required List<ClientWorkoutExerciseDraft> exercises,
  }) async {
    await saveGate?.future;
    return super.updateClientWorkout(
      clientId,
      workoutId,
      name: name,
      description: description,
      difficulty: difficulty,
      estimatedDurationMinutes: estimatedDurationMinutes,
      exercises: exercises,
    );
  }
}

WorkoutPlanSummary _plan(String id) => WorkoutPlanSummary(
  id: id,
  name: id == 'plan-1' ? 'Push / Pull / Legs' : 'Upper / Lower',
  isActive: true,
  startDate: DateTime(2026, 7, 1),
);

ClientWorkoutSummary _summaryWith(String? planId) => ClientWorkoutSummary(
  currentPlan: planId == null ? null : _plan(planId),
  attendance: const [],
  strengthProgression: const [],
);

ClientWorkout _day(
  String name, {
  String id = 'workout-1',
  String planId = 'plan-1',
}) => ClientWorkout(
  id: id,
  name: name,
  difficulty: 1,
  estimatedDurationMinutes: 60,
  planIds: [planId],
  exercises: const [],
);

/// Lets every answer that isn't held arrive, and whatever it starts run.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Holds each pin write until the test settles it, one by one.
class _PinWrites extends FakeTrainerConsoleRepository {
  _PinWrites() : super(nutrition: fakeNutrition(micronutrientsLocked: false));

  final writes = <Completer<void>>[];

  /// What each write sent, and for whom, in the order they went out.
  final sent = <List<String>>[];
  final clients = <String>[];

  @override
  Future<void> setClientNutrientPins(
    String clientId,
    List<String> nutrientKeys,
  ) {
    final write = Completer<void>();
    writes.add(write);
    sent.add(nutrientKeys);
    clients.add(clientId);
    return write.future;
  }
}

/// Keeps the pins a write saves, as the server does, so a read made after it
/// carries them.
class _SavesPins extends FakeTrainerConsoleRepository {
  _SavesPins() : super(nutrition: fakeNutrition(micronutrientsLocked: false));

  @override
  Future<void> setClientNutrientPins(
    String clientId,
    List<String> nutrientKeys,
  ) async {
    await super.setClientNutrientPins(clientId, nutrientKeys);
    nutrition = fakeNutrition(
      totalCalories: nutrition!.totalCalories,
      micronutrientsLocked: false,
      pinnedNutrients: nutrientKeys,
    );
  }
}

void main() {
  group('the Workout Builder orders its reads', () {

    // Held before the fixes too, by the epoch every write bumped by hand; it
    // is here because that rule now lives in PaneReads.write instead.
    test('a refresh that started before a save never puts the old day back', () async {
      final repository = _HeldRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');

      repository.holdWorkouts = true;
      final refreshing = builder.refresh('client-1');
      await _settle();
      repository.holdWorkouts = false;
      builder.updateDayName('Push Day (heavy)');
      expect(await builder.saveDraft('client-1'), isTrue);

      repository.release(0);
      await refreshing;
      await _settle();

      expect(builder.draft?.name, 'Push Day (heavy)');
      expect(builder.isDraftDirty, isFalse);
    });

    test('a refresh a failed save overlapped is read again after it', () async {
      final repository = _HeldRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [
          _day('Push Day'),
          _day('Pull Day', id: 'workout-2'),
        ],
        saveWorkoutFailure: const WorkoutSaveException(
          WorkoutSaveFailure.other,
        ),
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      builder.updateDayName('Push Day (heavy)');

      // The client renames their other day, and the refresh that brings it
      // is still reading when the trainer's save goes out — and fails, so no
      // event of its own follows.
      repository
        ..serverHolds([_day('Push Day'), _day('Pull Day B', id: 'workout-2')])
        ..holdWorkouts = true;
      final refreshing = builder.refresh('client-1');
      await _settle();
      expect(await builder.saveDraft('client-1'), isFalse);

      repository.holdWorkouts = false;
      repository.release(0);
      await refreshing;
      await _settle();

      expect(builder.planWorkouts.map((w) => w.name), contains('Pull Day B'));
      expect(builder.draft?.name, 'Push Day (heavy)', reason: 'still theirs');
    });

    test('a refresh asked for during a save runs once the save settles', () async {
      final repository = _HeldRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [
          _day('Push Day'),
          _day('Pull Day', id: 'workout-2'),
        ],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      builder.updateDayName('Push Day (heavy)');

      final save = Completer<void>();
      repository.saveGate = save;
      final saving = builder.saveDraft('client-1');
      await _settle();
      repository.serverHolds([
        _day('Push Day'),
        _day('Pull Day B', id: 'workout-2'),
      ]);
      await builder.refresh('client-1');

      save.complete();
      expect(await saving, isTrue);
      await _settle();

      expect(
        builder.planWorkouts.map((w) => w.name),
        containsAll(['Push Day (heavy)', 'Pull Day B']),
      );
      expect(builder.isDraftDirty, isFalse);
    });
  });

  group('a days read a write overlapped', () {
    // The trainer's save lands while the days are being read, and the read
    // answers with what the server held before it. PaneReads applies a
    // load across a write; the builder's days read must not.
    late _HeldRepository repository;
    late WorkoutBuilderProvider builder;

    setUp(() async {
      repository = _HeldRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
      );
      builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      builder.updateDayName('Push Day (heavy)');
    });

    test('is read again, not applied', () async {
      repository.holdWorkouts = true;
      final days = builder.loadDays('client-1');
      await _settle();
      repository.holdWorkouts = false;
      expect(await builder.saveDraft('client-1'), isTrue);

      repository.release(0);
      await days;
      await _settle();

      expect(builder.planWorkouts.single.name, 'Push Day (heavy)');
      expect(builder.draft?.name, 'Push Day (heavy)');
      expect(builder.isLoadingDays, isFalse);
    });

    test('taken over by a refresh never puts the pre-save day back', () async {
      repository.holdWorkouts = true;
      final days = builder.loadDays('client-1');
      await _settle();
      // The refresh arrives while the days read is out, and takes it over.
      final refreshing = builder.refresh('client-1');
      await _settle();
      repository.holdWorkouts = false;
      expect(await builder.saveDraft('client-1'), isTrue);

      repository
        ..release(0)
        ..release(1);
      await days;
      await refreshing;
      await _settle();

      expect(builder.draft?.name, 'Push Day (heavy)');
      expect(builder.isDraftDirty, isFalse);
      expect(builder.planWorkouts.single.name, 'Push Day (heavy)');
      expect(builder.isLoadingDays, isFalse);
    });

  });

  test('a client switch doesn\'t make the new client\'s days wait on the last one\'s write', () async {
    final repository = _HeldRepository(
      workoutSummary: _summaryWith('plan-1'),
      clientWorkouts: [_day('Push Day')],
    );
    final builder = WorkoutBuilderProvider(repository: repository);
    await builder.load('client-a');
    final write = Completer<void>();
    repository.writeGate = write;
    builder.updateDayName('Push Day (heavy)');
    final saving = builder.saveDraft('client-a');

    await builder.load('client-b');
    await _settle();

    expect(builder.isLoadingDays, isFalse);
    expect(builder.draft?.name, 'Push Day');

    write.complete();
    await saving;
  });

  group('the Workout Builder follows a plan that changed elsewhere', () {
    test('a plan that appears ends the create flow, as a load would', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith(null),
        clientWorkouts: [_day('Push Day')],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      expect(builder.isNew, isTrue, reason: 'no plan: the create flow');

      repository.workoutSummary = _summaryWith('plan-1');
      await builder.refresh('client-1');

      expect(builder.isNew, isFalse);
      expect(builder.currentPlan?.id, 'plan-1');
      expect(builder.draft?.name, 'Push Day', reason: 'on its first day');
    });

    test('a first load that failed recovers on a refresh', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
        programmes: const [
          Programme(
            id: 'ppl',
            name: 'Push / Pull / Legs',
            description: 'Hypertrophy',
            days: [],
          ),
        ],
      )..throwOnWorkoutSummary = true;
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      expect(builder.error, isNotNull);

      repository.throwOnWorkoutSummary = false;
      await builder.refresh('client-1');

      expect(builder.error, isNull);
      expect(builder.programmes, isNotEmpty);
      expect(builder.currentPlan?.id, 'plan-1');
      expect(builder.draft?.name, 'Push Day');
    });

    test('days that failed to load recover on a refresh, on the first day', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
      )..throwOnClientWorkouts = true;
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      expect(builder.daysError, isNotNull);

      repository.throwOnClientWorkouts = false;
      await builder.refresh('client-1');

      expect(builder.daysError, isNull);
      expect(builder.draft?.name, 'Push Day', reason: 'where loadDays lands');
    });

    test('a new plan opens a day that is in it', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [
          _day('Push Day'),
          _day('Upper', id: 'workout-2', planId: 'plan-2'),
        ],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      expect(builder.selectedWorkoutId, 'workout-1');

      repository.workoutSummary = _summaryWith('plan-2');
      await builder.refresh('client-1');

      expect(builder.currentPlan?.id, 'plan-2');
      expect(builder.selectedWorkoutId, 'workout-2');
      expect(builder.draft?.name, 'Upper');
    });

    // The exception, not a regression: it held before the fixes too.
    test('a new plan leaves a day with unsaved edits open', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [
          _day('Push Day'),
          _day('Upper', id: 'workout-2', planId: 'plan-2'),
        ],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      builder.updateDayName('Push Day (heavy)');

      repository.workoutSummary = _summaryWith('plan-2');
      await builder.refresh('client-1');

      expect(builder.currentPlan?.id, 'plan-2');
      expect(builder.planWorkouts.single.name, 'Upper');
      expect(builder.draft?.name, 'Push Day (heavy)');
      expect(builder.isDraftDirty, isTrue);
    });

    // Also an exception: the create flow the trainer opened over a plan is
    // theirs, like a draft.
    test('a create flow the trainer opened stays open', () async {
      final repository = FakeTrainerConsoleRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
      );
      final builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-1');
      builder.startNewPlan();

      await builder.refresh('client-1');

      expect(builder.isNew, isTrue);
    });
  });

  group('a Workout Builder write that answers after a client switch', () {
    // The trainer acts on client A, then switches to client B while the
    // request is still in flight. Whatever A's answer says belongs to A.
    late _HeldRepository repository;
    late WorkoutBuilderProvider builder;
    late Completer<void> write;

    setUp(() async {
      repository = _HeldRepository(
        workoutSummary: _summaryWith('plan-1'),
        clientWorkouts: [_day('Push Day')],
      );
      builder = WorkoutBuilderProvider(repository: repository);
      await builder.load('client-a');
      write = Completer<void>();
      repository.writeGate = write;
    });

    Future<void> switchToClientB() async {
      await _settle();
      await builder.load('client-b');
      expect(builder.loadedClientId, 'client-b');
    }

    test('a plan delete leaves the new client\'s plan alone', () async {
      final deleting = builder.deletePlan('client-a');
      await switchToClientB();

      write.complete();
      expect(await deleting, isFalse, reason: 'nothing changed on screen');

      // Before, B's builder dropped its plan and opened the create flow, and
      // a plan created there would have been B's second.
      expect(repository.deletedPlanIds, ['plan-1'], reason: 'A\'s was sent');
      expect(builder.currentPlan?.id, 'plan-1');
      expect(builder.isNew, isFalse);
      expect(builder.draft?.name, 'Push Day');
    });

    test('a saved day stays out of the new client\'s editor', () async {
      builder.updateDayName('Push Day (heavy)');
      final saving = builder.saveDraft('client-a');
      await switchToClientB();

      write.complete();
      expect(await saving, isFalse);

      expect(builder.draft?.name, 'Push Day');
      expect(builder.isDraftDirty, isFalse);
      expect(builder.planWorkouts.map((w) => w.name), ['Push Day']);
      expect(builder.isSavingDay, isFalse);
    });

    test('a created exercise stays out of the new client\'s library', () async {
      final creating = builder.createExercise('client-a', name: 'Landmine Press');
      await switchToClientB();

      write.complete();
      expect(await creating, isNull);

      expect(
        builder.exerciseLibrary.map((e) => e.name),
        isNot(contains('Landmine Press')),
      );
    });

    test('A\'s plan error is not shown on B', () async {
      final deleting = builder.deletePlan('client-a');
      write.completeError(Exception('boom'));
      expect(await deleting, isFalse);
      expect(builder.planError, isNotNull);

      await switchToClientB();

      expect(builder.planError, isNull);
    });

  });

  group('a nutrient pin being saved', () {
    NutritionProvider nutritionOf(FakeTrainerConsoleRepository repository) =>
        NutritionProvider(repository: repository);

    FakeTrainerConsoleRepository repositoryWithNoPins() =>
        FakeTrainerConsoleRepository(
          nutrition: fakeNutrition(micronutrientsLocked: false),
        );

    test('stays pinned when the day changes and the read answers after the write', () async {
      final repository = repositoryWithNoPins();
      final nutrition = nutritionOf(repository);
      await nutrition.load('client-1');

      final write = Completer<void>();
      repository.pinGate = write;
      final pinning = nutrition.togglePin('client-1', 'vitaminD');
      expect(nutrition.summary?.pinnedNutrients, ['vitaminD']);

      // The trainer pages to the previous day at once. Its GET is served
      // before the PUT commits, so it carries the old pins.
      final read = Completer<void>();
      repository.gate = read;
      nutrition.previousDay('client-1');
      await _settle();

      write.complete();
      await pinning;
      read.complete();
      await _settle();

      expect(nutrition.summary?.pinnedNutrients, ['vitaminD']);
    });

    test('stays pinned when the day changes and the read answers first', () async {
      final repository = repositoryWithNoPins();
      final nutrition = nutritionOf(repository);
      await nutrition.load('client-1');

      final write = Completer<void>();
      repository.pinGate = write;
      final pinning = nutrition.togglePin('client-1', 'vitaminD');
      nutrition.previousDay('client-1');
      await _settle();

      write.complete();
      await pinning;
      await _settle();

      expect(nutrition.summary?.pinnedNutrients, ['vitaminD']);
    });

    test('a refresh it overlapped is read again once it settles', () async {
      final repository = _SavesPins();
      final nutrition = nutritionOf(repository);
      await nutrition.load('client-1');

      // The client logs a meal; the refresh that brings it is still reading
      // when the trainer pins a nutrient.
      repository.nutrition = fakeNutrition(
        totalCalories: 2100,
        micronutrientsLocked: false,
      );
      final read = Completer<void>();
      repository.gate = read;
      final refreshing = nutrition.load('client-1', keepShown: true);
      await _settle();
      final write = Completer<void>();
      repository.pinGate = write;
      final pinning = nutrition.togglePin('client-1', 'vitaminD');

      repository.gate = null;
      read.complete();
      await refreshing;
      write.complete();
      await pinning;
      await _settle();

      expect(nutrition.summary?.totalCalories, 2100);
      expect(nutrition.summary?.pinnedNutrients, ['vitaminD']);
    });

    group('toggled again while a write is in flight, from no pins:', () {
      // Vitamin D, then iron. Each write sends the whole set, one at a
      // time, so the answers arrive in the order the writes went out and
      // the server holds whatever was sent last and succeeded.
      late _PinWrites repository;
      late NutritionProvider nutrition;
      late Future<void> sending;

      setUp(() async {
        repository = _PinWrites();
        nutrition = nutritionOf(repository);
        await nutrition.load('client-1');
        sending = nutrition.togglePin('client-1', 'vitaminD');
        await nutrition.togglePin('client-1', 'iron');
        expect(nutrition.summary?.pinnedNutrients, ['vitaminD', 'iron']);
      });

      void fail(int write) => repository.writes[write].completeError(Exception('boom'));

      test('only one write is in flight, and the toggle is sent next', () async {
        expect(repository.writes, hasLength(1), reason: 'one at a time');
        expect(repository.sent.single, ['vitaminD']);

        repository.writes[0].complete();
        await _settle();
        expect(repository.writes, hasLength(2));
        expect(repository.sent[1], ['vitaminD', 'iron']);

        repository.writes[1].complete();
        await sending;
        expect(nutrition.summary?.pinnedNutrients, ['vitaminD', 'iron']);
        expect(nutrition.pinError, isNull);
      });

      test('the last write failing puts back the set the first one saved', () async {
        repository.writes[0].complete();
        await _settle();
        fail(1);
        await sending;

        expect(nutrition.summary?.pinnedNutrients, ['vitaminD']);
        expect(nutrition.pinError, isNotNull);
      });
    });

  });

}
