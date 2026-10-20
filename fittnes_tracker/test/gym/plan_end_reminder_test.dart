import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/core/services/plan_end_reminder.dart';
import 'package:ForgeForm/core/utils/plan_run_out.dart';
import 'package:ForgeForm/l10n/app_localizations_en.dart';

/// One reminder, a week before the last session of the user's own Cycle, wherever that
/// session now is. The answer comes from the database every time it is asked.
class _Notifications extends Fake implements NotificationService {
  final scheduled = <({DateTime at, String title, String body})>[];
  var cancelled = 0;

  @override
  Future<void> schedulePlanEndReminder({
    required DateTime at,
    required String title,
    required String body,
  }) async => scheduled.add((at: at, title: title, body: body));

  @override
  Future<void> cancelPlanEndReminder() async => cancelled++;
}

void main() {
  late AppDatabase db;
  late _Notifications notifications;
  final text = PlanEndReminderText.of(AppLocalizationsEn());

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    notifications = _Notifications();
  });
  tearDown(() => db.close());

  Future<int> plan({bool trainer = false, bool free = false, List<DateTime> sessions = const []}) async {
    final id = await db.into(db.workoutPlanTable).insert(
      WorkoutPlanTableCompanion.insert(
        name: 'Summer block',
        startDate: DateTime(2026, 10, 19),
        cyclePatternJson: '["Push"]',
        isActive: const Value(true),
        isFreeChoice: Value(free),
        assignedByTrainer: Value(trainer),
      ),
    );
    final workout = await db.into(db.workoutTable).insert(
      WorkoutTableCompanion.insert(name: 'Push', difficulty: 1),
    );
    await db.into(db.workoutPlanWorkoutTable).insert(
      WorkoutPlanWorkoutTableCompanion.insert(planId: id, workoutId: workout),
    );
    for (final day in sessions) {
      await db.into(db.scheduledWorkoutTable).insert(
        ScheduledWorkoutTableCompanion.insert(workoutId: workout, scheduledDate: day, workoutPlanId: Value(id)),
      );
    }
    return id;
  }

  Future<void> arm() => armPlanEndReminder(db: db, notifications: notifications, text: text);

  test('rings a week before the last session, in the words of the app', () async {
    await plan(sessions: [DateTime(2026, 11, 1), DateTime(2026, 11, 20), DateTime(2026, 11, 9)]);

    await arm();

    final reminder = notifications.scheduled.single;
    expect(reminder.at, DateTime(2026, 11, 13, 18));
    expect(reminder.title, 'Your workout plan is ending soon');
    expect(reminder.body, '"Summer block" has its last session in $kPlanRunOutWarningDays days. Open the app to extend it.');
  });

  test('moves with the plan: extending it rings later', () async {
    final id = await plan(sessions: [DateTime(2026, 11, 20)]);
    await arm();
    await db.workoutPlanDao.extendCyclePlan(id, 4, now: DateTime(2026, 11, 20));

    await arm();

    expect(notifications.scheduled.first.at, DateTime(2026, 11, 13, 18));
    expect(notifications.scheduled.last.at.isAfter(notifications.scheduled.first.at), isTrue);
  });

  test('is disarmed when there is no plan of the user\'s that can run out', () async {
    await arm();
    expect(notifications.cancelled, 1);

    await plan(trainer: true, sessions: [DateTime(2026, 11, 20)]);
    await arm();
    expect(notifications.cancelled, 2, reason: 'a trainer\'s plan is the trainer\'s to extend');

    expect(notifications.scheduled, isEmpty);
  });

  test('is disarmed for a Cycle with no sessions yet', () async {
    await plan();

    await arm();

    expect(notifications.scheduled, isEmpty);
    expect(notifications.cancelled, 1);
  });
}
