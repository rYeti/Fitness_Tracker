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
/// What kind of answer a check-in question takes.
enum CheckInQuestionKind {
  rating,
  yesNo,
  text;

  static CheckInQuestionKind parse(Object? value) => values.firstWhere(
    (k) => k.name == value,
    orElse: () => CheckInQuestionKind.text,
  );
}

/// One question a check-in asks: a built-in one, worded in the reader's
/// language from its [builtIn] key, or one the trainer wrote in [text].
///
/// The server mints [id] and keeps it only while the wording stays the same,
/// so a question the trainer rewords is sent without its old id
/// (docs/trainer-weekly-check-in.md §14).
class CheckInQuestion {
  final String? id;
  final CheckInQuestionKind kind;

  /// `energy`, `sleep` or `note`; null for a question the trainer wrote.
  final String? builtIn;
  final String? text;

  const CheckInQuestion({this.id, required this.kind, this.builtIn, this.text});

  factory CheckInQuestion.fromJson(Map<String, dynamic> json) =>
      CheckInQuestion(
        id: json['id'] as String?,
        kind: CheckInQuestionKind.parse(json['kind']),
        builtIn: json['builtIn'] as String?,
        text: json['text'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'builtIn': builtIn,
    'text': text,
  };

  static List<CheckInQuestion> listFromJson(Object? json) => [
    for (final q in (json as List?) ?? const [])
      CheckInQuestion.fromJson(q as Map<String, dynamic>),
  ];

  @override
  bool operator ==(Object other) =>
      other is CheckInQuestion &&
      other.id == id &&
      other.kind == kind &&
      other.builtIn == builtIn &&
      other.text == text;

  @override
  int get hashCode => Object.hash(id, kind, builtIn, text);
}

/// The answer to one question: [rating] for a rating, [yes] for a yes/no,
/// [text] for text (null when left blank).
class CheckInAnswer {
  final CheckInQuestion question;
  final int? rating;
  final bool? yes;
  final String? text;

  const CheckInAnswer({
    required this.question,
    this.rating,
    this.yes,
    this.text,
  });

  factory CheckInAnswer.fromJson(Map<String, dynamic> json) => CheckInAnswer(
    question: CheckInQuestion.fromJson(
      json['question'] as Map<String, dynamic>? ?? const {},
    ),
    rating: (json['rating'] as num?)?.toInt(),
    yes: json['yes'] as bool?,
    text: json['text'] as String?,
  );
}

/// A week's answers, each frozen with the question as it was asked.
class CheckInSubmission {
  final List<CheckInAnswer> answers;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  const CheckInSubmission({
    required this.answers,
    required this.submittedAt,
    this.reviewedAt,
  });

  factory CheckInSubmission.fromJson(Map<String, dynamic> json) =>
      CheckInSubmission(
        answers: [
          for (final a in (json['answers'] as List?) ?? const [])
            CheckInAnswer.fromJson(a as Map<String, dynamic>),
        ],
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

  /// What the client is asked this week.
  final List<CheckInQuestion> questions;
  final CheckInSubmission? submission;

  const MyCheckIn({
    this.trainerName = '',
    this.checkInDay,
    this.status = CheckInStatus.notScheduled,
    this.weekEnding,
    this.nextCheckIn,
    this.stats,
    this.questions = const [],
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
    questions: CheckInQuestion.listFromJson(json['questions']),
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
  static const maxQuestions = 10;
  static const questionMaxLength = 200;
}
