import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';

WorkoutPlanSummary _plan(Map<String, dynamic> fields) => WorkoutPlanSummary.fromJson({
  'id': 'plan-1',
  'name': 'Block 1',
  'isActive': true,
  'startDate': '2026-10-26T00:00:00Z',
  ...fields,
});

void main() {
  test('a new Cycle is the days in order, padded with rest to a week', () {
    expect(PlanSchedule.defaultSlots(['a', 'b', 'c']), ['a', 'b', 'c', null, null, null, null]);
    expect(PlanSchedule.defaultSlots(List.generate(8, (i) => '$i')), hasLength(8));
  });

  test('a day is sent as its UTC midnight, whatever the device zone', () {
    final schedule = PlanSchedule(
      isFreeChoice: false,
      slots: const ['a', null],
      startDate: DateTime(2026, 10, 26, 23, 30),
      weeks: 4,
    );

    expect(schedule.toJson(), {
      'isFreeChoice': false,
      'startDate': '2026-10-26T00:00:00.000Z',
      'slots': ['a', null],
      'weeks': 4,
    });
    expect(schedule.toAssignJson()!['startDate'], '2026-10-26T00:00:00.000Z');
    expect(PlanSchedule.freeChoice(DateTime(2026, 10, 26)).toAssignJson(), isNull);
  });

  test('a trainer plan reads its slots; a plan the client built reads as none', () {
    final trainers = _plan({
      'isFreeChoice': false,
      'durationDays': 56,
      'assignedByTrainer': true,
      'cyclePatternJson': '["w-1",null,"w-2"]',
    });
    // What the trainee app stores: names, and its own "Rest Day" workout.
    final own = _plan({'isFreeChoice': false, 'cyclePatternJson': '[["Push"],"Rest Day"]'});
    final legacy = _plan({'cyclePatternJson': 'not json'});

    expect(trainers.slots, ['w-1', null, 'w-2']);
    expect(own.slots, isEmpty);
    expect(legacy.slots, isEmpty);
  });

  test('editing a Cycle starts from its own start, or the first day it may change', () {
    final plan = _plan({
      'isFreeChoice': false,
      'durationDays': 56,
      'assignedByTrainer': true,
      'cyclePatternJson': '["w-1",null]',
    });

    final later = PlanSchedule.of(plan, DateTime(2026, 10, 20));
    expect(later.startDate, DateTime(2026, 10, 26));
    expect(later.slots, ['w-1', null]);
    expect(later.weeks, 8);
    expect(PlanSchedule.of(plan, DateTime(2026, 11, 2)).startDate, DateTime(2026, 11, 2));
  });

  test('a Cycle moved to a later start keeps every workout on its day', () {
    // Mon 26 Oct: A, rest, B, rest, C, rest, rest.
    final plan = _plan({
      'isFreeChoice': false,
      'durationDays': 84,
      'assignedByTrainer': true,
      'cyclePatternJson': '["A",null,"B",null,"C",null,null]',
    });

    // Edited on Tue 27th, so it may change from Wed 28th — which is B's day.
    final moved = PlanSchedule.of(plan, DateTime(2026, 10, 28));
    expect(moved.startDate, DateTime(2026, 10, 28));
    expect(moved.slots, ['B', null, 'C', null, null, 'A', null]);
  });

  test('a Cycle switched to Free choice offers its days in its rhythm again', () {
    final plan = _plan({
      'isFreeChoice': true,
      'assignedByTrainer': true,
      'cyclePatternJson': '["A",null,"B"]',
    });

    final schedule = PlanSchedule.of(plan, DateTime(2026, 10, 30));
    expect(schedule.isFreeChoice, isTrue);
    // Four days after the 26th: slot 4 % 3 = 1 comes first.
    expect(schedule.slots, [null, 'B', 'A']);
    expect(schedule.copyWith(isFreeChoice: false).toJson()['slots'], [null, 'B', 'A']);
  });
}
