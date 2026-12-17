import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import '../../feature/food_tracking/data/repositories/nutrition_repository.dart';
import '../../feature/weight_tracking/data/repositories/weight_repository.dart';
import 'enums.dart';

/// The lowest daily calorie target the app ever recommends, from either the
/// formula or the adaptive estimate. Below it, a target is advice no dietitian
/// would give unsupervised (docs/legal-compliance-eu-de.md §13).
const kMinimumCalorieTarget = 1200;

class UserGoalsProvider with ChangeNotifier {
  /// What the provider holds until a settings row says otherwise — and again
  /// when there is no row (a fresh install, or after sign-out empties it).
  static const _defaultCalorieGoal = 2000;

  // Backing fields (defaults used until DB loads). The weights stay null
  // until the user gives one: a default here was shown as their progress
  // (docs/weight-goal-defaults.md).
  int _calorieGoal = _defaultCalorieGoal;
  double? _goalWeight;
  double? _startingWeight;
  double? _currentWeight;
  String _name = '';

  NutritionTargets? _trainerTargets;
  String? _ownGoalsJson;

  /// The user's own calorie goal — what the settings field edits. While a
  /// trainer has set targets ([trainerTargets]) it is not what the user is
  /// held to: ask [targetFor] for that.
  int get calorieGoal => _calorieGoal;

  /// The nutrition targets the user's trainer set, or null when none are.
  NutritionTargets? get trainerTargets => _trainerTargets;

  /// Whether the user's goal is their trainer's to set right now. The screens
  /// that edit the calorie goal show it read-only while this is true; the
  /// user's own value is kept underneath for when the trainer clears it.
  bool get targetsSetByTrainer => _trainerTargets != null;

  /// The user's own goals: [calorieGoal] on training days (every day without
  /// a rest-day set), plus any macro and rest-day goals. What the goals sheet
  /// edits; not what the user is held to while a trainer has set targets.
  NutritionTargets get ownGoals =>
      NutritionTargets.ownGoals(_ownGoalsJson, _calorieGoal);

  /// The set the user is held to: the trainer's targets when set, whole,
  /// otherwise their own goals. The server's `NutritionTargets.InForce`.
  NutritionTargets get inForce => _trainerTargets ?? ownGoals;

  /// The targets the user is held to on a training day or a rest day. The
  /// app's half of the server's `NutritionTargets.EffectiveFor`.
  DayTargets targetFor({required bool trainingDay}) =>
      inForce.forDay(trainingDay: trainingDay);

  /// Whether [day] is a training day, for choosing between training- and
  /// rest-day targets. Asks the database only when the set in force has a
  /// rest-day set — the one case the answer changes anything — and is `true`
  /// without a query otherwise.
  Future<bool> isTrainingDay(DateTime day) async {
    if (!inForce.hasRestDay) return true;
    return db.scheduledWorkoutDao.isTrainingDay(day);
  }

  double get dailyCalorieGoal => _calorieGoal.toDouble();
  double? get goalWeight => _goalWeight;
  double? get startingWeight => _startingWeight;

  /// The latest weigh-in, or null when there is none.
  double? get currentWeight => _currentWeight;
  String get name => _name;

  final AppDatabase db;
  late final NutritionRepository repo;
  late final WeightRepository weightRepo;
  bool _loadedFromDb = false;

  UserGoalsProvider(
    this.db, {
    UserSetting? initialSettings,
    double? initialCurrentWeight,
  }) {
    repo = NutritionRepository(db);
    weightRepo = WeightRepository(db);
    if (initialSettings != null) {
      _calorieGoal = initialSettings.dailyCalorieGoal;
      _trainerTargets = NutritionTargets.decode(
        initialSettings.trainerTargetsJson,
      );
      _ownGoalsJson = initialSettings.ownGoalsJson;
      _name = initialSettings.name;
      _startingWeight = initialSettings.startingWeight;
      _goalWeight = initialSettings.goalWeight;
      _loadedFromDb = true;
    }
    _currentWeight = initialCurrentWeight;
    if (initialSettings == null) _init();
  }

  Future<void> _init() async {
    await loadCalorieGoal();
    await loadLatestWeight();
    await loadWeightGoals();
  }

  // Loads the latest weight record from the database
  Future<void> loadLatestWeight() async {
    try {
      final latestWeight = await weightRepo.getLatestWeightRecord();
      // Null too: after sign-out the next account has no weigh-ins.
      _currentWeight = latestWeight?.weight;
      notifyListeners();
    } catch (e) {
      // If there's an error, keep the default weight
      AppLogger.i('Error loading latest weight: $e');
    }
  }

  // Load weight goals from user settings
  Future<void> loadWeightGoals() async {
    try {
      final settings = await db.userSettingsDao.getSettings();
      _startingWeight = settings?.startingWeight;
      _goalWeight = settings?.goalWeight;
      notifyListeners();
    } catch (e) {
      AppLogger.i('Error loading weight goals: $e');
    }
  }

  Future<void> loadCalorieGoal() async {
    try {
      final settings = await db.userSettingsDao.getSettings();
      if (settings != null) {
        _calorieGoal = settings.dailyCalorieGoal;
        _name = settings.name;
        _trainerTargets = NutritionTargets.decode(settings.trainerTargetsJson);
        _ownGoalsJson = settings.ownGoalsJson;
      } else {
        // No row means nothing to show. Sign-out empties the table and
        // reloads this provider, and the next account — one whose settings
        // the server doesn't hold yet — would otherwise see the last one's
        // targets (and goal and name) until the app restarted, with the
        // calorie field locked to them.
        _calorieGoal = _defaultCalorieGoal;
        _name = '';
        _trainerTargets = null;
        _ownGoalsJson = null;
      }
      _loadedFromDb = true;
    } catch (_) {
      // swallow errors; keep defaults
    }
    notifyListeners();
  }

  Future<void> saveCalorieGoal(int goal) async {
    _calorieGoal = goal;
    await repo.setCalorieGoal(goal);
    notifyListeners();
  }

  /// Saves the user's own goals whole, calorie goal included.
  Future<void> saveOwnGoals(NutritionTargets goals) async {
    _calorieGoal = goals.trainingDay.calories;
    _ownGoalsJson = goals.encode();
    await db.userSettingsDao.setOwnGoals(_ownGoalsJson!, _calorieGoal);
    notifyListeners();
  }

  Future<void> setDailyCalorieGoal(int goal) async {
    _calorieGoal = goal;
    notifyListeners();
  }

  Future<void> setWeightGoals(double startingWeight, double goalWeight) async {
    _startingWeight = startingWeight;
    _goalWeight = goalWeight;
    notifyListeners();
    try {
      await db.userSettingsDao.updateWeightGoals(
        startingWeight: startingWeight,
        goalWeight: goalWeight,
      );
    } catch (e) {
      AppLogger.i('Error saving weight goals: $e');
    }
  }

  Future<void> setCurrentWeight(double weight) async {
    _currentWeight = weight;
    notifyListeners();

    // Current weight is tracked through weight records, not user settings
    try {
      await weightRepo.addWeightRecord(date: DateTime.now(), weight: weight);
    } catch (e) {
      AppLogger.i('Error saving current weight: $e');
    }
  }

  bool get isLoaded => _loadedFromDb;

  /// How far from the starting weight to the goal the latest weigh-in is,
  /// 0 to 1, or null while any of the three is unknown.
  double? getWeightProgress() {
    final startingWeight = _startingWeight;
    final goalWeight = _goalWeight;
    final currentWeight = _currentWeight;
    if (startingWeight == null || goalWeight == null || currentWeight == null) {
      return null;
    }
    if (startingWeight == goalWeight) return 1.0;

    // Determine if goal is weight loss or gain
    final isWeightLoss = startingWeight > goalWeight;

    // Calculate total change needed
    final totalChange = (goalWeight - startingWeight).abs();

    // Calculate current change from starting point
    final currentChange = currentWeight - startingWeight;

    // Calculate progress based on direction
    double progress;
    if (isWeightLoss) {
      // For weight loss, negative change is progress
      progress = -currentChange / totalChange;
    } else {
      // For weight gain, positive change is progress
      progress = currentChange / totalChange;
    }

    // Ensure progress is between 0 and 1
    return progress.clamp(0.0, 1.0);
  }

  int calculateCalorieTarget({
    required Sex sex,
    required int age,
    required double heightCm,
    required double weightKg,
    required ActivityLevel activity,
    required GoalType goal,
  }) {
    final bmr =
        (10 * weightKg) +
        (6.25 * heightCm) -
        (5 * age) +
        (sex == Sex.male ? 5 : -161);
    double activityFactor;
    switch (activity) {
      case ActivityLevel.sedentary:
        activityFactor = 1.2;
        break;
      case ActivityLevel.lightlyActive:
        activityFactor = 1.375;
        break;
      case ActivityLevel.moderatelyActive:
        activityFactor = 1.55;
        break;
      case ActivityLevel.veryActive:
        activityFactor = 1.725;
        break;
      case ActivityLevel.extremelyActive:
        activityFactor = 1.9;
        break;
    }
    var tdee = bmr * activityFactor;
    double multiplier;
    switch (goal) {
      case GoalType.weightLoss:
        multiplier = 0.85;
        break; // -15%
      case GoalType.maintenance:
        multiplier = 1.0;
        break;
      case GoalType.muscleGain:
        multiplier = 1.10;
        break; // +10%
    }
    final target = (tdee * multiplier).round();
    return target < kMinimumCalorieTarget ? kMinimumCalorieTarget : target;
  }

  Future<void> autoSetCalorieGoal({
    required Sex sex,
    required int age,
    required double heightCm,
    required double weightKg,
    required ActivityLevel activity,
    required GoalType goal,
  }) async {
    if (!isLoaded) return;

    final newGoal = calculateCalorieTarget(
      sex: sex,
      age: age,
      heightCm: heightCm,
      weightKg: weightKg,
      activity: activity,
      goal: goal,
    );

    await setDailyCalorieGoal(newGoal);
  }

  Future<void> reload() async {
    await loadCalorieGoal();
    await loadLatestWeight();
    await loadWeightGoals();
  }

  Future<void> updateCurrentWeightValue(double weight) async {
    _currentWeight = weight;
    notifyListeners();
  }

  Future<double> getAverageWeeklyWeightChange() async {
    try {
      final weightRecords = await weightRepo.getAllWeightRecords();
      if (weightRecords.length < 2) return 0.0; // Not enough data

      // Sort by date (newest first)
      weightRecords.sort((a, b) => b.date.compareTo(a.date));

      // Get records from past 4 weeks only
      final now = DateTime.now();
      final fourWeeksAgo = now.subtract(const Duration(days: 28));
      final recentRecords =
          weightRecords
              .where((record) => record.date.isAfter(fourWeeksAgo))
              .toList();

      if (recentRecords.length < 2) return 0.0; // Not enough recent data

      // Calculate weekly change
      final newest = recentRecords.first;
      final oldest = recentRecords.last;
      final weightDifference = newest.weight - oldest.weight;
      final daysDifference = newest.date.difference(oldest.date).inDays;

      if (daysDifference == 0) return 0.0; // Avoid division by zero

      // Convert to weekly rate
      return (weightDifference / daysDifference) * 7;
    } catch (e) {
      AppLogger.i('Error calculating weekly weight change: $e');
      return 0.0;
    }
  }

  // Get projected completion date
  Future<DateTime?> getProjectedCompletionDate() async {
    final startingWeight = _startingWeight;
    final goalWeight = _goalWeight;
    final currentWeight = _currentWeight;
    if (startingWeight == null || goalWeight == null || currentWeight == null) {
      return null;
    }
    final weeklyChange = await getAverageWeeklyWeightChange();
    if (weeklyChange.abs() < 0.01) return null; // No significant change

    final isWeightLoss = startingWeight > goalWeight;
    final remainingWeight = (currentWeight - goalWeight).abs();

    // If the direction of change is wrong, return null
    if ((isWeightLoss && weeklyChange >= 0) ||
        (!isWeightLoss && weeklyChange <= 0)) {
      return null;
    }

    // Calculate weeks needed
    final weeksNeeded = remainingWeight / weeklyChange.abs();

    // Convert to days and add to current date
    final daysNeeded = (weeksNeeded * 7).round();
    return DateTime.now().add(Duration(days: daysNeeded));
  }

  // Get human-readable completion estimate
  Future<String?> getCompletionEstimate(AppLocalizations l10n) async {
    final completionDate = await getProjectedCompletionDate();
    if (completionDate == null) return null;

    final difference = completionDate.difference(DateTime.now());
    final days = difference.inDays;

    if (days < 7) {
      return l10n.completionLessThanWeek;
    } else if (days < 30) {
      return l10n.completionWeeks((days / 7).round());
    } else if (days < 365) {
      return l10n.completionMonths((days / 30).round());
    } else {
      return l10n.completionYears((days / 365).round());
    }
  }
}
