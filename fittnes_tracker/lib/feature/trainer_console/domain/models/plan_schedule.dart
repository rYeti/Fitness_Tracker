import 'package:ForgeForm/core/utils/cycle_calendar.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';

/// How long a Cycle can be laid for, in weeks — the trainee's own plan
/// lengths. A trainer picks any of them for any client: the trainer pays.
const List<int> kScheduleWeekOptions = [4, 8, 12, 26, 52];

/// The schedule a trainer gives a client's plan: Free choice (the client picks
/// each day's workout), or a Cycle of [slots] laid for [weeks] from
/// [startDate]. See `docs/trainer-plan-schedules.md`.
class PlanSchedule {
  final bool isFreeChoice;

  /// One day per entry, repeating: a day's id (a programme day when
  /// assigning, one of the plan's workouts otherwise), or null for rest.
  final List<String?> slots;

  /// A calendar day. Only its year, month and day are ever read.
  final DateTime startDate;

  final int weeks;

  const PlanSchedule({
    required this.isFreeChoice,
    required this.slots,
    required this.startDate,
    this.weeks = 12,
  });

  /// Where every plan starts.
  const PlanSchedule.freeChoice(DateTime startDate)
    : this(isFreeChoice: true, slots: const [], startDate: startDate);

  /// What a Cycle starts as: [dayIds] in order, then rest days to fill a
  /// week (longer, when there are more days than that).
  static List<String?> defaultSlots(List<String> dayIds) => [
    ...dayIds,
    for (var i = dayIds.length; i < 7; i++) null,
  ];

  /// [plan]'s schedule as it stands, for editing from no earlier than
  /// [firstDay]. A Free-choice plan keeps the days its Cycle had, so switching
  /// back offers them again.
  ///
  /// A Cycle that started before [firstDay] is moved to start there, and the
  /// server counts it from that start (`CycleCalendar`), so its days are
  /// turned round to the one [firstDay] already falls on: saving it unchanged
  /// leaves every workout on the weekday it was on, rather than restarting
  /// the rhythm on [firstDay] and shifting each one.
  factory PlanSchedule.of(WorkoutPlanSummary plan, DateTime firstDay) {
    // The server's day is a UTC midnight; its fields are the day. Never toLocal().
    final start = DateTime(plan.startDate.year, plan.startDate.month, plan.startDate.day);
    final weeks = (plan.durationDays ?? 84) ~/ 7;
    var slots = plan.slots;
    if (start.isBefore(firstDay) && slots.isNotEmpty) {
      final offset = calendarDaysBetween(start, firstDay) % slots.length;
      slots = [...slots.sublist(offset), ...slots.sublist(0, offset)];
    }
    return PlanSchedule(
      isFreeChoice: plan.isFreeChoice,
      slots: slots,
      startDate: start.isBefore(firstDay) ? firstDay : start,
      weeks: kScheduleWeekOptions.contains(weeks) ? weeks : 12,
    );
  }

  /// Whether a Cycle has a workout on at least one of its days. A Cycle of
  /// nothing but rest is refused by the server, so the editor says so first.
  bool get hasAWorkout => slots.any((s) => s != null);

  PlanSchedule copyWith({
    bool? isFreeChoice,
    List<String?>? slots,
    DateTime? startDate,
    int? weeks,
  }) => PlanSchedule(
    isFreeChoice: isFreeChoice ?? this.isFreeChoice,
    slots: slots ?? this.slots,
    startDate: startDate ?? this.startDate,
    weeks: weeks ?? this.weeks,
  );

  /// The day as the server reads one: its UTC midnight.
  String get _startDateJson =>
      DateTime.utc(startDate.year, startDate.month, startDate.day).toIso8601String();

  /// The body of `PUT …/workout-plans/{planId}/schedule`.
  Map<String, dynamic> toJson() => {
    'isFreeChoice': isFreeChoice,
    'startDate': _startDateJson,
    if (!isFreeChoice) ...{'slots': slots, 'weeks': weeks},
  };

  /// The `schedule` of a programme assign: null for Free choice, which is
  /// what an assign without one gets.
  Map<String, dynamic>? toAssignJson() => isFreeChoice
      ? null
      : {'startDate': _startDateJson, 'weeks': weeks, 'slots': slots};
}
