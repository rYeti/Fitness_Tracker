// Domain models for the new TrainerConsoleController/WorkoutPlanTemplateController
// endpoints. Field shapes mirror the backend DTOs (see TrainerConsoleDtos.cs);
// fromJson bodies are left as stubs since the backend endpoints themselves
// are still NotImplementedException stubs.

import 'dart:convert';

import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/nutrition/meal_template_limits.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';
import 'package:ForgeForm/core/models/exercise.dart' show localizedExerciseText;
import 'package:ForgeForm/core/models/workout_set.dart';

class TrainerDashboardKpis {
  final int activeClientCount;
  final double avgAdherencePercent;
  final int sessionsThisWeek;

  /// Always 0 today — TrainerRosterService computes the other three but never
  /// assigns this one. Don't surface an "Alerts" tile until it's populated;
  /// a permanent zero reads as "nothing is wrong", which isn't known.
  final int alertCount;

  const TrainerDashboardKpis({
    required this.activeClientCount,
    required this.avgAdherencePercent,
    required this.sessionsThisWeek,
    required this.alertCount,
  });

  factory TrainerDashboardKpis.fromJson(Map<String, dynamic> json) {
    return TrainerDashboardKpis(
      activeClientCount: json['activeClientCount'] as int? ?? 0,
      avgAdherencePercent:
          (json['avgAdherencePercent'] as num?)?.toDouble() ?? 0,
      sessionsThisWeek: json['sessionsThisWeek'] as int? ?? 0,
      alertCount: json['alertCount'] as int? ?? 0,
    );
  }
}

/// One Dashboard roster row — the relationship plus its training stats.
class TrainerRosterEntry {
  final String clientId;
  final String clientName;
  final String? programLabel;

  /// 0-100, or null when nothing was scheduled in the window. Null is "no
  /// data", which the UI must not render as 0%.
  final double? adherencePercent;

  /// A calendar day sent as a UTC midnight, not an instant — read its fields as
  /// they are, never `toLocal()`. See [ClientSessionSummary.date].
  final DateTime? lastSessionDate;

  /// The day the client's active plan runs out — a UTC-midnight day like
  /// [lastSessionDate], read by its fields — when the trainer laid it as a
  /// Cycle; null for any other plan. See `planRunOut`.
  final DateTime? planEndsOn;

  const TrainerRosterEntry({
    required this.clientId,
    required this.clientName,
    this.programLabel,
    this.adherencePercent,
    this.lastSessionDate,
    this.planEndsOn,
  });

  factory TrainerRosterEntry.fromJson(Map<String, dynamic> json) {
    final last = json['lastSessionDate'] as String?;
    return TrainerRosterEntry(
      clientId: json['clientId'] as String,
      clientName: json['clientName'] as String? ?? '',
      programLabel: json['programLabel'] as String?,
      adherencePercent: (json['adherencePercent'] as num?)?.toDouble(),
      lastSessionDate: last == null ? null : DateTime.parse(last),
      planEndsOn: _day(json['planEndsOn']),
    );
  }

  /// Up to two letters ("Robert Meyer" → "RM", "Robert" → "R"), matching the
  /// avatars in the design handoff.
  String get initials {
    final parts = _nameParts;
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  /// First name alone, for the copy that addresses the client directly
  /// ("Robert didn't record this session").
  String get firstName {
    final parts = _nameParts;
    return parts.isEmpty ? clientName : parts.first;
  }

  List<String> get _nameParts =>
      clientName.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
}

class AttendanceWeek {
  final DateTime weekStart;
  final int plannedSessions;
  final int completedSessions;

  const AttendanceWeek({
    required this.weekStart,
    required this.plannedSessions,
    required this.completedSessions,
  });

  factory AttendanceWeek.fromJson(Map<String, dynamic> json) {
    return AttendanceWeek(
      weekStart: DateTime.parse(json['weekStart'] as String),
      plannedSessions: json['plannedSessions'] as int? ?? 0,
      completedSessions: json['completedSessions'] as int? ?? 0,
    );
  }

  /// 0.0-1.0, clamped: a client can log more sessions than were scheduled,
  /// which would otherwise overflow a progress bar.
  double get ratio => plannedSessions <= 0
      ? 0
      : (completedSessions / plannedSessions).clamp(0.0, 1.0);
}

class StrengthProgression {
  final String exerciseId;
  final String exerciseName;
  final String? exerciseNameDe;
  final double bestWeight;
  final double deltaFromPrevious;

  const StrengthProgression({
    required this.exerciseId,
    required this.exerciseName,
    this.exerciseNameDe,
    required this.bestWeight,
    required this.deltaFromPrevious,
  });

  /// Note the wire field is `currentWeight` (StrengthProgressionDto); the Dart
  /// side has always called it bestWeight.
  factory StrengthProgression.fromJson(Map<String, dynamic> json) {
    return StrengthProgression(
      exerciseId: json['exerciseId'] as String,
      exerciseName: json['exerciseName'] as String? ?? '',
      exerciseNameDe: json['exerciseNameDe'] as String?,
      bestWeight: (json['currentWeight'] as num?)?.toDouble() ?? 0,
      deltaFromPrevious: (json['deltaFromPrevious'] as num?)?.toDouble() ?? 0,
    );
  }
}

class WorkoutPlanSummary {
  final String id;
  final String name;
  final String? description;
  final bool isActive;

  /// The plan's first day as a UTC midnight (the server's `startDay`), read
  /// by its fields and never converted to local time
  /// (`docs/trainer-console-session-dates.md`). Not the raw `startDate`, which
  /// for a plan the client started is their local midnight: a day early in
  /// UTC for anyone east of it.
  final DateTime startDate;

  /// Free choice (the client picks each day's workout) or a Cycle.
  final bool isFreeChoice;

  /// How long a Cycle runs, in days. Null for Free choice.
  final int? durationDays;

  /// Whether a trainer gave the client this plan. Only then is its schedule
  /// the trainer's to set; a plan the client built is theirs.
  final bool assignedByTrainer;

  /// A Cycle's days in order: one of the plan's workout ids, or null for a
  /// rest day. Empty for a Cycle not laid out yet; a trainer plan switched to
  /// Free choice keeps the days its Cycle had.
  final List<String?> slots;

  const WorkoutPlanSummary({
    required this.id,
    required this.name,
    this.description,
    required this.isActive,
    required this.startDate,
    this.isFreeChoice = true,
    this.durationDays,
    this.assignedByTrainer = false,
    this.slots = const [],
  });

  factory WorkoutPlanSummary.fromJson(Map<String, dynamic> json) {
    return WorkoutPlanSummary(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      isActive: json['isActive'] as bool? ?? false,
      // `startDay` is newer than this build's API may be.
      startDate: DateTime.parse((json['startDay'] ?? json['startDate']) as String),
      isFreeChoice: json['isFreeChoice'] as bool? ?? true,
      durationDays: json['durationDays'] as int?,
      assignedByTrainer: json['assignedByTrainer'] as bool? ?? false,
      slots: _slotsOf(json['cyclePatternJson'] as String?),
    );
  }

  /// A trainer plan stores its Cycle as a JSON list of workout ids and nulls.
  /// A plan the client built stores names in its own format, which is no
  /// list of slots the console can lay out, so it reads as none.
  static List<String?> _slotsOf(String? json) {
    if (json == null || json.isEmpty) return const [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List && decoded.every((s) => s == null || s is String)) {
        return decoded.cast<String?>();
      }
    } on FormatException {
      // Not JSON at all: as above, none.
    }
    return const [];
  }

  WorkoutPlanSummary copyWith({bool? isActive}) => WorkoutPlanSummary(
    id: id,
    name: name,
    description: description,
    isActive: isActive ?? this.isActive,
    startDate: startDate,
    isFreeChoice: isFreeChoice,
    durationDays: durationDays,
    assignedByTrainer: assignedByTrainer,
    slots: slots,
  );
}

/// A day the server sent as a string, or null.
DateTime? _day(Object? raw) => raw is String ? DateTime.parse(raw) : null;

class ClientWorkoutSummary {
  final WorkoutPlanSummary? currentPlan;

  /// The day [currentPlan] runs out, as [TrainerRosterEntry.planEndsOn] has it.
  final DateTime? activePlanEndsOn;

  /// Every plan the client has, newest first, as the summary carried it. May
  /// be empty even when [currentPlan] isn't — an older API response before
  /// this field existed, or a hand-built test fixture that only set up the
  /// one plan it cares about. Read [effectivePlans], not this, unless you
  /// specifically want to know whether the server actually sent the list.
  final List<WorkoutPlanSummary> plans;
  final List<AttendanceWeek> attendance;
  final List<StrengthProgression> strengthProgression;

  const ClientWorkoutSummary({
    this.currentPlan,
    this.activePlanEndsOn,
    this.plans = const [],
    required this.attendance,
    required this.strengthProgression,
  });

  /// [plans], falling back to just [currentPlan] when the list is empty —
  /// the one case that matters for a client who actually has just one plan,
  /// and the only thing the Workout Builder should ever read.
  List<WorkoutPlanSummary> get effectivePlans =>
      plans.isNotEmpty ? plans : [if (currentPlan != null) currentPlan!];

  factory ClientWorkoutSummary.fromJson(Map<String, dynamic> json) {
    final plan = json['currentPlan'] as Map<String, dynamic>?;
    final rawPlans = json['plans'] as List?;
    return ClientWorkoutSummary(
      currentPlan: plan == null ? null : WorkoutPlanSummary.fromJson(plan),
      activePlanEndsOn: _day(json['activePlanEndsOn']),
      plans: (rawPlans ?? const [])
          .map((p) => WorkoutPlanSummary.fromJson(p as Map<String, dynamic>))
          .toList(),
      attendance: ((json['attendance'] as List?) ?? const [])
          .map((a) => AttendanceWeek.fromJson(a as Map<String, dynamic>))
          .toList(),
      strengthProgression: ((json['strengthProgression'] as List?) ?? const [])
          .map((s) => StrengthProgression.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ClientWorkoutHistory {
  final DateTime date;
  // TODO: shape of the logged scheduled workout (exercises/sets/reps/weight/rpe)
  // — mirrors ScheduledWorkoutResponseDto once that's needed here.

  const ClientWorkoutHistory({required this.date});

  factory ClientWorkoutHistory.fromJson(Map<String, dynamic> json) {
    throw UnimplementedError();
  }
}

class DailyCalorieTotal {
  final DateTime date;
  final int totalCalories;
  final int goal;

  const DailyCalorieTotal({
    required this.date,
    required this.totalCalories,
    required this.goal,
  });

  factory DailyCalorieTotal.fromJson(Map<String, dynamic> json) {
    return DailyCalorieTotal(
      date: DateTime.parse(json['date'] as String),
      totalCalories: json['totalCalories'] as int? ?? 0,
      goal: json['goal'] as int? ?? 0,
    );
  }

  bool get isOverBudget => goal > 0 && totalCalories > goal;
}

/// Protein/carbs/fat in grams.
class MacroTotals {
  final int protein;
  final int carbs;
  final int fat;

  const MacroTotals({this.protein = 0, this.carbs = 0, this.fat = 0});

  factory MacroTotals.fromJson(Map<String, dynamic> json) {
    return MacroTotals(
      protein: json['protein'] as int? ?? 0,
      carbs: json['carbs'] as int? ?? 0,
      fat: json['fat'] as int? ?? 0,
    );
  }

  int get totalGrams => protein + carbs + fat;
}

/// One food inside a logged meal, with its own nutrition — the meal detail
/// view's row. Resolved server-side against the client's food catalogue,
/// which the trainer has no route to.
class LoggedFood {
  final String foodItemId;
  final String name;

  /// Serving size in grams. 0 when the client's food item never recorded one,
  /// in which case the detail row leaves the weight out rather than showing
  /// "0 g".
  final int grams;
  final int calories;
  final MacroTotals macros;

  /// Parsed from this food's own stored blob server-side. Null when
  /// micronutrients are locked, when the food never recorded any, or against
  /// an API build older than this field — the meal detail screen's per-item
  /// chips simply have nothing to show in that case.
  final ExtendedNutrients? micronutrients;

  const LoggedFood({
    required this.foodItemId,
    required this.name,
    this.grams = 0,
    this.calories = 0,
    this.macros = const MacroTotals(),
    this.micronutrients,
  });

  factory LoggedFood.fromJson(Map<String, dynamic> json) {
    final macros = json['macros'] as Map<String, dynamic>?;
    final micronutrients = json['micronutrients'] as Map<String, dynamic>?;
    return LoggedFood(
      foodItemId: json['foodItemId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      grams: json['grams'] as int? ?? 0,
      calories: json['calories'] as int? ?? 0,
      macros: macros == null ? const MacroTotals() : MacroTotals.fromJson(macros),
      micronutrients:
          micronutrients == null ? null : ExtendedNutrients.fromJson(micronutrients),
    );
  }
}

/// One meal the client logged, already totalled server-side.
class LoggedMeal {
  final String mealId;
  final String category;
  final List<String> foodNames;

  /// The same foods as [foodNames], each carrying its own nutrition, in the
  /// order they were logged. Empty against an API build that predates the
  /// meal detail view — the meal row is then simply not tappable.
  final List<LoggedFood> foods;
  final int calories;
  final MacroTotals macros;

  /// This meal's own micronutrient totals — summed server-side across
  /// [foods], not derivable client-side from them (a food missing data must
  /// stay missing, not fold to zero). Null when locked or when none of this
  /// meal's foods reported any.
  final ExtendedNutrients? micronutrients;

  const LoggedMeal({
    required this.mealId,
    required this.category,
    required this.foodNames,
    required this.calories,
    required this.macros,
    this.foods = const [],
    this.micronutrients,
  });

  factory LoggedMeal.fromJson(Map<String, dynamic> json) {
    final macros = json['macros'] as Map<String, dynamic>?;
    final micronutrients = json['micronutrients'] as Map<String, dynamic>?;
    return LoggedMeal(
      mealId: json['mealId'] as String,
      category: json['category'] as String? ?? '',
      foodNames: ((json['foodNames'] as List?) ?? const []).cast<String>(),
      foods: ((json['foods'] as List?) ?? const [])
          .map((f) => LoggedFood.fromJson(f as Map<String, dynamic>))
          .toList(),
      calories: json['calories'] as int? ?? 0,
      macros: macros == null ? const MacroTotals() : MacroTotals.fromJson(macros),
      micronutrients:
          micronutrients == null ? null : ExtendedNutrients.fromJson(micronutrients),
    );
  }
}

class ClientNutritionSummary {
  final DateTime date;
  final int calorieGoal;
  final int totalCalories;
  final MacroTotals macros;
  final List<LoggedMeal> loggedMeals;

  /// Oldest-first, so it renders left-to-right as a bar chart.
  final List<DailyCalorieTotal> sevenDayTrend;

  /// Day totals for every nutrient, folded server-side from [loggedMeals].
  /// Null when [micronutrientsLocked] is true, or when nothing logged today
  /// reported any micronutrient data at all — those are different states and
  /// this field alone can't be trusted to tell them apart; check
  /// [micronutrientsLocked] first.
  final ExtendedNutrients? micronutrients;

  /// True when either party (this trainer or this client) lacks a paid,
  /// current licence. [micronutrients] and every food/meal's own are absent
  /// from the payload in that case, not merely hidden — see
  /// `docs/trainer-console-micronutrients.md`.
  final bool micronutrientsLocked;

  /// The nutrient keys this trainer has pinned for this client — or the
  /// design's defaults, if they never chose. Never empty.
  final List<String> pinnedNutrients;

  /// The targets the client is held to on [date] — [calorieGoal] and each
  /// macro target, null for a macro without one. Resolved by the server
  /// (`NutritionTargets.EffectiveFor`): the trainer's for that kind of day, or
  /// the client's own goals for it.
  DayTargets get dayTargets => _dayTargets ?? DayTargets(calories: calorieGoal);
  final DayTargets? _dayTargets;

  /// The nutrition targets this trainer set for the client, or null for none.
  final NutritionTargets? targets;

  /// The client's own nutrition goals, which the targets editor starts from
  /// when [targets] is null. Null from an older API.
  final NutritionTargets? goals;

  /// Whether [date] is a training day. Null when the set in force has no
  /// separate rest-day targets, so the server didn't look.
  final bool? isTrainingDay;

  const ClientNutritionSummary({
    required this.date,
    required this.calorieGoal,
    DayTargets? dayTargets,
    this.targets,
    this.goals,
    this.isTrainingDay,
    required this.totalCalories,
    required this.macros,
    required this.loggedMeals,
    required this.sevenDayTrend,
    this.micronutrients,
    this.micronutrientsLocked = false,
    this.pinnedNutrients = const [],
  }) : _dayTargets = dayTargets;

  factory ClientNutritionSummary.fromJson(Map<String, dynamic> json) {
    final macros = json['macros'] as Map<String, dynamic>?;
    final micronutrients = json['micronutrients'] as Map<String, dynamic>?;
    final calorieGoal = json['calorieGoal'] as int? ?? 0;
    return ClientNutritionSummary(
      date: DateTime.parse(json['date'] as String),
      calorieGoal: calorieGoal,
      // An older API sends only the calorie goal; that is all a day's targets
      // were then.
      dayTargets:
          DayTargets.fromJson(json['dayTargets']) ??
          DayTargets(calories: calorieGoal),
      targets: NutritionTargets.fromJson(json['targets']),
      goals: NutritionTargets.fromJson(json['goals']),
      isTrainingDay: json['isTrainingDay'] as bool?,
      totalCalories: json['totalCalories'] as int? ?? 0,
      macros: macros == null ? const MacroTotals() : MacroTotals.fromJson(macros),
      loggedMeals: ((json['loggedMeals'] as List?) ?? const [])
          .map((m) => LoggedMeal.fromJson(m as Map<String, dynamic>))
          .toList(),
      sevenDayTrend: ((json['sevenDayTrend'] as List?) ?? const [])
          .map((d) => DailyCalorieTotal.fromJson(d as Map<String, dynamic>))
          .toList(),
      micronutrients:
          micronutrients == null ? null : ExtendedNutrients.fromJson(micronutrients),
      micronutrientsLocked: json['micronutrientsLocked'] as bool? ?? false,
      pinnedNutrients:
          ((json['pinnedNutrients'] as List?) ?? const []).cast<String>(),
    );
  }

  /// Negative when over budget — the ring shows "over by" instead of
  /// "remaining" in that case.
  int get remaining => calorieGoal - totalCalories;
}

/// A meal in the trainer's console library (`TrainerMealTemplateDto`), which
/// they keep to send to clients whether or not they track food themselves.
/// It is not one of their diary templates: the library is the console's own
/// (docs/trainer-nutrition-targets.md §8). Totals are summed from the items,
/// which carry their own values.
class TrainerMealTemplate {
  final String id;
  final String name;
  final String? description;
  final String category;
  final double? totalWeightGrams;
  final List<MealTemplateItem> items;

  const TrainerMealTemplate({
    required this.id,
    required this.name,
    this.description,
    required this.category,
    this.totalWeightGrams,
    required this.items,
  });

  int get itemCount => items.length;
  double get calories => items.fold(0, (sum, i) => sum + i.calories);
  double get protein => items.fold(0, (sum, i) => sum + i.protein);
  double get carbs => items.fold(0, (sum, i) => sum + i.carbs);
  double get fat => items.fold(0, (sum, i) => sum + i.fat);

  factory TrainerMealTemplate.fromJson(Map<String, dynamic> json) {
    return TrainerMealTemplate(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      category: json['category'] as String? ?? '',
      totalWeightGrams: (json['totalWeightGrams'] as num?)?.toDouble(),
      items:
          ((json['items'] as List?) ?? const [])
              .cast<Map<String, dynamic>>()
              .map(_itemFromJson)
              .toList(),
    );
  }

  static MealTemplateItem _itemFromJson(Map<String, dynamic> i) {
    ExtendedNutrients? nutrients;
    final blob = i['extendedNutrientsJson'] as String?;
    if (blob != null) {
      // Written by whichever client made the meal; one that doesn't parse
      // costs the item its micronutrients, not the list its meals.
      try {
        nutrients = ExtendedNutrients.fromJsonString(blob);
      } catch (_) {}
    }
    return MealTemplateItem(
      templateId: -1,
      foodId: 0,
      foodName: i['foodName'] as String? ?? '',
      quantity: (i['quantity'] as num?)?.toDouble() ?? 0,
      unit: i['unit'] as String? ?? 'g',
      calories: (i['calories'] as num?)?.toDouble() ?? 0,
      protein: (i['protein'] as num?)?.toDouble() ?? 0,
      carbs: (i['carbs'] as num?)?.toDouble() ?? 0,
      fat: (i['fat'] as num?)?.toDouble() ?? 0,
      extendedNutrients: nutrients,
    );
  }

  /// The meal as the template form edits it.
  MealTemplate toMealTemplate() => MealTemplate(
    name: name,
    description: description,
    category: category,
    items: items,
    totalWeightGrams: totalWeightGrams,
  );

  /// The request body for [template], kept inside the API's ranges the way
  /// `NutritionSync._mealTemplateBody` keeps a diary template ([MealTemplateLimits]).
  /// [id] is the one the console mints, so a create whose answer was lost and
  /// is sent again lands on the meal it made.
  static Map<String, dynamic> requestBody(MealTemplate template, String id) {
    final weight = template.totalWeightGrams;
    return {
      'id': id,
      'name': MealTemplateLimits.name(template.name),
      'description': MealTemplateLimits.description(template.description),
      'category': MealTemplateLimits.category(template.category),
      'totalWeightGrams': weight == null ? null : MealTemplateLimits.weight(weight),
      'items': [
        for (final i in template.items)
          {
            'foodId': '00000000-0000-0000-0000-000000000000', // no FK enforced
            'foodName': MealTemplateLimits.itemName(i.foodName),
            'quantity': MealTemplateLimits.weight(i.quantity),
            'unit': MealTemplateLimits.unit(i.unit),
            'calories': MealTemplateLimits.calories(i.calories),
            'protein': MealTemplateLimits.macro(i.protein),
            'carbs': MealTemplateLimits.macro(i.carbs),
            'fat': MealTemplateLimits.macro(i.fat),
            // Opaque to the server; null stays "no data", never an empty object.
            'extendedNutrientsJson': MealTemplateLimits.extendedNutrientsJson(
              i.extendedNutrients?.toJsonString(),
            ),
          },
      ],
    };
  }
}

class ClientWeightEntry {
  final DateTime date;
  final double weight;
  final String? note;

  const ClientWeightEntry({
    required this.date,
    required this.weight,
    this.note,
  });

  factory ClientWeightEntry.fromJson(Map<String, dynamic> json) {
    return ClientWeightEntry(
      date: DateTime.parse(json['date'] as String),
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
      note: json['note'] as String?,
    );
  }
}

/// One day of a client's body measurements, as the Trainer Console reads them
/// (`BodyMeasurementResponseDto`). A measure the client did not record is
/// absent from [values], never zero.
class ClientMeasurementEntry {
  final DateTime date;
  final Map<BodyMeasure, double> values;
  final String? note;

  const ClientMeasurementEntry({
    required this.date,
    required this.values,
    this.note,
  });

  factory ClientMeasurementEntry.fromJson(Map<String, dynamic> json) {
    return ClientMeasurementEntry(
      date: DateTime.parse(json['date'] as String),
      values: {
        for (final m in BodyMeasure.values)
          if ((json[m.wireName] as num?)?.toDouble() case final v?) m: v,
      },
      note: json['note'] as String?,
    );
  }
}

/// `GET api/TrainerConsole/{clientId}/measurements`: the client's entries for
/// the last year, oldest first, or [locked] with no entries at all when the
/// client is not entitled. The server leaves the values out of a locked
/// answer; this model has nowhere to hold them either way.
class ClientMeasurements {
  final bool locked;
  final List<ClientMeasurementEntry> entries;

  const ClientMeasurements({this.locked = false, this.entries = const []});

  factory ClientMeasurements.fromJson(Map<String, dynamic> json) {
    if (json['locked'] == true) return const ClientMeasurements(locked: true);
    final raw = (json['entries'] as List?) ?? const [];
    return ClientMeasurements(
      entries:
          raw
              .cast<Map<String, dynamic>>()
              .map(ClientMeasurementEntry.fromJson)
              .toList()
            // Oldest first so the chart reads left to right; the endpoint
            // promises it, and the console does not rely on a promise.
            ..sort((a, b) => a.date.compareTo(b.date)),
    );
  }

  /// The entries that recorded [measure], oldest first.
  List<(DateTime, double)> readings(BodyMeasure measure) => [
    for (final e in entries)
      if (e.values[measure] case final v?) (e.date, v),
  ];

  /// The newest reading of [measure], or null if none was recorded.
  double? latest(BodyMeasure measure) {
    final all = readings(measure);
    return all.isEmpty ? null : all.last.$2;
  }

  /// Newest minus first reading of [measure]; null with fewer than two (a
  /// single reading is not a trend).
  double? change(BodyMeasure measure) {
    final all = readings(measure);
    return all.length < 2 ? null : all.last.$2 - all.first.$2;
  }
}

// ---------------------------------------------------------------------------
// Session Review
// ---------------------------------------------------------------------------
// Maps to `ScheduledWorkoutResponseDto` / `ScheduledWorkoutExerciseResponseDto`
// / `WorkoutSetResponseDto` (FitTracker.Api/DTOs) — the trainer-facing "what
// did this client actually log" view reuses the same shape the trainee app
// already writes to, it's not a new backend concept. See design handoff
// README section 6 ("Session Review") for the screen spec this backs.
//
// Backed by `GET api/TrainerConsole/{clientId}/session-history?count=`
// (TrainerClientProgressService.GetClientSessionHistoryAsync), which returns
// `List<ClientSessionSummaryDto>` newest-first. Each entry carries both the
// history-row fields AND its full exercise/set detail, so selecting a row in
// the UI needs no second request — load once, select locally.
//
// The endpoint derives server-side (don't recompute these client-side):
//   - status (done/partial/missed) — skipped or nothing-logged is missed,
//     completed is done, sets-logged-but-not-completed is partial.
//   - totalVolume — sum(reps × weight) over completed sets. Note the schema
//     doesn't normalise weight units, so mixed-unit sessions sum naively.
//   - avgRpe — mean RPE over completed sets that recorded one.
//   - isPr — a set beat the client's best-ever weight on that exercise,
//     counting only strictly-earlier sessions. Computed over the client's
//     whole history, so it stays correct even though the list is truncated.
//   - hitTarget per set — reps vs. that set's own target (a 12/10/8 pyramid
//     compares each set to its own target, not all to the first).
//
// Two things the design mock shows that the schema genuinely can't back yet —
// both need new columns, not a computation:
//   - duration: ScheduledWorkout has no start/end timestamps.
//     (WorkoutResponseDto.EstimatedDurationMinutes is the template's estimate,
//     not what the client actually spent — deliberately not surfaced.)
//   - prescribed weight ("@ 82.5 kg"): WorkoutSetTemplate has TargetWeight
//     now, but Session Review isn't sent it yet (docs/planned-set-targets.md §7).
// Until those reach this model, the UI should omit those fields rather than fake them.

/// Mirrors `SessionStatusDto` — serialised by index, matching the
/// MediaType/`ChatMessage.fromJson` convention already used in this feature.
enum SessionStatus { done, partial, missed, planned }

class SessionSetLog {
  final int setNumber;
  final int? reps;
  final double? weight;
  final String? weightUnit;
  final int? rpe;

  /// Warm-up, drop set or failure, as the client logged it. Shown as a tag;
  /// the server already leaves warm-ups out of volume, Avg RPE and PRs.
  final SetType setType;

  /// Left or right for a unilateral set; [SetSide.both] otherwise.
  final SetSide side;

  /// Reps met the low end of *this* set's own target. True when there was no
  /// parseable target, so an unprogrammed exercise doesn't render as a miss.
  final bool hitTarget;

  const SessionSetLog({
    required this.setNumber,
    this.reps,
    this.weight,
    this.weightUnit,
    this.rpe,
    this.setType = SetType.normal,
    this.side = SetSide.both,
    required this.hitTarget,
  });

  factory SessionSetLog.fromJson(Map<String, dynamic> json) {
    return SessionSetLog(
      setNumber: json['setNumber'] as int,
      reps: json['reps'] as int?,
      // Whole numbers can arrive as int from System.Text.Json, so go via num.
      weight: (json['weight'] as num?)?.toDouble(),
      weightUnit: json['weightUnit'] as String?,
      rpe: json['rpe'] as int?,
      setType: _byOrdinal(SetType.values, json['setType'], SetType.normal),
      side: _byOrdinal(SetSide.values, json['side'], SetSide.both),
      hitTarget: json['hitTarget'] as bool? ?? true,
    );
  }

  /// Both enums travel as ordinals. Indexing `values` with one this build
  /// doesn't know throws, and in a list that takes the whole session down
  /// with it (docs/chat-attachments.md) — so an unknown one falls back.
  static T _byOrdinal<T>(List<T> values, Object? raw, T fallback) =>
      raw is int && raw >= 0 && raw < values.length ? values[raw] : fallback;
}

/// What was programmed for one exercise. Structured rather than a formatted
/// string because the app is localised — build the "3 × 8" display string
/// client-side (collapse [targetRepsPerSet] when every entry is equal).
class PrescribedSets {
  final int setCount;
  final List<String> targetRepsPerSet;

  const PrescribedSets({required this.setCount, required this.targetRepsPerSet});

  factory PrescribedSets.fromJson(Map<String, dynamic> json) {
    return PrescribedSets(
      setCount: json['setCount'] as int? ?? 0,
      targetRepsPerSet:
          (json['targetRepsPerSet'] as List?)?.cast<String>() ?? const [],
    );
  }

  /// "3 × 8" when every set shares a target, "12/10/8" when they differ, and
  /// null when there's nothing to show. Formatting lives here rather than
  /// server-side so it stays localisable.
  String? get summary {
    if (targetRepsPerSet.isEmpty) return null;
    final first = targetRepsPerSet.first;
    final uniform = targetRepsPerSet.every((t) => t == first);
    return uniform
        ? '${targetRepsPerSet.length} × $first'
        : targetRepsPerSet.join('/');
  }
}

class SessionExerciseLog {
  final String workoutExerciseId;
  final String exerciseName;
  final String? exerciseNameDe;

  /// Null when the logged exercise has no matching template (e.g. a
  /// substituted exercise) — show the logged sets without a prescription.
  final PrescribedSets? prescribed;
  final bool skipped;
  final bool isPr;

  /// The client's own note on this exercise, typed under it during the
  /// session. Null when they wrote none.
  final String? clientNote;
  final List<SessionSetLog> sets;

  const SessionExerciseLog({
    required this.workoutExerciseId,
    required this.exerciseName,
    this.exerciseNameDe,
    this.prescribed,
    required this.skipped,
    required this.isPr,
    this.clientNote,
    required this.sets,
  });

  factory SessionExerciseLog.fromJson(Map<String, dynamic> json) {
    final prescribed = json['prescribed'] as Map<String, dynamic>?;
    return SessionExerciseLog(
      workoutExerciseId: json['workoutExerciseId'] as String,
      exerciseName: json['exerciseName'] as String? ?? '',
      exerciseNameDe: json['exerciseNameDe'] as String?,
      prescribed: prescribed == null ? null : PrescribedSets.fromJson(prescribed),
      skipped: json['skipped'] as bool? ?? false,
      isPr: json['isPr'] as bool? ?? false,
      clientNote: json['clientNote'] as String?,
      sets: ((json['sets'] as List?) ?? const [])
          .map((s) => SessionSetLog.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// One logged session — serves as both the history-list row (left column /
/// mobile day tabs) and its detail (right column / mobile detail card). The
/// endpoint returns both in one payload, so selecting a row is local state,
/// not another request.
class ClientSessionSummary {
  final String scheduledWorkoutId;

  /// The calendar day the client trained on, sent as a UTC midnight. It is a day,
  /// not an instant: read its year/month/day as they are and never call `toLocal()`,
  /// which would move it back a day for a trainer west of UTC. The server resolves
  /// the client's own zone (`ClientDayWindow`); see docs/trainer-console-session-dates.md.
  final DateTime date;
  final String workoutName;
  final SessionStatus status;
  final bool isPr;
  final double totalVolume;
  final double? avgRpe;
  final String? clientNote;
  final List<SessionExerciseLog> exercises;

  const ClientSessionSummary({
    required this.scheduledWorkoutId,
    required this.date,
    required this.workoutName,
    required this.status,
    required this.isPr,
    required this.totalVolume,
    this.avgRpe,
    this.clientNote,
    required this.exercises,
  });

  factory ClientSessionSummary.fromJson(Map<String, dynamic> json) {
    final statusIndex = json['status'] as int? ?? 0;
    return ClientSessionSummary(
      scheduledWorkoutId: json['scheduledWorkoutId'] as String,
      date: DateTime.parse(json['date'] as String),
      workoutName: json['workoutName'] as String? ?? '',
      // Guard the index: a server-side enum addition shouldn't crash an older
      // client, it should degrade to "partial".
      status: statusIndex >= 0 && statusIndex < SessionStatus.values.length
          ? SessionStatus.values[statusIndex]
          : SessionStatus.partial,
      isPr: json['isPr'] as bool? ?? false,
      totalVolume: (json['totalVolume'] as num?)?.toDouble() ?? 0,
      avgRpe: (json['avgRpe'] as num?)?.toDouble(),
      clientNote: json['clientNote'] as String?,
      exercises: ((json['exercises'] as List?) ?? const [])
          .map((e) => SessionExerciseLog.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// A session with nothing logged — drives the "No workout logged" empty
  /// state rather than being treated as an error.
  bool get isEmpty => exercises.every((e) => e.sets.isEmpty);
}

/// One row of the trainer's programme library.
class ProgrammeSummary {
  final String id;
  final String name;
  final String description;
  final int dayCount;

  const ProgrammeSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.dayCount,
  });

  factory ProgrammeSummary.fromJson(Map<String, dynamic> json) {
    return ProgrammeSummary(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      dayCount: json['dayCount'] as int? ?? 0,
    );
  }
}

/// A programme in the trainer's library with its days. A day is a
/// [ClientWorkout] — the same shape the Workout Builder edits — whose `planIds`
/// is always empty: a library day belongs to no client's plan.
class Programme {
  final String id;
  final String name;
  final String description;
  final List<ClientWorkout> days;

  const Programme({
    required this.id,
    required this.name,
    required this.description,
    required this.days,
  });

  factory Programme.fromJson(Map<String, dynamic> json) {
    return Programme(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      days: ((json['days'] as List?) ?? const [])
          .map((d) => ClientWorkout.fromJson(d as Map<String, dynamic>))
          .toList(),
    );
  }

  ProgrammeSummary get summary => ProgrammeSummary(
    id: id,
    name: name,
    description: description,
    dayCount: days.length,
  );
}

/// One prescribed set within a client's workout exercise — target reps only,
/// no weight/RPE: neither `WorkoutSetTemplate` (server) nor its drift table
/// has anywhere to put them. See `docs/trainer-workout-builder.md`.
class ClientWorkoutSet {
  final String id;
  final int setNumber;
  final String targetReps;

  const ClientWorkoutSet({
    required this.id,
    required this.setNumber,
    required this.targetReps,
  });

  factory ClientWorkoutSet.fromJson(Map<String, dynamic> json) {
    return ClientWorkoutSet(
      id: json['id'] as String? ?? '',
      setNumber: json['setNumber'] as int? ?? 0,
      targetReps: json['targetReps'] as String? ?? '',
    );
  }
}

/// One exercise within a client's workout, as the Workout Builder edits it.
class ClientWorkoutExercise {
  /// The `WorkoutExercise` entry id. Sent back on save to keep the row (and
  /// its logged history) instead of replacing it — see
  /// `docs/trainer-workout-builder.md`.
  final String id;
  final String exerciseId;
  final String exerciseName;
  final String? exerciseNameDe;
  final String? notes;
  final int? supersetGroupId;

  /// The exercise this entry names no longer exists. Only ever set for a day
  /// in the trainer's programme library, where a trainer can delete their own
  /// exercise after prescribing it; false for every workout of a client.
  final bool exerciseMissing;
  final List<ClientWorkoutSet> sets;

  const ClientWorkoutExercise({
    required this.id,
    required this.exerciseId,
    required this.exerciseName,
    this.exerciseNameDe,
    this.notes,
    this.supersetGroupId,
    this.exerciseMissing = false,
    required this.sets,
  });

  factory ClientWorkoutExercise.fromJson(Map<String, dynamic> json) {
    return ClientWorkoutExercise(
      id: json['id'] as String? ?? '',
      exerciseId: json['exerciseId'] as String? ?? '',
      exerciseName: json['exerciseName'] as String? ?? '',
      exerciseNameDe: json['exerciseNameDe'] as String?,
      notes: json['notes'] as String?,
      supersetGroupId: json['supersetGroupId'] as int?,
      exerciseMissing: json['exerciseMissing'] as bool? ?? false,
      sets: ((json['sets'] as List?) ?? const [])
          .map((s) => ClientWorkoutSet.fromJson(s as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// One of a client's workouts — a "day" in the Workout Builder.
class ClientWorkout {
  final String id;
  final String name;
  final String? description;

  /// 0 = beginner, 1 = intermediate, 2 = advanced.
  final int difficulty;
  final int estimatedDurationMinutes;

  /// Ids of the plans this workout is a day of.
  final List<String> planIds;
  final List<ClientWorkoutExercise> exercises;

  const ClientWorkout({
    required this.id,
    required this.name,
    this.description,
    required this.difficulty,
    required this.estimatedDurationMinutes,
    required this.planIds,
    required this.exercises,
  });

  factory ClientWorkout.fromJson(Map<String, dynamic> json) {
    return ClientWorkout(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      difficulty: json['difficulty'] as int? ?? 1,
      estimatedDurationMinutes: json['estimatedDurationMinutes'] as int? ?? 60,
      planIds: ((json['planIds'] as List?) ?? const []).cast<String>(),
      exercises: ((json['exercises'] as List?) ?? const [])
          .map((e) => ClientWorkoutExercise.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// One entry in the Workout Builder's exercise picker.
class ClientExerciseOption {
  final String id;
  final String name;
  final String? nameDe;
  final String? description;

  /// True for an exercise that's the trainer's own rather than the client's
  /// or the system catalogue's — prescribing it gives the client their own
  /// copy (see `docs/trainer-workout-builder.md`).
  final bool isTrainerOwned;

  /// The exercise id this trainer's demo video for it is filed under, which
  /// the server works out: the exercise itself for a built-in or the trainer's
  /// own, the trainer's original for the client's copy of it, and null where a
  /// demo cannot be attached (the client's own exercise). The console never
  /// sees the copy's provenance, only where to file. See
  /// `docs/exercise-demo-videos.md`.
  final String? mediaExerciseId;

  const ClientExerciseOption({
    required this.id,
    required this.name,
    this.nameDe,
    this.description,
    required this.isTrainerOwned,
    this.mediaExerciseId,
  });

  factory ClientExerciseOption.fromJson(Map<String, dynamic> json) {
    return ClientExerciseOption(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      nameDe: json['nameDe'] as String?,
      description: json['description'] as String?,
      isTrainerOwned: json['isTrainerOwned'] as bool? ?? false,
      mediaExerciseId: json['mediaExerciseId'] as String?,
    );
  }
}

/// One client's check-in for one week, as the console's Client Detail card
/// shows it. See docs/trainer-weekly-check-in.md.
class TrainerCheckIn {
  /// ISO weekday, 1 = Monday … 7 = Sunday; null when check-ins are off.
  final int? checkInDay;
  final CheckInMacro macro;
  final CheckInStatus status;
  final DateTime? weekEnding;
  final DateTime? previousWeekEnding;
  final DateTime? nextWeekEnding;
  final CheckInWeekStats? stats;

  /// What the client is asked now: their own set, or the trainer's standard
  /// one when [hasCustomQuestions] is false.
  final List<CheckInQuestion> questions;
  final bool hasCustomQuestions;
  final CheckInSubmission? submission;

  const TrainerCheckIn({
    this.checkInDay,
    this.macro = CheckInMacro.protein,
    this.status = CheckInStatus.notScheduled,
    this.weekEnding,
    this.previousWeekEnding,
    this.nextWeekEnding,
    this.stats,
    this.questions = const [],
    this.hasCustomQuestions = false,
    this.submission,
  });

  factory TrainerCheckIn.fromJson(Map<String, dynamic> json) => TrainerCheckIn(
    checkInDay: (json['checkInDay'] as num?)?.toInt(),
    macro: CheckInMacro.parse(json['macro']),
    status: CheckInStatus.parse(json['status']),
    weekEnding: parseCheckInDay(json['weekEnding']),
    previousWeekEnding: parseCheckInDay(json['previousWeekEnding']),
    nextWeekEnding: parseCheckInDay(json['nextWeekEnding']),
    stats: json['stats'] is Map<String, dynamic>
        ? CheckInWeekStats.fromJson(json['stats'] as Map<String, dynamic>)
        : null,
    questions: CheckInQuestion.listFromJson(json['questions']),
    hasCustomQuestions: json['hasCustomQuestions'] as bool? ?? false,
    submission: json['submission'] is Map<String, dynamic>
        ? CheckInSubmission.fromJson(json['submission'] as Map<String, dynamic>)
        : null,
  );
}

/// One row of the check-in inbox: a client and where their current week stands.
class CheckInInboxRow {
  final String clientId;
  final String clientName;
  final int? checkInDay;
  final CheckInStatus status;
  final DateTime? weekEnding;
  final DateTime? submittedAt;

  const CheckInInboxRow({
    required this.clientId,
    required this.clientName,
    this.checkInDay,
    this.status = CheckInStatus.notScheduled,
    this.weekEnding,
    this.submittedAt,
  });

  factory CheckInInboxRow.fromJson(Map<String, dynamic> json) => CheckInInboxRow(
    clientId: json['clientId'] as String,
    clientName: json['clientName'] as String? ?? '',
    checkInDay: (json['checkInDay'] as num?)?.toInt(),
    status: CheckInStatus.parse(json['status']),
    weekEnding: parseCheckInDay(json['weekEnding']),
    submittedAt: DateTime.tryParse(json['submittedAt'] as String? ?? ''),
  );

  /// What the inbox sorts by: answers waiting for the coach first, then the
  /// ones still owed, then everyone else.
  int get sortRank => switch (status) {
    CheckInStatus.submitted => 0,
    CheckInStatus.due => 1,
    CheckInStatus.reviewed => 2,
    CheckInStatus.missed => 3,
    CheckInStatus.upcoming => 4,
    CheckInStatus.notScheduled => 5,
  };
}

/// The name to draw for an exercise in the reader's language. One function for every
/// console surface, so a screen can't forget the German name again; a blank German name
/// reads as missing, exactly as on the trainee side.
String consoleExerciseName(String languageCode, {required String name, String? nameDe}) =>
    localizedExerciseText(languageCode, en: name, de: nameDe) ?? name;
