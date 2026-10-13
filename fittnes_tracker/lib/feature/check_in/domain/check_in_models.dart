/// The weekly check-in, as both the trainee app and the Trainer Console read it.
/// See docs/trainer-weekly-check-in.md.
library;

/// A calendar day sent by the API as `yyyy-MM-dd` — a day, not an instant.
///
/// Parsed to a local midnight carrying the same year, month and day, and never
/// converted with `toLocal()`/`toUtc()`: it names a day in the client's own
/// calendar, which is the same day wherever it is read
/// (docs/trainer-console-session-dates.md).
DateTime? parseCheckInDay(Object? value) {
  if (value is! String || value.length < 10) return null;
  final parts = value.substring(0, 10).split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// [day] as the API's `yyyy-MM-dd`, from its own year, month and day.
String checkInDayParam(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Where a check-in week stands.
enum CheckInStatus {
  /// The trainer hasn't chosen a check-in day.
  notScheduled,

  /// The client's first check-in day hasn't come yet.
  upcoming,

  /// Open, and not answered yet.
  due,

  /// A past week nobody answered. Only the console sees this one.
  missed,

  /// Answered, waiting for the trainer.
  submitted,

  /// Answered and marked reviewed.
  reviewed;

  /// Unknown values read as [notScheduled], which shows nothing to act on,
  /// rather than throwing: a newer server can add a status an installed app
  /// doesn't know.
  static CheckInStatus parse(Object? value) => CheckInStatus.values.firstWhere(
    (s) => s.name == value,
    orElse: () => CheckInStatus.notScheduled,
  );

  bool get isAnswered => this == submitted || this == reviewed;
}

/// The macro a check-in counts days on target for.
enum CheckInMacro {
  protein,
  carbs,
  fat;

  static CheckInMacro parse(Object? value) => CheckInMacro.values.firstWhere(
    (m) => m.name == value,
    orElse: () => CheckInMacro.protein,
  );
}

/// One check-in week's figures, computed by the server from the client's logs.
class CheckInWeekStats {
  final DateTime firstDay;
  final DateTime lastDay;
  final int sessionsPlanned;
  final int sessionsCompleted;
  final int daysLogged;

  /// Over the logged days only; null when nothing was logged.
  final int? averageCalories;
  final int averageCalorieTarget;
  final CheckInMacro macro;

  /// Null when the client has no target for [macro] — nothing to measure
  /// against, which is not the same as zero days.
  final int? macroDaysHit;
  final int? averageMacroTarget;
  final int weighIns;
  final double? latestWeightKg;
  final double? weekAverageWeightKg;
  final double? previousWeekAverageWeightKg;

  /// This week's average minus last week's; null unless both weeks have one.
  final double? weightChangeKg;

  const CheckInWeekStats({
    required this.firstDay,
    required this.lastDay,
    this.sessionsPlanned = 0,
    this.sessionsCompleted = 0,
    this.daysLogged = 0,
    this.averageCalories,
    this.averageCalorieTarget = 0,
    this.macro = CheckInMacro.protein,
    this.macroDaysHit,
    this.averageMacroTarget,
    this.weighIns = 0,
    this.latestWeightKg,
    this.weekAverageWeightKg,
    this.previousWeekAverageWeightKg,
    this.weightChangeKg,
  });

  factory CheckInWeekStats.fromJson(Map<String, dynamic> json) =>
      CheckInWeekStats(
        firstDay: parseCheckInDay(json['firstDay']) ?? DateTime(1970),
        lastDay: parseCheckInDay(json['lastDay']) ?? DateTime(1970),
        sessionsPlanned: (json['sessionsPlanned'] as num?)?.toInt() ?? 0,
        sessionsCompleted: (json['sessionsCompleted'] as num?)?.toInt() ?? 0,
        daysLogged: (json['daysLogged'] as num?)?.toInt() ?? 0,
        averageCalories: (json['averageCalories'] as num?)?.toInt(),
        averageCalorieTarget:
            (json['averageCalorieTarget'] as num?)?.toInt() ?? 0,
        macro: CheckInMacro.parse(json['macro']),
        macroDaysHit: (json['macroDaysHit'] as num?)?.toInt(),
        averageMacroTarget: (json['averageMacroTarget'] as num?)?.toInt(),
        weighIns: (json['weighIns'] as num?)?.toInt() ?? 0,
        latestWeightKg: (json['latestWeightKg'] as num?)?.toDouble(),
        weekAverageWeightKg: (json['weekAverageWeightKg'] as num?)?.toDouble(),
        previousWeekAverageWeightKg:
            (json['previousWeekAverageWeightKg'] as num?)?.toDouble(),
        weightChangeKg: (json['weightChangeKg'] as num?)?.toDouble(),
      );
}

/// The client's answers, as stored.
class CheckInSubmission {
  final int energy;
  final int sleep;
  final String? note;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  const CheckInSubmission({
    required this.energy,
    required this.sleep,
    this.note,
    required this.submittedAt,
    this.reviewedAt,
  });

  factory CheckInSubmission.fromJson(Map<String, dynamic> json) =>
      CheckInSubmission(
        energy: (json['energy'] as num?)?.toInt() ?? 0,
        sleep: (json['sleep'] as num?)?.toInt() ?? 0,
        note: json['note'] as String?,
        submittedAt: DateTime.tryParse(json['submittedAt'] as String? ?? '') ??
            DateTime(1970),
        reviewedAt: DateTime.tryParse(json['reviewedAt'] as String? ?? ''),
      );
}

/// What the trainee app shows: the open week, or the one they answered.
class MyCheckIn {
  final String trainerName;

  /// ISO weekday, 1 = Monday … 7 = Sunday — the same numbering as
  /// [DateTime.weekday]. Null when check-ins are off.
  final int? checkInDay;
  final CheckInStatus status;
  final DateTime? weekEnding;
  final DateTime? nextCheckIn;
  final CheckInWeekStats? stats;
  final CheckInSubmission? submission;

  const MyCheckIn({
    this.trainerName = '',
    this.checkInDay,
    this.status = CheckInStatus.notScheduled,
    this.weekEnding,
    this.nextCheckIn,
    this.stats,
    this.submission,
  });

  factory MyCheckIn.fromJson(Map<String, dynamic> json) => MyCheckIn(
    trainerName: json['trainerName'] as String? ?? '',
    checkInDay: (json['checkInDay'] as num?)?.toInt(),
    status: CheckInStatus.parse(json['status']),
    weekEnding: parseCheckInDay(json['weekEnding']),
    nextCheckIn: parseCheckInDay(json['nextCheckIn']),
    stats: json['stats'] is Map<String, dynamic>
        ? CheckInWeekStats.fromJson(json['stats'] as Map<String, dynamic>)
        : null,
    submission: json['submission'] is Map<String, dynamic>
        ? CheckInSubmission.fromJson(json['submission'] as Map<String, dynamic>)
        : null,
  );
}

/// The limits the API enforces on an answer, kept where the request is built.
abstract final class CheckInLimits {
  static const minRating = 1;
  static const maxRating = 5;
  static const noteMaxLength = 1000;
}
