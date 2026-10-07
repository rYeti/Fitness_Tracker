import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// A check-in week as the server would send it.
CheckInWeekStats fakeStats({
  int planned = 4,
  int completed = 3,
  int? averageCalories = 2140,
  int target = 2300,
  CheckInMacro macro = CheckInMacro.protein,
  int? macroDaysHit = 5,
  int daysLogged = 7,
  double? change = -0.4,
}) => CheckInWeekStats(
  firstDay: DateTime(2026, 8, 17),
  lastDay: DateTime(2026, 8, 23),
  sessionsPlanned: planned,
  sessionsCompleted: completed,
  daysLogged: daysLogged,
  averageCalories: averageCalories,
  averageCalorieTarget: target,
  macro: macro,
  macroDaysHit: macroDaysHit,
  weightChangeKg: change,
);

MyCheckIn fakeCheckIn({
  CheckInStatus status = CheckInStatus.due,
  int? day = 7,
  CheckInWeekStats? stats,
  CheckInSubmission? submission,
}) => MyCheckIn(
  trainerName: 'Dana Whitfield',
  checkInDay: day,
  status: status,
  weekEnding: day == null ? null : DateTime(2026, 8, 23),
  nextCheckIn: day == null ? null : DateTime(2026, 8, 30),
  stats: day == null ? null : (stats ?? fakeStats()),
  submission: submission,
);

class FakeCheckInApi implements CheckInApi {
  MyCheckIn? current = fakeCheckIn();
  Object? fetchError;
  CheckInSubmitError? submitError;
  final fetchedToday = <DateTime>[];
  final submitted = <({int energy, int sleep, String? note})>[];

  /// Held open until completed, to test a second tap landing mid-send.
  Future<void>? submitGate;

  @override
  Future<MyCheckIn?> fetchCurrent(DateTime today) async {
    fetchedToday.add(today);
    if (fetchError != null) throw fetchError!;
    return current;
  }

  @override
  Future<MyCheckIn> submit({
    required DateTime weekEnding,
    required int energy,
    required int sleep,
    String? note,
  }) async {
    await submitGate;
    if (submitError != null) throw submitError!;
    submitted.add((energy: energy, sleep: sleep, note: note));
    return current = fakeCheckIn(
      status: CheckInStatus.submitted,
      submission: CheckInSubmission(
        energy: energy,
        sleep: sleep,
        note: note,
        submittedAt: DateTime(2026, 8, 23, 19),
      ),
    );
  }
}

class FakeNotifications extends Fake implements NotificationService {
  List<DateTime> armed = [];
  String? armedBody;
  int cancels = 0;

  @override
  Future<void> scheduleCheckInReminders({
    required List<DateTime> times,
    required String title,
    required String body,
  }) async {
    armed = times;
    armedBody = body;
  }

  @override
  Future<void> cancelCheckInReminders() async {
    armed = [];
    cancels++;
  }
}
