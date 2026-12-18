// lib/feature/presentation/view/food_tracking_screen.dart
import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:ForgeForm/feature/auth/presentation/providers/auth_provider.dart';
import 'package:ForgeForm/core/network/api_error.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/nutrition/nutrient_pins_api.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart' show LoadingSkeleton;
import 'package:ForgeForm/core/widgets/tracked_nutrients_card.dart';
import 'package:ForgeForm/core/widgets/trainer_targets_note.dart';
import 'package:ForgeForm/feature/dashboard/view/dashboard_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/meal_category_label.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/feature/progress/presentation/view/progress_dashboard_view.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../data/models/food_item_model.dart';
import '../../data/repositories/meal_template_repository.dart';
import '../../data/repositories/nutrition_repository.dart';
import 'food_add_screen.dart';
import 'food_detail_view.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import '../widgets/portion_sheet.dart';
import '../widgets/food_entry_tile.dart';

// Create a global key to access the FoodTrackingScreen state
final globalFoodTrackingKey = GlobalKey<_FoodTrackingScreenState>();

class FoodTrackingScreen extends StatefulWidget {
  const FoodTrackingScreen({super.key});

  @override
  State<FoodTrackingScreen> createState() => _FoodTrackingScreenState();
}

class _FoodTrackingScreenState extends State<FoodTrackingScreen> {
  late final AppDatabase db;
  late final NutritionRepository _repository;
  Map<String, List<FoodItemData>> _mealFoods = {};
  bool _isLoading = false;
  bool _savingTemplate = false;
  DateTime _selectedDate = DateTime.now();

  /// Whether [_selectedDate] is a training day, which picks between a
  /// trainer's training- and rest-day targets. True until known.
  bool _isTrainingDay = true;

  /// Not day-specific — a coach's pin selection applies to every day, so this
  /// is fetched once rather than re-fetched on every date change. Null until
  /// either the last-seen pins or the server's answer arrive: an empty list
  /// means "nothing pinned" and must not stand in for "not loaded yet".
  List<String>? _pinnedNutrients;

  /// The signed-in account, which keys the remembered pins.
  String? _userId;

  /// Every food logged today, summed. Each [FoodItemData] already stores its
  /// nutrients scaled to the amount actually logged (see
  /// `docs/trainer-console-micronutrients.md` for the two bugs that made that
  /// untrue before this feature), so no rescaling happens here — a plain
  /// null-preserving sum across every meal's foods.
  ExtendedNutrients get _dayMicronutrients => ExtendedNutrients.sum(
        _mealFoods.values.expand((foods) => foods).map(
              (food) => food.extendedNutrientsJson == null
                  ? ExtendedNutrients.empty
                  : ExtendedNutrients.fromJsonString(food.extendedNutrientsJson!),
            ),
      );

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  @override
  void initState() {
    super.initState();
    // Get the database instance from Provider instead of creating a new one
    db = Provider.of<AppDatabase>(context, listen: false);
    _repository = NutritionRepository(db);
    loadNutritionData();
    unawaited(_loadPinnedNutrients());
  }

  Future<void> _loadPinnedNutrients() async {
    final userId = _userId ??= ProviderScope.containerOf(
      context,
      listen: false,
    ).read(authProvider).user?.username;
    // The pins this account last saw show at once; the request below only
    // corrects them. A cold start waits seconds on the network otherwise.
    if (userId != null && _pinnedNutrients == null) {
      final cached = await NutrientPinsApi.cachedPins(userId);
      if (mounted && cached != null && _pinnedNutrients == null) {
        setState(() => _pinnedNutrients = cached);
      }
    }
    try {
      final pins = await NutrientPinsApi().fetchMyPins(userId: userId);
      if (mounted) setState(() => _pinnedNutrients = pins);
    } catch (_) {
      // Keep whatever is shown; with nothing known the card falls back to
      // its empty state rather than a second error state on a screen whose
      // main job is the food log.
      if (mounted && _pinnedNutrients == null) {
        setState(() => _pinnedNutrients = const []);
      }
    }
  }

  void _prevDay() => setState(() {
        _selectedDate = _selectedDate.subtract(const Duration(days: 1));
        loadNutritionData();
      });

  void _nextDay() => setState(() {
        _selectedDate = _selectedDate.add(const Duration(days: 1));
        loadNutritionData();
      });

  void _goToday() => setState(() {
        _selectedDate = DateTime.now();
        loadNutritionData();
      });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      loadNutritionData();
    }
  }

  Future<void> _editPortion(String category, FoodItemData food) async {
    final l10n = AppLocalizations.of(context)!;
    final newGramm = await showPortionSheet(
      context,
      food: food,
      title: l10n.editPortion,
    );
    if (newGramm == null || newGramm == food.gramm) return;
    final base = food.gramm > 0 ? food.gramm : 100;
    final ratio = newGramm / base;
    // Rescale from `base`, not implicitly from 100 — a food's stored
    // micronutrients represent its own current serving, which for a
    // re-added local food is not always 100g. See
    // `docs/trainer-console-micronutrients.md`.
    final existingNutrients = food.extendedNutrientsJson == null
        ? null
        : ExtendedNutrients.fromJsonString(food.extendedNutrientsJson!);
    final rescaledNutrients = existingNutrients?.rescale(
      fromGrams: base.toDouble(),
      toGrams: newGramm.toDouble(),
    );
    await db.foodItemDao.updateFoodItem(
      food.id,
      calories: (food.calories * ratio).round(),
      protein: (food.protein * ratio).round(),
      carbs: (food.carbs * ratio).round(),
      fat: (food.fat * ratio).round(),
      gramm: newGramm,
      extendedNutrientsJson: Value(rescaledNutrients?.toJsonString()),
    );
    loadNutritionData();
    _refreshDashboard();
  }

  /// Guarded before its first await, so a double tap opens one dialog.
  Future<void> _saveMealAsTemplate(
    String category,
    List<FoodItemData> foods,
  ) async {
    if (_savingTemplate) return;
    setState(() => _savingTemplate = true);
    try {
      final l10n = AppLocalizations.of(context)!;
      final repo = context.read<MealTemplateRepository>();
      // The same free-plan limit both create buttons on the templates
      // screen ask.
      if (!context.read<AccessProvider>().hasPremiumAccess &&
          !await repo.canCreateOnFreePlan()) {
        if (mounted) openPaywall(context);
        return;
      }
      if (!mounted) return;
      final label = mealCategoryLabel(l10n, category);
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _TemplateNameDialog(
          title: l10n.saveMealAsTemplate(label),
          initialName: label,
        ),
      );
      if (name == null || !mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        await repo.saveMealAsTemplate(
          name: name,
          category: category,
          foods: foods,
        );
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.templateCreatedSuccessfully)),
        );
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.errorCreatingTemplate(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _savingTemplate = false);
    }
  }

  // Nutrition mutations (add/edit/delete) only update this screen's own
  // state via loadNutritionData(). DashboardScreen shows a separate daily
  // calorie total that isn't recomputed just by switching tabs (it lives in
  // an IndexedStack), so it must be nudged explicitly whenever food data
  // actually changes.
  void _refreshDashboard() {
    globalDashboardKey.currentState?.refresh();
    globalProgressKey.currentState?.reloadNutritionData();
  }

  // Making this method public so it can be called from outside
  Future<void> loadNutritionData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      const mealCategories = ['Breakfast', 'Lunch', 'Dinner', 'Snacks'];
      final mealFoods = <String, List<FoodItemData>>{};

      final date = _selectedDate;
      for (final category in mealCategories) {
        mealFoods[category] = await _repository.getFoodItemsForCategory(
          category,
          date: date,
        );
      }
      // The goals provider answers `true` without a query unless the trainer
      // set separate rest-day targets. After a pull it has been reloaded
      // before this runs (`main.dart`'s `_pull` awaits it).
      final isTrainingDay = mounted
          ? await context.read<UserGoalsProvider>().isTrainingDay(date)
          : true;

      // A day switched to while this was loading starts a load of its own;
      // this one's answer is for a day no longer on screen.
      if (mounted && date == _selectedDate) {
        setState(() {
          _mealFoods = mealFoods;
          _isTrainingDay = isTrainingDay;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.failedToLoadData(e)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ForgeAppBar(
        title: AppLocalizations.of(context)!.food,
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(),
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.restaurant_menu, color: Colors.white),
            tooltip: AppLocalizations.of(context)!.mealTemplates,
            onPressed: () {
              context.push('/meal-templates');
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: AppLocalizations.of(context)!.refresh,
            onPressed: loadNutritionData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([
          loadNutritionData(),
          _loadPinnedNutrients(),
        ]),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ContentPane(
            child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDateNav(),
                const SizedBox(height: 8),
                _buildDailySummary(),
                const SizedBox(height: 16),
                _buildTrackedNutrients(),
                const SizedBox(height: 24),
                _buildMealsList(),
              ],
            ),
          ),
          )
        ),
      ),
    );
  }

  Widget _buildDateNav() {
    // "Sa., 3. Okt. 2026" in German — a fixed 'EEE, d MMM yyyy' dropped the
    // day's full stop — and still "Sat, 3 Oct 2026" in English.
    final dateFormat = DisplayFormat.of(context).shortWeekdayDate;
    final l10n = AppLocalizations.of(context)!;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 18),
          tooltip: l10n.previousDay,
          onPressed: _prevDay,
        ),
        // Flexible, so a long date at a large text size is shortened rather
        // than pushing the arrows off the row.
        Flexible(
          child: TextButton(
            onPressed: _pickDate,
            child: Text(
              dateFormat(_selectedDate),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              semanticsLabel:
                  '${dateFormat(_selectedDate)}. ${l10n.pickDate}',
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.arrow_forward_ios, size: 18),
          tooltip: l10n.nextDay,
          onPressed: _nextDay,
        ),
        if (!_isToday)
          TextButton(
            onPressed: _goToday,
            child: Text(l10n.today),
          ),
      ],
    );
  }

  /// Read-only for a linked client — their coach chose what to track. An
  /// unlinked, premium user has nobody to choose for them, so they pick
  /// their own via `PUT api/TrainerClient/my-nutrient-pins`; the server
  /// refuses that write for anyone with an active trainer, so this client
  /// gate is UX only, not the enforcement. Gated on the same premium flag as
  /// the per-food card (`food_detail_view.dart`) — see
  /// docs/trainer-console-micronutrients.md for why the gate is enforced
  /// server-side too, and why device-side IAP premium is invisible to that
  /// server-side check.
  Widget _buildTrackedNutrients() {
    final l10n = AppLocalizations.of(context)!;
    final access = context.read<AccessProvider>();
    final canSelfPick = access.hasPremiumAccess && !access.isTrainerClient;
    final pins = _pinnedNutrients;
    if (pins == null && access.hasPremiumAccess) {
      return const SizedBox(height: 120, child: LoadingSkeleton(rows: 1));
    }
    return TrackedNutrientsCard(
      locked: !access.hasPremiumAccess,
      pinnedKeys: pins ?? const [],
      nutrients: _dayMicronutrients,
      dayScope: true,
      subtitle: l10n.trackedNutrientsSubtitleTrainee,
      onTogglePin: canSelfPick ? _toggleMyPin : null,
    );
  }

  Future<void> _toggleMyPin(String key) async {
    final before = _pinnedNutrients ?? const <String>[];
    final after = before.contains(key)
        ? before.where((k) => k != key).toList()
        : [...before, key];

    setState(() => _pinnedNutrients = after);

    try {
      await NutrientPinsApi().setMyPins(after, userId: _userId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pinnedNutrients = before);
      // Name the reason the server gave by its code, so the revert isn't
      // silent; its `message` is English-only, never shown.
      final l10n = AppLocalizations.of(context)!;
      final code = apiErrorCode(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (code) {
            'has_active_trainer' => l10n.trackedNutrientsManagedByCoach,
            'not_entitled' => l10n.trackedNutrientsNeedsPremium,
            _ => l10n.failedToSaveTrackedNutrients(e),
          }),
        ),
      );
    }
  }

  Widget _buildDailySummary() {
    final locale = Localizations.localeOf(context).toString();
    // "Samstag, 3. Oktober", not "Samstag, Oktober 3", which a fixed
    // 'EEEE, MMMM d' pattern printed in every language.
    final dateFormat = DisplayFormat.of(context).weekdayDayMonth;
    final goals = Provider.of<UserGoalsProvider>(context);
    final target = goals.targetFor(trainingDay: _isTrainingDay);
    final calorieGoal = target.calories;
    // Calculate daily totals from _mealFoods
    int totalCalories = 0;
    int totalProtein = 0;
    int totalCarbs = 0;
    int totalFat = 0;
    _mealFoods.forEach((_, foods) {
      for (final food in foods) {
        totalCalories += food.calories;
        totalProtein += food.protein;
        totalCarbs += food.carbs;
        totalFat += food.fat;
      }
    });
    final progress = calorieGoal > 0 ? totalCalories / calorieGoal : 0.0;

    final loc = AppLocalizations.of(context)!;
    final percent = NumberFormat.decimalPercentPattern(
      locale: locale,
      decimalDigits: 1,
    );
    String shareOf(int kcal) =>
        percent.format(calorieGoal > 0 ? kcal / calorieGoal : 0);
    // A macro the trainer set a target for reads against it ("of 160 g");
    // one without stays a share of the day's calories.
    String subline(int? targetGrams, int kcal) => targetGrams == null
        ? shareOf(kcal)
        : DisplayFormat.of(context).ofTargetGrams(targetGrams);

    // Flat like every other card (the theme's), keeping the 16px hero radius.
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateFormat(_selectedDate),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$totalCalories / $calorieGoal kcal',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                if (TrainerTargetsNote.forGoals(
                      goals,
                      loc,
                      trainingDay: _isTrainingDay,
                    )
                    case final note?) ...[
                  const SizedBox(height: 8),
                  note,
                ],
              ],
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              backgroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(
                progress > 1 ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // The fixed macro colours on the icon; the numbers in the
                // text colour. They were pastel tints of the macro colours as
                // text, which measured 2.0-3.0:1 on a white card.
                _buildNutrientSummary(
                  loc.proteinLabel,
                  loc.gramsShort(totalProtein),
                  Icons.egg_outlined,
                  ForgeColors.proteinColor,
                  subline(target.proteinG, totalProtein * 4),
                ),
                _buildNutrientSummary(
                  loc.carbsLabel,
                  loc.gramsShort(totalCarbs),
                  Icons.grain,
                  ForgeColors.carbsColor,
                  subline(target.carbsG, totalCarbs * 4),
                ),
                _buildNutrientSummary(
                  loc.fatLabel,
                  loc.gramsShort(totalFat),
                  Icons.water_drop_outlined,
                  ForgeColors.fatColor,
                  subline(target.fatG, totalFat * 9),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNutrientSummary(
    String label,
    String value,
    IconData icon,
    Color color,
    String percentage,
  ) {
    // Each takes a third of the row, so a long label ("Kohlenhydrate") at a
    // large text size stays in its own column instead of overflowing the card.
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Montserrat',
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          // Scaled down, not wrapped: a third of a 360 dp row is narrower than
          // "Kohlenhydrate", and wrapping broke the word ("Kohlenhydrat/e").
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: const TextStyle(fontSize: 14)),
          ),
          // bodySmall's grey clears AA at 12px; onSurface at 55% did not.
          Text(percentage, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildMealsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.food,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ..._mealFoods.entries.map((entry) {
          return _buildMealCard(entry.key, entry.value);
        }),
      ],
    );
  }

  Widget _buildMealCard(String category, List<FoodItemData> foods) {
    final totalCalories = foods.fold(0, (sum, food) => sum + food.calories);

    return Builder(
      builder:
          (localContext) => Card(
            margin: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row: Meal Name and Calories
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        mealCategoryLabel(AppLocalizations.of(localContext)!, category),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '$totalCalories kcal',
                        style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 0.5),

                  // Buttons Row
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (foods.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.bookmark_add_outlined),
                            tooltip: AppLocalizations.of(context)!
                                .saveMealAsTemplate(
                              mealCategoryLabel(
                                AppLocalizations.of(context)!,
                                category,
                              ),
                            ),
                            onPressed: _savingTemplate
                                ? null
                                : () => _saveMealAsTemplate(category, foods),
                          ),
                        TextButton(
                          onPressed: () async {
                            await Navigator.push(
                              localContext,
                              MaterialPageRoute(
                                builder:
                                    (context) => FoodAddScreen(
                                          category: category,
                                          date: _selectedDate,
                                        ),
                              ),
                            );
                            loadNutritionData();
                            _refreshDashboard();
                          },
                          // A bare "+" is the only affordance for adding food
                          // to this category, so it has to say which category
                          // it belongs to — there is one per meal and they are
                          // otherwise indistinguishable.
                          child: Tooltip(
                            message: AppLocalizations.of(
                              context,
                            )!.addFoodToCategory(
                              mealCategoryLabel(
                                AppLocalizations.of(context)!,
                                category,
                              ),
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              child: const Center(
                                child: Icon(Icons.add, size: 22),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Meal Items
                  if (foods.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12.0),
                      child: Text(
                        AppLocalizations.of(context)!.noFoodAdded,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    Column(
                      children:
                          foods.map((food) {
                            return FoodEntryTile(
                              food: food,
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => FoodDetailsScreen(
                                      foodItem: FoodItemModel.fromData(food),
                                      category: category,
                                      date: _selectedDate,
                                      isEditing: true,
                                    ),
                                  ),
                                );
                                loadNutritionData();
                                _refreshDashboard();
                              },
                              onEdit: () => _editPortion(category, food),
                              onDelete: () async {
                                final l10n = AppLocalizations.of(context)!;
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(l10n.delete),
                                    content: Text(food.name),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, false),
                                        child: Text(l10n.cancel),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx, true),
                                        style: TextButton.styleFrom(
                                          foregroundColor: Theme.of(context).colorScheme.error,
                                        ),
                                        child: Text(l10n.delete),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true) {
                                  await _repository.removeFoodFromMeal(
                                    category,
                                    food,
                                    date: _selectedDate,
                                  );
                                  loadNutritionData();
                                  _refreshDashboard();
                                }
                              },
                            );
                          }).toList(),
                    ),
                ],
              ),
            ),
          ),
    );
  }
}

/// Asks for a template's name, prefilled. Pops the trimmed name, or null on
/// cancel. A widget of its own so the controller outlives the close animation.
class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog({required this.title, required this.initialName});

  final String title;
  final String initialName;

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.templateName),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: (value) => (value == null || value.trim().isEmpty)
              ? l10n.pleaseEnterAName
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _submit, child: Text(l10n.saveTemplate)),
      ],
    );
  }
}
