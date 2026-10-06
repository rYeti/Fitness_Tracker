// lib/feature/presentation/view/food_tracking_screen.dart
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/nutrition/nutrient_pins_api.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/widgets/tracked_nutrients_card.dart';
import 'package:ForgeForm/feature/dashboard/view/dashboard_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/meal_category_label.dart';
import 'package:ForgeForm/feature/progress_dashboard_view.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../data/models/food_item_model.dart';
import '../../data/repositories/nutrition_repository.dart';
import 'food_add_screen.dart';
import 'food_detail_view.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import '../widgets/portion_sheet.dart';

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
  DateTime _selectedDate = DateTime.now();

  /// Not day-specific — a coach's pin selection applies to every day, so this
  /// is fetched once rather than re-fetched on every date change.
  List<String> _pinnedNutrients = const [];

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
    try {
      final pins = await NutrientPinsApi().fetchMyPins();
      if (mounted) setState(() => _pinnedNutrients = pins);
    } catch (_) {
      // Leave the card unrendered (empty pin list) rather than surfacing a
      // second error state on a screen whose main job is the food log.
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

      for (final category in mealCategories) {
        mealFoods[category] = await _repository.getFoodItemsForCategory(
          category,
          date: _selectedDate,
        );
      }

      if (mounted) {
        setState(() {
          _mealFoods = mealFoods;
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
        onRefresh: loadNutritionData,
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
    return TrackedNutrientsCard(
      locked: !access.hasPremiumAccess,
      pinnedKeys: _pinnedNutrients,
      nutrients: _dayMicronutrients,
      dayScope: true,
      subtitle: l10n.trackedNutrientsSubtitleTrainee,
      onTogglePin: canSelfPick ? _toggleMyPin : null,
    );
  }

  Future<void> _toggleMyPin(String key) async {
    final before = _pinnedNutrients;
    final after = before.contains(key)
        ? before.where((k) => k != key).toList()
        : [...before, key];

    setState(() => _pinnedNutrients = after);

    try {
      await NutrientPinsApi().setMyPins(after);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pinnedNutrients = before);
      // The server's 403 body already names the exact reason (has an active
      // trainer, or isn't entitled) in copy meant for this screen — show it
      // rather than a generic failure, so the revert isn't silent.
      final serverMessage = e is DioException && e.response?.data is Map
          ? (e.response!.data as Map)['message'] as String?
          : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            serverMessage ??
                AppLocalizations.of(context)!.failedToSaveTrackedNutrients(e),
          ),
        ),
      );
    }
  }

  Widget _buildDailySummary() {
    final locale = Localizations.localeOf(context).toString();
    // "Samstag, 3. Oktober", not "Samstag, Oktober 3", which a fixed
    // 'EEEE, MMMM d' pattern printed in every language.
    final dateFormat = DisplayFormat.of(context).weekdayDayMonth;
    final calorieGoal = Provider.of<UserGoalsProvider>(context).calorieGoal;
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
                  shareOf(totalProtein * 4),
                ),
                _buildNutrientSummary(
                  loc.carbsLabel,
                  loc.gramsShort(totalCarbs),
                  Icons.grain,
                  ForgeColors.carbsColor,
                  shareOf(totalCarbs * 4),
                ),
                _buildNutrientSummary(
                  loc.fatLabel,
                  loc.gramsShort(totalFat),
                  Icons.water_drop_outlined,
                  ForgeColors.fatColor,
                  shareOf(totalFat * 9),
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
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(food.name),
                              subtitle: Builder(builder: (ctx) {
                                return Text(
                                  DisplayFormat.of(ctx).macroLine(
                                    calories: food.calories,
                                    protein: food.protein,
                                    carbs: food.carbs,
                                    fat: food.fat,
                                  ),
                                );
                              }),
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
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit, size: 18),
                                    // Naming the food matters more here than
                                    // anywhere else on the screen: a row of
                                    // bare "Edit"/"Delete" buttons gives a
                                    // screen-reader user no way to tell which
                                    // meal entry they are about to change.
                                    tooltip: AppLocalizations.of(
                                      context,
                                    )!.editFoodEntry(food.name),
                                    // Sizing comes from iconButtonTheme, and
                                    // the room for it from listTileTheme: a
                                    // dense tile caps its trailing slot at
                                    // 48px less the density, which was 40 on
                                    // web. docs/test-phone-findings-2026-10.md §4.
                                    onPressed: () => _editPortion(category, food),
                                  ),
                                  // Destructive and non-destructive actions
                                  // were adjacent with no gap, so a mis-tap
                                  // landed on delete.
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: AppLocalizations.of(
                                      context,
                                    )!.deleteFoodEntry(food.name),
                                    onPressed: () async {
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
                                  ),
                                ],
                              ),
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
