import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/forge_motion.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';
import 'package:ForgeForm/core/nutrition/nutrient_defs.dart';
import '../../data/models/food_item_model.dart';
import '../../data/models/portion_option.dart';
import '../../data/repositories/nutrition_repository.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';

class FoodDetailsScreen extends StatefulWidget {
  final FoodItemModel foodItem;
  final String category;
  final bool isTemplate;
  final bool isEditing;
  final List<PortionOption> portionOptions;
  final DateTime? date;

  const FoodDetailsScreen({
    super.key,
    required this.foodItem,
    required this.category,
    this.isTemplate = false,
    this.isEditing = false,
    this.portionOptions = const [],
    this.date,
  });

  @override
  State<FoodDetailsScreen> createState() => _FoodDetailsScreenState();
}

class _FoodDetailsScreenState extends State<FoodDetailsScreen> {
  late final AppDatabase db;
  late final NutritionRepository _repository;
  late final TextEditingController _quantityController;

  /// What the user typed — either grams (when _selectedUnit==null) or a
  /// portion count (when a serving size is selected).
  double _portionInput = 1.0;

  /// null  → "g" mode: _portionInput is direct grams
  /// non-null → serving mode: actual grams = _portionInput * _selectedUnit!.grams
  PortionOption? _selectedUnit;

  /// Portion options — starts from widget.portionOptions; may be extended
  /// asynchronously when editing an API food (fetched from OpenFoodFacts).
  late List<PortionOption> _portionOptions;
  bool _isFetchingPortions = false;

  /// Actual grams used for nutrition calculation.
  double get _actualGrams =>
      _selectedUnit == null ? _portionInput : _portionInput * _selectedUnit!.grams;

  /// The API refuses a food under 1 g on every push for ever, which held the
  /// whole sync back (`docs/mobile-data-usage.md`). Judged on what is saved —
  /// `grams.round()` — so 0.4 g is as refused as 0.
  bool get _amountIsValid => _actualGrams.round() >= FoodItemLimits.minGramm;

  /// Whether one diary entry can hold this much. Saving more anyway would
  /// have the server keep a different number from the diary, with nothing on
  /// screen to say so.
  bool get _entryFits => FoodItemLimits.fitsOneEntry(
    gramm: _actualGrams.round(),
    calories: _calculatedCalories.round(),
    protein: _calculatedProtein.round(),
    carbs: _calculatedCarbs.round(),
    fat: _calculatedFat.round(),
  );

  bool get _canAdd => _amountIsValid && _entryFits;

  // Calculated nutrition values
  double _calculatedCalories = 0;
  double _calculatedProtein = 0;
  double _calculatedCarbs = 0;
  double _calculatedFat = 0;

  ExtendedNutrients? _scaledNutrients;

  @override
  void initState() {
    super.initState();
    db = Provider.of<AppDatabase>(context, listen: false);
    _repository = NutritionRepository(db);

    _portionOptions = List.of(widget.portionOptions);

    if (_portionOptions.isNotEmpty) {
      // Default to the first serving size, quantity = 1 serving
      _selectedUnit = _portionOptions.first;
      _portionInput = 1.0;
    } else {
      // Grams mode — pre-fill with the item's stored gram value
      _selectedUnit = null;
      _portionInput = widget.foodItem.gramm > 0 ? widget.foodItem.gramm.toDouble() : 100.0;
    }

    // When editing an API food with no locally cached portion options,
    // fetch them from OpenFoodFacts so the user can pick servings again.
    if (widget.isEditing &&
        widget.foodItem.openFoodFactsId != null &&
        _portionOptions.isEmpty) {
      _fetchPortionOptions();
    }

    _quantityController = TextEditingController(text: _portionInput.toStringAsFixed(
      _portionInput == _portionInput.roundToDouble() ? 0 : 1,
    ));
    _calculateNutrition();
  }

  Future<void> _fetchPortionOptions() async {
    setState(() => _isFetchingPortions = true);
    try {
      final product = await _repository.fetchProductById(
        widget.foodItem.openFoodFactsId!,
      );
      if (!mounted) return;
      final options = product != null ? PortionOption.fromProductData(product) : <PortionOption>[];
      setState(() {
        _isFetchingPortions = false;
        if (options.isNotEmpty) {
          _portionOptions = options;
          final match = options.where((o) => o.grams == widget.foodItem.gramm).firstOrNull;
          if (match != null) {
            _selectedUnit = match;
            _portionInput = 1.0;
            _quantityController.text = '1';
          }
        }
      });
      if (options.isNotEmpty) _calculateNutrition();
    } catch (_) {
      if (mounted) setState(() => _isFetchingPortions = false);
    }
  }

  void _calculateNutrition() {
    final base = widget.foodItem.gramm > 0 ? widget.foodItem.gramm.toDouble() : 100.0;
    final grams = _actualGrams;
    setState(() {
      _calculatedCalories = widget.foodItem.calories * (grams / base);
      _calculatedProtein = widget.foodItem.protein * (grams / base);
      _calculatedCarbs = widget.foodItem.carbs * (grams / base);
      _calculatedFat = widget.foodItem.fat * (grams / base);
      _scaledNutrients = widget.foodItem.extendedNutrients?.rescale(
        fromGrams: base,
        toGrams: grams,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ForgeAppBar(
        title: AppLocalizations.of(context)!.foodDetails,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Food Name
              Text(
                widget.foodItem.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // Original Nutrition Card
              _buildNutritionCard(),
              const SizedBox(height: 16),

              // Portion Size and Calculated Values Card
              _buildPortionMarcroCalc(),
              const SizedBox(height: 16),

              // Extended nutrients (premium)
              if (widget.foodItem.extendedNutrients != null)
                _buildExtendedNutrientsCard(),
              if (widget.foodItem.extendedNutrients != null)
                const SizedBox(height: 16),

              // Add to Meal Section
              _buildAddToMealSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNutritionCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.nutritionInformation,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _buildNutrientRow(
              AppLocalizations.of(context)!.calories,
              _calculatedCalories,
              'kcal',
              ForgeColors.statusWarnFor(Theme.of(context).brightness),
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.protein,
              _calculatedProtein,
              'g',
              ForgeColors.statusBadFor(Theme.of(context).brightness),
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.carbs,
              _calculatedCarbs,
              'g',
              ForgeColors.statusInfoFor(Theme.of(context).brightness),
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.fat,
              _calculatedFat,
              'g',
              ForgeColors.statusOkFor(Theme.of(context).brightness),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNutrientRow(
    String label,
    double numericValue,
    String unit,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 16)),
          const Spacer(),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: numericValue),
            duration: ForgeMotion.of(context, ForgeMotion.emphasis),
            builder: (context, value, child) {
              final formatted =
                  value >= 10
                      ? value.toStringAsFixed(0)
                      : value.toStringAsFixed(1);
              return Text(
                '$formatted $unit',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildExtendedNutrientsCard() {
    final loc = AppLocalizations.of(context)!;
    final nutrients = _scaledNutrients ?? widget.foodItem.extendedNutrients!;
    final isPremium = context.read<AccessProvider>().hasPremiumAccess;

    if (!isPremium) {
      return Card(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(loc.extendedNutrientsTitle,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: ForgeColors.statusWarnFor(Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(loc.premiumBadge,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(loc.premiumFeatureBody),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: ForgeColors.statusWarnFor(Theme.of(context).brightness)),
                  onPressed: () {},
                  child: Text(loc.upgradeToPremium,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget nutrientTile(String label, double? value, String unit) {
      if (value == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 14)),
            const Spacer(),
            Text(
              '${value >= 10 ? value.toStringAsFixed(1) : value.toStringAsFixed(2)} $unit',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    Widget sectionHeader(String title) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(title,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary)),
        );

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(loc.extendedNutrientsTitle,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: ForgeColors.statusWarnFor(Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(loc.premiumBadge,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            // One pass over the shared nutrient table, grouped in its
            // declared order (Carbohydrate, Fat, Mineral, Vitamin) — the
            // same table the Trainer Console reads, so a unit or a group
            // can never drift between the two surfaces. Previously each
            // row hardcoded its own unit string, which is how sodium ended
            // up correctly labelled 'g' while calcium/iron/magnesium/
            // potassium/vitamin C were labelled mg/µg without the gram
            // value ever being converted — see
            // `docs/trainer-console-micronutrients.md`.
            for (final group in NutrientGroup.values) ...[
              sectionHeader(group.label(loc)),
              for (final def in nutrientDefs.where((d) => d.group == group))
                nutrientTile(
                  def.label(loc),
                  def.displayValue(nutrients),
                  def.displayUnit(loc),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPortionMarcroCalc() {
    final hasPortions = _portionOptions.isNotEmpty;

    // Build dropdown items: always include "g" (null unit) first,
    // then each API serving size.
    final unitItems = <DropdownMenuItem<PortionOption?>>[
      DropdownMenuItem<PortionOption?>(
        value: null,
        // Not quantityInGrams: that is the amount field's label beside it,
        // and it did not fit the dropdown on a phone.
        child: Text(AppLocalizations.of(context)!.portionUnitGrams),
      ),
      if (hasPortions)
        ..._portionOptions.map(
          (p) {
            // Avoid "30g (30g)" — only append gram info when not already in label
            final alreadyHasGrams = RegExp(r'\d+\s*g', caseSensitive: false).hasMatch(p.label);
            final displayLabel = alreadyHasGrams ? p.label : '${p.label} (${p.grams}g)';
            return DropdownMenuItem<PortionOption?>(
              value: p,
              child: Text(displayLabel, overflow: TextOverflow.ellipsis),
            );
          },
        ),
    ];

    // Label for the left input: "Amount" in serving mode, "g" in grams mode
    final inputLabel = _selectedUnit == null
        ? AppLocalizations.of(context)!.quantityInGrams
        : AppLocalizations.of(context)!.portionLabel;

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.portionSize,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // LEFT: quantity input
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _quantityController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: inputLabel,
                      border: const OutlineInputBorder(),
                      errorText:
                          !_amountIsValid
                              ? AppLocalizations.of(context)!.foodAmountMinError
                              : !_entryFits
                              ? AppLocalizations.of(context)!.foodEntryTooLarge
                              : null,
                    ),
                    onChanged: (value) {
                      // A decimal comma is a decimal point: stripping it, as
                      // this used to, read "1,5" as 15. Nothing readable is
                      // no amount, which the field then says.
                      setState(() {
                        _portionInput = FoodItemLimits.parseAmount(value) ?? 0;
                      });
                      _calculateNutrition();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                // RIGHT: unit dropdown (always visible; only serving sizes when available)
                Expanded(
                  flex: 3,
                  child: _isFetchingPortions
                      ? InputDecorator(
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          ),
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)!.loading,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        )
                      : DropdownButtonFormField<PortionOption?>(
                          // ignore: deprecated_member_use
                          value: _selectedUnit,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          ),
                          items: unitItems,
                          onChanged: (unit) {
                      final currentGrams = _actualGrams;
                      setState(() {
                        _selectedUnit = unit;
                        if (unit == null) {
                          // Switching to gram mode — pre-fill with current actual grams
                          _portionInput = currentGrams.roundToDouble();
                          _quantityController.text = currentGrams.round().toString();
                        } else {
                          // Switching to portion mode — reset to 1 serving
                          _portionInput = 1.0;
                          _quantityController.text = '1';
                        }
                      });
                      _calculateNutrition();
                    },
                  ),
                ),
              ],
            ),
            // Show actual gram equivalent when in serving mode
            if (_selectedUnit != null) ...[
              const SizedBox(height: 8),
              Text(
                '= ${_actualGrams.round()} g',
                style: TextStyle(color: Theme.of(context).colorScheme.secondary),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // Map stored category keys to AppLocalizations getters so we can present
  // translated labels without changing storage or DB values.
  final Map<String, String Function(AppLocalizations)> _mealLabelGetters = {
    'Breakfast': (loc) => loc.mealBreakfast,
    'Lunch': (loc) => loc.mealLunch,
    'Dinner': (loc) => loc.mealDinner,
    'Snacks': (loc) => loc.mealSnacks,
  };

  String _localizedMealLabel(String category, BuildContext ctx) {
    final loc = AppLocalizations.of(ctx)!;
    final getter = _mealLabelGetters[category];
    return getter?.call(loc) ?? category;
  }

  /// The single primary action for this screen.
  ///
  /// Which action that is depends entirely on where the user came from: a food
  /// opened while building a meal template belongs in the template, one opened
  /// from a meal belongs in the log. Both buttons used to be rendered always,
  /// with the wrong one disabled — a dead grey control that looks like a bug
  /// whenever the caller forgets to pass [isTemplate]. Rendering only the
  /// action that applies means a missing flag shows up as the wrong button
  /// rather than as two buttons neither of which the user can explain.
  Widget _buildAddToMealSection() {
    final loc = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.isTemplate ? loc.addToMealTemplate : loc.addToTodayLog,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        // Show the selected category
        Text(
          '${loc.mealCategory}: ${_localizedMealLabel(widget.category, context)}',
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        if (widget.isTemplate)
          _buildAddToTemplateButton(loc)
        else
          _buildAddToLogButton(loc),
      ],
    );
  }

  /// Hands the scaled food back to the template screen that pushed us. The
  /// template owns persistence — nothing is written to the food log here.
  Widget _buildAddToTemplateButton(AppLocalizations loc) {
    return FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      onPressed: !_canAdd ? null : () {
        final grams = _actualGrams;
        final base =
            widget.foodItem.gramm > 0 ? widget.foodItem.gramm.toDouble() : 100.0;
        // Rescaled from `base`, exactly as `_buildAddToLogButton` below does
        // it — a template item stores its micronutrients on the same basis as
        // its macros. See `docs/trainer-console-micronutrients.md`.
        final updatedFoodItem = FoodItemModel(
          id: widget.foodItem.id,
          name: widget.foodItem.name,
          calories: (widget.foodItem.calories * grams / base).round(),
          protein: (widget.foodItem.protein * grams / base).round(),
          carbs: (widget.foodItem.carbs * grams / base).round(),
          fat: (widget.foodItem.fat * grams / base).round(),
          gramm: grams.round(),
          extendedNutrients: widget.foodItem.extendedNutrients?.rescale(
            fromGrams: base,
            toGrams: grams,
          ),
          openFoodFactsId: widget.foodItem.openFoodFactsId,
        );
        Navigator.pop(context, updatedFoodItem);
      },
      child: Text(loc.addToTemplate, style: const TextStyle(fontSize: 16)),
    );
  }

  Widget _buildAddToLogButton(AppLocalizations loc) {
    return FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        backgroundColor: ForgeColors.statusOkFor(Theme.of(context).brightness),
      ),
      onPressed: !_canAdd ? null : () async {
        final grams = _actualGrams;
        final base =
            widget.foodItem.gramm > 0 ? widget.foodItem.gramm.toDouble() : 100.0;
        // The stored micronutrient blob represents `base` grams of this food
        // (the same basis the macros above are scaled from) — never
        // per-100g unconditionally. Rescaling from `base` rather than a
        // hardcoded 100 is what keeps this in step with the macro maths
        // above for a food whose own serving isn't 100g (a re-added local
        // food). See `docs/trainer-console-micronutrients.md`.
        final rescaledNutrients = widget.foodItem.extendedNutrients?.rescale(
          fromGrams: base,
          toGrams: grams,
        );
        if (widget.isEditing) {
          await db.foodItemDao.updateFoodItem(
            widget.foodItem.id!,
            calories: (widget.foodItem.calories * grams / base).round(),
            protein: (widget.foodItem.protein * grams / base).round(),
            carbs: (widget.foodItem.carbs * grams / base).round(),
            fat: (widget.foodItem.fat * grams / base).round(),
            gramm: grams.round(),
            extendedNutrientsJson: Value(rescaledNutrients?.toJsonString()),
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${widget.foodItem.name} (${grams.round()}g) ${loc.addedSuccessfully}',
              ),
              backgroundColor:
                  ForgeColors.statusOkFor(Theme.of(context).brightness),
            ),
          );
          Navigator.pop(context, true);
        } else {
          final newFoodId = await db.foodItemDao.insertFoodItem(
            FoodItemCompanion.insert(
              name: widget.foodItem.name,
              calories: (widget.foodItem.calories * grams / base).round(),
              protein: (widget.foodItem.protein * grams / base).round(),
              carbs: (widget.foodItem.carbs * grams / base).round(),
              fat: (widget.foodItem.fat * grams / base).round(),
              gramm: Value(grams.round()),
              extendedNutrientsJson: Value(rescaledNutrients?.toJsonString()),
              openFoodFactsId: Value(widget.foodItem.openFoodFactsId),
            ),
          );
          final newFood = await db.foodItemDao.getFoodItemById(newFoodId);
          if (!mounted) return;
          if (newFood != null) {
            await _repository.addFoodToMeal(
              widget.category,
              newFood,
              date: widget.date,
            );
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${widget.foodItem.name} (${grams.round()}g) ${loc.addedSuccessfully}',
                ),
                backgroundColor:
                    ForgeColors.statusOkFor(Theme.of(context).brightness),
              ),
            );
            Navigator.pop(context, true);
          }
        }
      },
      child: Text(
        widget.isEditing ? loc.updatePortion : loc.addToLog,
        style: const TextStyle(fontSize: 16),
      ),
    );
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }
}
