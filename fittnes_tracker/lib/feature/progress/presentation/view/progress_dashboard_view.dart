import 'dart:math' show min, max;
import 'package:drift/drift.dart' hide Column;
import 'package:ForgeForm/core/widgets/trainer_targets_note.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import 'package:ForgeForm/feature/progress/domain/chart_scale.dart';
import 'package:ForgeForm/feature/progress/domain/progress_ranges.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/food_tracking/data/adaptive_tdee_service.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/feature/premium/premium_gate.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/personal_best_card.dart';

final globalProgressKey = GlobalKey<_ProgressScreenState>();

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({Key? key}) : super(key: key);

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Gym tab state
  TimeRange _gymRange = TimeRange.week;
  DateTime? _gymCustomStart;
  DateTime? _gymCustomEnd;
  bool _gymLoading = true;
  Object? _gymError;

  // Nutrition tab state
  TimeRange _nutritionRange = TimeRange.week;
  DateTime? _nutritionCustomStart;
  DateTime? _nutritionCustomEnd;
  bool _nutritionLoading = true;
  Object? _nutritionError;

  // Gym data
  List<ExerciseProgressData> _exerciseProgress = [];
  WorkoutFrequencyData? _frequencyData;

  /// All-time personal bests keyed by exercise id, deliberately *not* bounded
  /// by the selected time range the way [_exerciseProgress] is: a PB set two
  /// years ago is still the PB when the chart is showing this month.
  Map<int, PersonalBestSet> _allTimeBests = {};

  // Nutrition data
  List<DailyNutritionData> _dailyData = [];

  /// The local days in the range that are training days, for a trainer's
  /// separate rest-day targets. Null when there are none (almost everyone):
  /// nothing is looked up, and every day has the same goal.
  Set<DateTime>? _trainingDays;
  List<WeightRecordData> _weightRecords = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _loadProgressData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// The premium flag is the only thing this needs a context for; the date
  /// arithmetic itself lives in the domain, where it can be tested.
  DateTime _rangeStart(TimeRange range, DateTime? customStart) => rangeStart(
        range,
        hasPremium: context.read<AccessProvider>().hasPremiumAccess,
        now: DateTime.now(),
        customStart: customStart,
      );

  Future<void> _loadProgressData() async {
    await Future.wait([_loadGymData(), _loadNutritionData()]);
  }

  void reloadGymData() => _loadGymData();

  /// Public so callers outside this widget (e.g. the Food tab, via
  /// [globalProgressKey]) can force the calorie-trend chart to reload after
  /// a food entry is added/edited/deleted — this screen is kept alive inside
  /// an IndexedStack, so switching to its tab does not by itself rebuild it.
  void reloadNutritionData() => _loadNutritionData();

  Future<void> _loadGymData() async {
    setState(() {
      _gymLoading = true;
      _gymError = null;
    });
    try {
      final db = context.read<AppDatabase>();
      final startDate = _rangeStart(_gymRange, _gymCustomStart);
      final endDate = _gymCustomEnd ?? DateTime.now();
      final exerciseProgress = await _loadExerciseProgress(db, startDate, endDate);
      final frequency = await _loadWorkoutFrequency(db, startDate, endDate);
      // One query for every exercise on the tab, not one per card.
      final allTimeBests = await db.workoutDao.getAllTimeBestSets(
        exerciseIds: exerciseProgress.map((e) => e.exerciseId).toList(),
      );
      if (mounted) {
        setState(() {
          _exerciseProgress = exerciseProgress;
          _frequencyData = frequency;
          _allTimeBests = allTimeBests;
          _gymLoading = false;
        });
      }
    } catch (e) {
      // A SnackBar and then an empty chart: the message is gone in four
      // seconds and what is left says the trainee has no history. The error
      // is kept and rendered where the chart would be, with a way back.
      if (mounted) {
        setState(() {
          _gymLoading = false;
          _gymError = e;
        });
      }
    }
  }

  Future<void> _loadNutritionData() async {
    setState(() {
      _nutritionLoading = true;
      _nutritionError = null;
    });
    try {
      final db = context.read<AppDatabase>();
      final hasRestDayTargets =
          context.read<UserGoalsProvider>().inForce.hasRestDay;
      await db.mealDao.deduplicateMeals();
      final startDate = _rangeStart(_nutritionRange, _nutritionCustomStart);
      final endDate = _nutritionCustomEnd ?? DateTime.now();
      final nutritionData = await _loadNutritionDataForRange(db, startDate, endDate);
      final weightData = await _loadWeightData(db, startDate, endDate);
      // One query for the whole range, and only when it can change a goal.
      final trainingDays = hasRestDayTargets
          ? await db.scheduledWorkoutDao.trainingDaysIn(
              DateTime(startDate.year, startDate.month, startDate.day),
              DateTime(endDate.year, endDate.month, endDate.day + 1),
            )
          : null;
      if (mounted) {
        setState(() {
          _dailyData = nutritionData;
          _weightRecords = weightData;
          _trainingDays = trainingDays;
          _nutritionLoading = false;
        });
      }
    } catch (e) {
      // A SnackBar and then an empty chart: the message is gone in four
      // seconds and what is left says the trainee has no history. The error
      // is kept and rendered where the chart would be, with a way back.
      if (mounted) {
        setState(() {
          _nutritionLoading = false;
          _nutritionError = e;
        });
      }
    }
  }

  // === GYM DATA LOADING ===

  Future<List<ExerciseProgressData>> _loadExerciseProgress(
    AppDatabase db,
    DateTime startDate,
    DateTime endDate,
  ) async {
    final rows = await db.workoutDao.getExerciseProgressRows(
      start: startDate,
      end: endDate,
    );

    final Map<int, List<ExerciseSessionData>> exerciseMap = {};
    final Map<int, String> exerciseNames = {};

    for (final row in rows) {
      exerciseNames[row.exerciseId] = row.exerciseName;
      exerciseMap.putIfAbsent(row.exerciseId, () => []).add(ExerciseSessionData(
        date: row.date,
        totalVolume: row.totalVolume,
        maxWeight: row.maxWeight,
        totalReps: row.totalReps,
        setCount: row.setCount,
        reps: row.firstSetReps,
      ));
    }

    final progressList = exerciseMap.entries.map((entry) {
      return ExerciseProgressData(
        exerciseId: entry.key,
        exerciseName: exerciseNames[entry.key]!,
        sessions: entry.value,
      );
    }).toList();

    progressList.sort((a, b) => b.sessions.length.compareTo(a.sessions.length));
    return progressList;
  }

  Future<WorkoutFrequencyData> _loadWorkoutFrequency(
    AppDatabase db,
    DateTime startDate,
    DateTime endDate,
  ) async {
    final completedWorkouts =
        await (db.select(db.scheduledWorkoutTable)
              ..where((t) => t.isCompleted.equals(true))
              ..where((t) => t.scheduledDate.isBiggerOrEqualValue(startDate))
              ..where((t) => t.scheduledDate.isSmallerOrEqualValue(endDate))
              // summariseFrequency walks these in order; the ascending sort is
              // its precondition, not a display preference.
              ..orderBy([(t) => OrderingTerm.asc(t.scheduledDate)]))
            .get();

    return summariseFrequency(
      completedWorkouts.map((w) => w.scheduledDate).toList(),
      now: DateTime.now(),
    );
  }

  // === NUTRITION DATA LOADING ===

  Future<List<DailyNutritionData>> _loadNutritionDataForRange(AppDatabase db, DateTime startDate, DateTime endDate) async {
    // One grouped query instead of a per-day query plus a query per meal and
    // per food entry — and, more importantly, the same query the rest of the
    // app totals intake with, so the trend can't drift from what the Food tab
    // shows.
    final logged = await db.mealDao.getDailyIntake(startDate, endDate);
    final byDay = {for (final d in logged) d.date: d};

    final List<DailyNutritionData> dailyDataList = [];
    var currentDate = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);

    while (!currentDate.isAfter(end)) {
      final intake = byDay[currentDate];
      dailyDataList.add(
        DailyNutritionData(
          date: currentDate,
          calories: intake?.calories ?? 0,
          protein: intake?.protein ?? 0,
          carbs: intake?.carbs ?? 0,
          fat: intake?.fat ?? 0,
          // Days with nothing logged are kept so the chart still shows a gap
          // in the timeline, but flagged so they don't drag averages down as
          // if the user had eaten nothing.
          logged: intake != null,
        ),
      );
      currentDate = currentDate.add(const Duration(days: 1));
    }

    return dailyDataList;
  }

  Future<List<WeightRecordData>> _loadWeightData(AppDatabase db, DateTime startDate, DateTime endDate) async {
    final records = await db.weightRecordDao.getRecordsInRange(
      startDate,
      endDate,
    );

    return records;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: ForgeAppBar(
        title: AppLocalizations.of(context)!.progress,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: ForgeColors.forgeOrange,
          tabs: [
            Tab(text: AppLocalizations.of(context)!.gym),
            Tab(text: AppLocalizations.of(context)!.nutrition),
          ],
        ),
        actions: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: _loadProgressData,
          ),
        ],
      ),
      body: ContentPane(
        child: TabBarView(
        controller: _tabController,
        children: [_buildGymTab(theme), _buildNutritionTab(theme)],
      ),
      )
    );
  }

  // === GYM TAB ===

  Widget _buildGymTab(ThemeData theme) {
    if (_gymLoading) return const LoadingSkeleton(rows: 4);
    if (_gymError != null) {
      return ErrorStateView(
        message: AppLocalizations.of(context)!.errorLoadingProgress(_gymError!),
        onRetry: _loadProgressData,
      );
    }
    final hasPremium = context.watch<AccessProvider>().hasPremiumAccess;
    return RefreshIndicator(
      onRefresh: _loadGymData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTimeRangeSelector(
              theme,
              selectedRange: _gymRange,
              customStart: _gymCustomStart,
              customEnd: _gymCustomEnd,
              onChanged: (range, {customStart, customEnd}) {
                setState(() {
                  _gymRange = range;
                  _gymCustomStart = customStart;
                  _gymCustomEnd = customEnd;
                });
                _loadGymData();
              },
            ),
            const SizedBox(height: 24),

            if (_frequencyData != null) ...[
              _buildFrequencyOverview(theme),
              const SizedBox(height: 24),
            ],

            Text(
              AppLocalizations.of(context)!.exerciseProgress,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            if (_exerciseProgress.isEmpty)
              _buildEmptyState(
                theme,
                Icons.timeline,
                AppLocalizations.of(context)!.noWorkoutDataYet,
                AppLocalizations.of(context)!.completeWorkoutsProgress,
              )
            else
              // Basic exercise graphs are free — only correlation analytics,
              // extended time ranges and the all-time PB line on each card
              // stay premium (depth, not access). Read once for the whole
              // list rather than per card.
              Column(
                children: _exerciseProgress
                    .map(
                      (data) =>
                          _buildExerciseCard(data, theme, hasPremium: hasPremium),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrequencyOverview(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.calendar_month, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.workoutFrequency,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.totalWorkouts,
                    _frequencyData!.totalWorkouts.toString(),
                    Icons.fitness_center,
                    ForgeColors.statusInfoFor(Theme.of(context).brightness),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.avgPerWeek,
                    DisplayFormat.of(context).decimal(_frequencyData!.averagePerWeek),
                    Icons.bar_chart,
                    ForgeColors.statusOkFor(Theme.of(context).brightness),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.currentStreak,
                    AppLocalizations.of(context)!.streakDayCount(_frequencyData!.currentStreak),
                    Icons.local_fire_department,
                    _frequencyData!.currentStreak > 0
                        ? ForgeColors.statusWarnFor(Theme.of(context).brightness)
                        : Colors.grey,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.longestStreak,
                    AppLocalizations.of(context)!.streakDayCount(_frequencyData!.longestStreak),
                    Icons.emoji_events,
                    ForgeColors.statusWarnFor(Theme.of(context).brightness),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseCard(
    ExerciseProgressData data,
    ThemeData theme, {
    required bool hasPremium,
  }) {
    // Reps on the left, kg on the right, each with its own round scale over
    // the same four grid lines; both lines are plotted in tick units.
    final fmt = DisplayFormat.of(context);
    final l10n = AppLocalizations.of(context)!;
    final weightColor = ForgeColors.statusWarnFor(theme.brightness);

    // The all-time PB, which is premium and — unlike everything else on this
    // card — is not clipped to the selected time range. Absent for a free
    // user and for an exercise never logged with a weight; in the header
    // rather than in the expanded body so the whole list reads as PBs at a
    // glance without opening every exercise in turn.
    final allTimeBest = hasPremium ? _allTimeBests[data.exerciseId] : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: ExpansionTile(
        title: Text(
          data.exerciseName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle:
            allTimeBest == null
                ? null
                : Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: PersonalBestCard(
                    best: allTimeBest,
                    icon: Icons.emoji_events,
                    label: AppLocalizations.of(context)!.allTimeBest,
                    style: PersonalBestStyle.inline,
                    foreground: theme.colorScheme.primary,
                  ),
                ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                SizedBox(
                  height: 200,
                  child: LayoutBuilder(builder: (context, box) {
                  final ticks = _ticksThatFit(context, box.maxHeight);
                  final repsScale = ChartScale.nice(
                    data.sessions.map((s) => s.reps.toDouble()).reduce(min),
                    data.sessions.map((s) => s.reps.toDouble()).reduce(max),
                    ticks: ticks,
                    integer: true,
                  );
                  final weightScale = ChartScale.nice(
                    data.sessions.map((s) => s.maxWeight).reduce(min),
                    data.sessions.map((s) => s.maxWeight).reduce(max),
                    ticks: ticks,
                  );
                  return LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: ticks.toDouble(),
                      // Half a slot either side, so the first and last dots sit clear of
                      // the axis labels instead of on top of them.
                      minX: -0.5,
                      maxX: data.sessions.length - 0.5,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                      ),
                      titlesData: _axes(
                        context,
                        box.maxWidth,
                        left: _tickTitles(
                          context,
                          repsScale,
                          label: (v) => fmt.decimal(v, digits: 0),
                        ),
                        right: _tickTitles(
                          context,
                          weightScale,
                          label: (v) => '${fmt.compact(v)} kg',
                          color: weightColor,
                        ),
                        count: data.sessions.length,
                        dateAt: (i) => fmt.numericDayMonth(data.sessions[i].date),
                      ),
                      borderData: FlBorderData(show: false),
                      // Read from the session, never from the plotted y,
                      // which is in tick units.
                      lineTouchData: _tooltip(
                        theme,
                        header: (i) => fmt.dayMonthYear(data.sessions[i].date),
                        value: (spot) {
                          final session = data.sessions[spot.x.toInt()];
                          return spot.barIndex == 0
                              ? l10n.repsCount(session.reps)
                              : fmt.kg(session.maxWeight);
                        },
                      ),
                      lineBarsData: [
                        // Reps line — left axis, theme primary colour.
                        LineChartBarData(
                          spots: [
                            for (final (i, s) in data.sessions.indexed)
                              FlSpot(i.toDouble(), repsScale.toChart(s.reps)),
                          ],
                          isCurved: true,
                          preventCurveOverShooting: true,
                          color: theme.colorScheme.primary,
                          barWidth: 3,
                          dotData: FlDotData(show: true),
                        ),
                        // Weight line — right axis.
                        LineChartBarData(
                          spots: [
                            for (final (i, s) in data.sessions.indexed)
                              FlSpot(
                                i.toDouble(),
                                weightScale.toChart(s.maxWeight),
                              ),
                          ],
                          isCurved: true,
                          preventCurveOverShooting: true,
                          color: weightColor,
                          barWidth: 3,
                          dotData: FlDotData(show: true),
                        ),
                      ],
                    ),
                  );
                  }),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  children: [
                    _buildLegendItem(AppLocalizations.of(context)!.reps, theme.colorScheme.primary),
                    _buildLegendItem(AppLocalizations.of(context)!.weight, ForgeColors.statusWarnFor(Theme.of(context).brightness)),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceAround,
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _buildQuickStat(
                      AppLocalizations.of(context)!.maxWeight,
                      DisplayFormat.of(context).kg(data.sessions.map((s) => s.maxWeight).reduce((a, b) => a > b ? a : b)),
                      theme,
                    ),
                    _buildQuickStat(
                      AppLocalizations.of(context)!.avgSets,
                      DisplayFormat.of(context).decimal(
                        data.sessions
                                .map((s) => s.setCount)
                                .reduce((a, b) => a + b) /
                            data.sessions.length,
                      ),
                      theme,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // === NUTRITION TAB ===

  Widget _buildNutritionTab(ThemeData theme) {
    if (_nutritionLoading) return const LoadingSkeleton(rows: 4);
    if (_nutritionError != null) {
      return ErrorStateView(
        message: AppLocalizations.of(
          context,
        )!.errorLoadingProgress(_nutritionError!),
        onRetry: _loadNutritionData,
      );
    }
    // Each day is measured against its own goal: a trainer's target for a
    // training or a rest day when set, otherwise the user's own. Until the
    // range's training days are known, every day is one.
    final goals = context.watch<UserGoalsProvider>();
    int goalOn(DateTime day) => goals
        .targetFor(
          trainingDay:
              _trainingDays?.contains(DateTime(day.year, day.month, day.day)) ??
              true,
        )
        .calories;

    return RefreshIndicator(
      onRefresh: _loadNutritionData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTimeRangeSelector(
              theme,
              selectedRange: _nutritionRange,
              customStart: _nutritionCustomStart,
              customEnd: _nutritionCustomEnd,
              onChanged: (range, {customStart, customEnd}) {
                setState(() {
                  _nutritionRange = range;
                  _nutritionCustomStart = customStart;
                  _nutritionCustomEnd = customEnd;
                });
                _loadNutritionData();
              },
            ),
            const SizedBox(height: 24),

            if (_dailyData.isNotEmpty) ...[
              _buildNutritionSummaryStats(theme, goalOn),
              const SizedBox(height: 24),

              _buildCalorieTrendChart(theme, goalOn),
              const SizedBox(height: 24),
            ],

            if (_weightRecords.isNotEmpty && _dailyData.isNotEmpty) ...[
              PremiumGate(child: _buildAdaptiveTdeeCard(theme)),
              const SizedBox(height: 24),
              PremiumGate(child: _buildWeightCorrelationChart(theme)),
              const SizedBox(height: 24),
            ],

            if (_dailyData.isNotEmpty) ...[_buildWeeklyAverages(theme)],

            if (_dailyData.isEmpty)
              _buildEmptyState(
                theme,
                Icons.restaurant,
                AppLocalizations.of(context)!.noNutritionDataYet,
                AppLocalizations.of(context)!.logMealsProgress,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNutritionSummaryStats(
    ThemeData theme,
    int Function(DateTime) goalOn,
  ) {
    double average(int Function(DailyNutritionData) field) =>
        loggedAverage(_dailyData, field) ?? 0;

    final avgCalories = average((d) => d.calories);
    final avgProtein = average((d) => d.protein);
    final avgCarbs = average((d) => d.carbs);
    final avgFat = average((d) => d.fat);

    // Counted over the whole range, not just logged days: a day you didn't log
    // genuinely wasn't a day on target, so it belongs in the denominator.
    final onTarget = daysOnTarget(_dailyData, goalOn);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.analytics, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(context)!.summaryStatistics,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.avgCalories,
                    avgCalories.toStringAsFixed(0),
                    Icons.local_fire_department,
                    ForgeColors.statusWarnFor(Theme.of(context).brightness),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    theme,
                    AppLocalizations.of(context)!.daysOnTarget,
                    '$onTarget/${_dailyData.length}',
                    Icons.check_circle,
                    ForgeColors.statusOkFor(Theme.of(context).brightness),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildMacroStat(
                    AppLocalizations.of(context)!.proteinLabel,
                    avgProtein.toStringAsFixed(0),
                    ForgeColors.proteinColor,
                    theme,
                  ),
                ),
                Expanded(
                  child: _buildMacroStat(
                    AppLocalizations.of(context)!.carbsLabel,
                    avgCarbs.toStringAsFixed(0),
                    ForgeColors.carbsColor,
                    theme,
                  ),
                ),
                Expanded(
                  child: _buildMacroStat(
                    AppLocalizations.of(context)!.fatLabel,
                    avgFat.toStringAsFixed(0),
                    ForgeColors.fatColor,
                    theme,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalorieTrendChart(ThemeData theme, int Function(DateTime) goalOn) {
    // Aggregate to weekly averages when there's more than a month of data.
    final useWeekly = _dailyData.length > 30;
    final List<({String label, double calories, double goal})> points;

    if (useWeekly) {
      final Map<int, List<DailyNutritionData>> byWeek = {};
      for (final d in _dailyData) {
        byWeek.putIfAbsent(weekKey(d.date), () => []).add(d);
      }
      final sortedKeys = byWeek.keys.toList()..sort();
      points = sortedKeys.map((k) {
        final days = byWeek[k]!;
        final avg = loggedAverage(days, (d) => d.calories) ?? 0.0;
        final logged = days.where((d) => d.logged).toList();
        final label = DisplayFormat.of(context).numericDayMonth(days.first.date);
        // Against the mean of the goals of the days the average is of.
        final goalDays = logged.isEmpty ? days : logged;
        final goal = goalDays.map((d) => goalOn(d.date)).reduce((a, b) => a + b) /
            goalDays.length;
        return (label: label, calories: avg, goal: goal);
      }).toList();
    } else {
      points = _dailyData
          .map((d) => (
                label: DisplayFormat.of(context).numericDayMonth(d.date),
                calories: d.calories.toDouble(),
                goal: goalOn(d.date).toDouble(),
              ))
          .toList();
    }

    final fmt = DisplayFormat.of(context);
    final l10n = AppLocalizations.of(context)!;
    final values = [for (final p in points) ...[p.calories, p.goal]];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.calorieTrend,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              child: LayoutBuilder(builder: (context, box) {
              final ticks = _ticksThatFit(context, box.maxHeight);
              final scale = ChartScale.nice(
                values.reduce(min),
                values.reduce(max),
                ticks: ticks,
                integer: true,
              );
              return LineChart(
                LineChartData(
                  minY: 0,
                  maxY: ticks.toDouble(),
                  // Half a slot either side, so the first and last dots sit clear of
                  // the axis labels instead of on top of them.
                  minX: -0.5,
                  maxX: points.length - 0.5,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 1,
                  ),
                  titlesData: _axes(
                    context,
                    box.maxWidth,
                    left: _tickTitles(
                      context,
                      scale,
                      label: (v) => fmt.decimal(v, digits: 0),
                    ),
                    count: points.length,
                    dateAt: (i) => points[i].label,
                  ),
                  borderData: FlBorderData(show: false),
                  lineTouchData: _tooltip(
                    theme,
                    header: (i) => points[i].label,
                    value: (spot) {
                      final p = points[spot.x.toInt()];
                      return spot.barIndex == 0
                          ? '${l10n.goal}: ${fmt.kcal(p.goal)}'
                          : fmt.kcal(p.calories);
                    },
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: List.generate(
                        points.length,
                        (i) => FlSpot(i.toDouble(), scale.toChart(points[i].goal)),
                      ),
                      isCurved: false,
                      color: Colors.grey,
                      barWidth: 2,
                      dotData: FlDotData(show: false),
                      dashArray: [5, 5],
                    ),
                    LineChartBarData(
                      spots: List.generate(
                        points.length,
                        (i) => FlSpot(i.toDouble(), scale.toChart(points[i].calories)),
                      ),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: theme.colorScheme.primary,
                      barWidth: 3,
                      dotData: FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: theme.colorScheme.primary.withValues(alpha: 0.15),
                      ),
                    ),
                  ],
                ),
              );
              }),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              children: [
                _buildLegendItem(AppLocalizations.of(context)!.actual, theme.colorScheme.primary),
                _buildLegendItem(AppLocalizations.of(context)!.goal, Colors.grey),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<AdaptiveTdeeResult>? _tdeeFuture;

  /// Adaptive TDEE (premium): expenditure reverse-calculated from logged
  /// intake vs. trend weight, with an honest insufficient-data state.
  Widget _buildAdaptiveTdeeCard(ThemeData theme) {
    final l10n = AppLocalizations.of(context)!;
    _tdeeFuture ??= AdaptiveTdeeService(context.read<AppDatabase>()).compute();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<AdaptiveTdeeResult>(
          future: _tdeeFuture,
          builder: (context, snapshot) {
            final result = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.adaptiveTdeeTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                if (result == null)
                  const Center(child: CircularProgressIndicator())
                else if (!result.sufficientData)
                  Text(
                    l10n.adaptiveTdeeInsufficient,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.adaptiveTdeeEstimate),
                      Text(
                        '${result.tdee!.round()} kcal',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.adaptiveTdeeRecommended),
                      Text(
                        '${result.recommendedTarget!.round()} kcal',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.adaptiveTdeeBasis(result.daysUsed),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.adaptiveTdeeUncertainty,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.adaptiveTdeeNotMedicalAdvice,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  // A trainer's targets replace the user's own goal, so applying
                  // the estimate to it would change nothing the user sees.
                  if (context
                      .watch<UserGoalsProvider>()
                      .targetsSetByTrainer) ...[
                    const SizedBox(height: 12),
                    const TrainerTargetsNote(),
                  ] else ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final kcal = result.recommendedTarget!.round();
                          final goals = context.read<UserGoalsProvider>();
                          final db = context.read<AppDatabase>();
                          final messenger = ScaffoldMessenger.of(context);
                          final own = goals.ownGoals;
                          String appliedMsg;
                          if (own.hasRestDay) {
                            // The estimate is an average over its window, so
                            // both goals move by the same amount until the
                            // window's own training and rest days average it.
                            const window = AdaptiveTdeeService.windowDays;
                            final now = DateTime.now();
                            final trainingDays =
                                await db.scheduledWorkoutDao.trainingDaysIn(
                                  DateTime(now.year, now.month, now.day - window),
                                  DateTime(now.year, now.month, now.day + 1),
                                );
                            final shifted = own.shiftedToAverage(
                              kcal,
                              trainingDays: trainingDays.length,
                              restDays: window + 1 - trainingDays.length,
                              floor: kMinimumCalorieTarget,
                            );
                            await goals.saveOwnGoals(shifted);
                            appliedMsg = l10n.adaptiveTdeeAppliedSplit(
                              shifted.trainingDay.calories,
                              shifted.restDay!.calories,
                            );
                          } else {
                            await goals.saveCalorieGoal(kcal);
                            appliedMsg = l10n.adaptiveTdeeApplied(kcal);
                          }
                          messenger.showSnackBar(
                            SnackBar(content: Text(appliedMsg)),
                          );
                        },
                        child: Text(l10n.adaptiveTdeeApply),
                      ),
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildWeightCorrelationChart(ThemeData theme) {
    final correlationData = <CorrelationPoint>[];

    for (final weight in _weightRecords) {
      final matchingDay = _dailyData.firstWhere(
        (d) =>
            d.date.year == weight.date.year &&
            d.date.month == weight.date.month &&
            d.date.day == weight.date.day,
        orElse:
            () => DailyNutritionData(
              date: weight.date,
              calories: 0,
              protein: 0,
              carbs: 0,
              fat: 0,
            ),
      );

      if (matchingDay.calories > 0) {
        correlationData.add(
          CorrelationPoint(
            date: weight.date,
            weight: weight.weight,
            calories: matchingDay.calories,
          ),
        );
      }
    }

    if (correlationData.isEmpty) return const SizedBox.shrink();

    // kg on the left, kcal on the right, over the same grid lines; both
    // lines are plotted in tick units.
    final fmt = DisplayFormat.of(context);
    final weightColor = ForgeColors.statusOkFor(theme.brightness);
    final caloriesColor = ForgeColors.statusWarnFor(theme.brightness);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.weightCalorieCorrelation,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              height: 250,
              child: LayoutBuilder(builder: (context, box) {
              final ticks = _ticksThatFit(context, box.maxHeight);
              final weightScale = ChartScale.nice(
                correlationData.map((c) => c.weight).reduce(min),
                correlationData.map((c) => c.weight).reduce(max),
                ticks: ticks,
              );
              final calorieScale = ChartScale.nice(
                correlationData.map((c) => c.calories.toDouble()).reduce(min),
                correlationData.map((c) => c.calories.toDouble()).reduce(max),
                ticks: ticks,
                integer: true,
              );
              return LineChart(
                LineChartData(
                  minY: 0,
                  maxY: ticks.toDouble(),
                  // Half a slot either side, so the first and last dots sit clear of
                  // the axis labels instead of on top of them.
                  minX: -0.5,
                  maxX: correlationData.length - 0.5,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 1,
                  ),
                  titlesData: _axes(
                    context,
                    box.maxWidth,
                    left: _tickTitles(
                      context,
                      weightScale,
                      label: (v) => '${fmt.compact(v)} kg',
                      color: weightColor,
                    ),
                    right: _tickTitles(
                      context,
                      calorieScale,
                      label: fmt.kcal,
                      color: caloriesColor,
                    ),
                    count: correlationData.length,
                    dateAt: (i) => fmt.numericDayMonth(correlationData[i].date),
                  ),
                  borderData: FlBorderData(show: false),
                  lineTouchData: _tooltip(
                    theme,
                    header: (i) => fmt.dayMonthYear(correlationData[i].date),
                    value: (spot) {
                      final c = correlationData[spot.x.toInt()];
                      return spot.barIndex == 0
                          ? fmt.kg(c.weight)
                          : fmt.kcal(c.calories);
                    },
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (final (i, c) in correlationData.indexed)
                          FlSpot(i.toDouble(), weightScale.toChart(c.weight)),
                      ],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: weightColor,
                      barWidth: 3,
                      dotData: FlDotData(show: true),
                    ),
                    LineChartBarData(
                      spots: [
                        for (final (i, c) in correlationData.indexed)
                          FlSpot(i.toDouble(), calorieScale.toChart(c.calories)),
                      ],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: caloriesColor,
                      barWidth: 3,
                      dotData: FlDotData(show: true),
                    ),
                  ],
                ),
              );
              }),
            ),

            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              children: [
                _buildLegendItem(AppLocalizations.of(context)!.weight, ForgeColors.statusOkFor(Theme.of(context).brightness)),
                _buildLegendItem(AppLocalizations.of(context)!.calories, ForgeColors.statusWarnFor(Theme.of(context).brightness)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeeklyAverages(ThemeData theme) {
    final Map<int, List<DailyNutritionData>> weeklyData = {};

    for (final day in _dailyData) {
      final weekNum = weekKey(day.date);
      weeklyData.putIfAbsent(weekNum, () => []).add(day);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.weeklyAverages,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            ...weeklyData.entries.map((entry) {
              final weekData = entry.value;
              final avgCal = loggedAverage(weekData, (d) => d.calories);

              final firstDay = weekData.first.date;
              final lastDay = weekData.last.date;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${DisplayFormat.of(context).dayMonth(firstDay)} – ${DisplayFormat.of(context).dayMonth(lastDay)}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        avgCal == null
                            ? '—'
                            : '${DisplayFormat.of(context).decimal(avgCal, digits: 0)} ${AppLocalizations.of(context)!.calPerDay}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // === SHARED WIDGETS ===

  Widget _buildTimeRangeSelector(
    ThemeData theme, {
    required TimeRange selectedRange,
    DateTime? customStart,
    DateTime? customEnd,
    required void Function(TimeRange range, {DateTime? customStart, DateTime? customEnd}) onChanged,
  }) {
    final hasPremium = context.watch<AccessProvider>().hasPremiumAccess;

    Widget premiumChip(String label, TimeRange range) => ChoiceChip(
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              if (!hasPremium) ...[
                const SizedBox(width: 4),
                const Icon(Icons.lock, size: 12),
              ],
            ],
          ),
          selected: selectedRange == range,
          onSelected: (_) {
            if (!hasPremium) {
              openPaywall(context);
            } else {
              onChanged(range);
            }
          },
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.timeRange,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ChoiceChip(
                  label: Text(AppLocalizations.of(context)!.sevenDays),
                  selected: selectedRange == TimeRange.week,
                  onSelected: (_) => onChanged(TimeRange.week),
                ),
                ChoiceChip(
                  label: Text(AppLocalizations.of(context)!.thirtyDays),
                  selected: selectedRange == TimeRange.month,
                  onSelected: (_) => onChanged(TimeRange.month),
                ),
                ChoiceChip(
                  label: Text(AppLocalizations.of(context)!.ninetyDays),
                  selected: selectedRange == TimeRange.threeMonths,
                  onSelected: (_) => onChanged(TimeRange.threeMonths),
                ),
                premiumChip(AppLocalizations.of(context)!.allTime, TimeRange.allTime),
                ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(AppLocalizations.of(context)!.custom),
                      if (!hasPremium) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.lock, size: 12),
                      ],
                    ],
                  ),
                  selected: selectedRange == TimeRange.custom,
                  onSelected: (_) async {
                    if (!hasPremium) {
                      openPaywall(context);
                      return;
                    }
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDateRange: DateTimeRange(
                        start: DateTime.now().subtract(const Duration(days: 30)),
                        end: DateTime.now(),
                      ),
                    );
                    if (picked != null) {
                      onChanged(TimeRange.custom, customStart: picked.start, customEnd: picked.end);
                    }
                  },
                ),
              ],
            ),
            if (selectedRange == TimeRange.custom &&
                customStart != null &&
                customEnd != null) ...[
              const SizedBox(height: 8),
              Text(
                '${DisplayFormat.of(context).dayMonthYear(customStart)} – ${DisplayFormat.of(context).dayMonthYear(customEnd)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    ThemeData theme,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroStat(
    String label,
    String value,
    Color color,
    ThemeData theme,
  ) {
    return Column(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(height: 4),
        Text(
          '$value g',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }

  Widget _buildQuickStat(String label, String value, ThemeData theme) {
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }

  // The axes are sized from their labels as the user's text size draws them,
  // as `WeightChart` does: fixed reserved sizes and a fixed four steps wrapped
  // "100 kg" digit by digit and stacked the labels at 200 % text
  // (docs/progress-charts.md §8).
  static const _axisGap = 8.0;
  static const _axisLabelStyle = TextStyle(fontSize: 10);

  /// [text]'s size as an axis label, at the user's text size.
  Size _axisLabelSize(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(_axisLabelStyle),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  /// How many grid steps fit in a chart [height] tall, between one and four:
  /// each value label gets twice its own height, so neighbours never touch.
  /// Both axes of a chart take the same count, so they share grid lines.
  int _ticksThatFit(BuildContext context, double height) {
    final label = _axisLabelSize(context, '0').height;
    return ((height - label - _axisGap) / (label * 2)).floor().clamp(1, 4);
  }

  /// A value axis drawn from [scale]: one label per grid line (the chart
  /// plots in tick units, so the lines sit at whole numbers), each the round
  /// value the scale puts there, and as wide as its widest label.
  SideTitles _tickTitles(
    BuildContext context,
    ChartScale scale, {
    required String Function(double value) label,
    Color? color,
  }) => SideTitles(
    showTitles: true,
    reservedSize: List.generate(
          scale.ticks + 1,
          (i) => _axisLabelSize(context, label(scale.tick(i))).width,
        ).reduce(max) +
        _axisGap,
    interval: 1,
    getTitlesWidget: (value, meta) {
      final i = value.round();
      if ((value - i).abs() > 1e-6) return const SizedBox.shrink();
      return SideTitleWidget(
        meta: meta,
        space: _axisGap,
        // The top label stays inside the chart rather than half above it.
        fitInside: SideTitleFitInsideData.fromTitleMeta(
          meta,
          distanceFromEdge: 0,
        ),
        child: Text(
          label(scale.tick(i)),
          style: _axisLabelStyle.copyWith(color: color),
          maxLines: 1,
          softWrap: false,
        ),
      );
    },
  );

  /// A chart's titles: the [left] and [right] value axes, and a date under
  /// every n-th of [count] points, as many as fit side by side in [width].
  /// Left to fl_chart, the last date was placed wherever the data ended and
  /// printed on top of its neighbour ("27/912/10").
  FlTitlesData _axes(
    BuildContext context,
    double width, {
    required SideTitles left,
    SideTitles? right,
    required int count,
    required String Function(int index) dateAt,
  }) {
    final dateWidth = List.generate(
          count,
          (i) => _axisLabelSize(context, dateAt(i)).width,
        ).reduce(max) +
        _axisGap;
    // With no right axis, an empty one half a date wide keeps the last
    // date, centred on its dot, inside the card.
    right ??= SideTitles(
      showTitles: true,
      reservedSize: dateWidth / 2,
      getTitlesWidget: (_, _) => const SizedBox.shrink(),
    );
    final slot = (width - left.reservedSize - right.reservedSize) / count;
    final every = max(1, (dateWidth / slot).ceil());
    return FlTitlesData(
      leftTitles: AxisTitles(sideTitles: left),
      rightTitles: AxisTitles(sideTitles: right),
      topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: _axisLabelSize(context, '0').height + _axisGap,
          interval: 1,
          getTitlesWidget: (value, meta) {
            final i = value.toInt();
            if (value != i || i < 0 || i >= count || i % every != 0) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: _axisGap),
              child: Text(
                dateAt(i),
                style: _axisLabelStyle,
                maxLines: 1,
                softWrap: false,
              ),
            );
          },
        ),
      ),
    );
  }

  /// The tooltip every chart here shares: the point's date, then each touched
  /// line's value in that line's colour. [value] reads the record at the
  /// spot's x — never `spot.y`, which is in tick units, and which fl_chart's
  /// default tooltip printed raw ("0.3333333333333333").
  LineTouchData _tooltip(
    ThemeData theme, {
    required String Function(int index) header,
    required String Function(LineBarSpot spot) value,
  }) {
    final base = TextStyle(color: theme.colorScheme.onSurface, fontSize: 12);
    return LineTouchData(
      touchTooltipData: LineTouchTooltipData(
        getTooltipColor: (_) => theme.colorScheme.surfaceContainerHighest,
        // In the light theme that fill is the card's own white.
        tooltipBorder: BorderSide(color: theme.colorScheme.outlineVariant),
        fitInsideHorizontally: true,
        fitInsideVertically: true,
        getTooltipItems: (spots) => [
          for (final (i, spot) in spots.indexed)
            LineTooltipItem(
              i == 0 ? '${header(spot.x.toInt())}\n' : '',
              base,
              children: [
                TextSpan(
                  text: value(spot),
                  style: base.copyWith(
                    color: spot.bar.color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  /// `theme` is still taken so the four call sites need no edit; EmptyStateView
  /// reads the scheme itself.
  Widget _buildEmptyState(
    ThemeData theme,
    IconData icon,
    String title,
    String subtitle,
  ) {
    return EmptyStateView(icon: icon, title: title, message: subtitle);
  }
}

// === DATA MODELS ===

class ExerciseProgressData {
  /// Carried so a row can be matched against data keyed by exercise — the
  /// all-time personal bests — rather than by name, which is neither unique
  /// nor stable across a rename.
  final int exerciseId;
  final String exerciseName;
  final List<ExerciseSessionData> sessions;

  ExerciseProgressData({
    required this.exerciseId,
    required this.exerciseName,
    required this.sessions,
  });
}

class ExerciseSessionData {
  final DateTime date;
  final double totalVolume;
  final double maxWeight;
  final int totalReps;
  final int setCount;
  final int reps;

  ExerciseSessionData({
    required this.date,
    required this.totalVolume,
    required this.maxWeight,
    required this.totalReps,
    required this.setCount,
    required this.reps,
  });
}

/// The mean of [field] over the days the user logged, or null if none were.
///
/// Every average on the Progress screen goes through this. A day nobody logged
/// is not a 0 kcal day: averaging it in pulled a week with three logged days
/// to under half of what was eaten, and the weekly rows did that while the
/// summary card beside them didn't, so the two disagreed.
@visibleForTesting
double? loggedAverage(
  List<DailyNutritionData> days,
  int Function(DailyNutritionData) field,
) {
  final logged = days.where((d) => d.logged);
  return logged.isEmpty
      ? null
      : logged.map(field).reduce((a, b) => a + b) / logged.length;
}

/// How many logged days came within 10% of their own day's goal.
///
/// Counted over the range's days, not just the logged ones: a day nobody
/// logged genuinely wasn't a day on target, so it belongs in the denominator
/// (the caller's), and is never on target itself. [goalOn] is the day's goal,
/// which differs between a trainer's training- and rest-day targets.
@visibleForTesting
int daysOnTarget(
  List<DailyNutritionData> days,
  int Function(DateTime) goalOn,
) => days.where((d) {
  if (!d.logged) return false;
  final goal = goalOn(d.date);
  return (d.calories - goal).abs() <= goal * 0.1;
}).length;

class DailyNutritionData {
  final DateTime date;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;

  /// Whether the user logged any food this day. A day with nothing logged is
  /// not a zero-calorie day, and averaging it in as one understates intake.
  final bool logged;

  DailyNutritionData({
    required this.date,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.logged = true,
  });
}

class CorrelationPoint {
  final DateTime date;
  final double weight;
  final int calories;

  CorrelationPoint({
    required this.date,
    required this.weight,
    required this.calories,
  });
}
