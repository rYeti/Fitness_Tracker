import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/forge_motion.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ForgeForm/core/nutrition/extended_nutrients.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';
import 'package:ForgeForm/core/nutrition/nutrient_defs.dart';
import '../../data/models/food_item_model.dart';
import '../../data/models/portion_option.dart';
import '../../data/repositories/nutrition_repository.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/status_badge.dart';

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

  /// The amount field's focus. An amount error waits until the field has
  /// been left once ([_amountTouched]): clearing the field to type a new
  /// number used to turn it red before the first digit, while the user was
  /// doing exactly what they meant to. The add button is disabled throughout,
  /// so waiting lets nothing invalid through.
  late final FocusNode _amountFocus;
  bool _amountTouched = false;

  /// Set from the first tap on the add button until the screen pops. The
  /// save is two awaited writes, and a second tap inside them used to run
  /// both again — two diary entries for one food.
  bool _saving = false;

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
    _amountFocus = FocusNode()
      ..addListener(() {
        if (!_amountFocus.hasFocus && !_amountTouched && mounted) {
          setState(() => _amountTouched = true);
        }
      });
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
      // The action bar is the body's last child rather than the Scaffold's
      // `bottomNavigationBar`: a bottom bar stays at the foot of the screen,
      // under the keyboard, while the body is resized to sit above it. The
      // add button belongs above the keyboard — typing an amount and adding
      // it is one motion.
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: ContentPane(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.foodItem.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      // The amount first, then what that amount contains: the
                      // other way round, the values the input drives scrolled
                      // away under the keyboard while it was being typed.
                      _buildPortionMarcroCalc(),
                      const SizedBox(height: 16),
                      _buildNutritionCard(),
                      if (widget.foodItem.extendedNutrients != null) ...[
                        const SizedBox(height: 16),
                        _buildExtendedNutrientsCard(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          _buildActionBar(),
        ],
      ),
    );
  }

  /// Card headings: Montserrat, the design's heading face. They were bare
  /// `TextStyle`s, which inherit the theme's body face (Exo 2).
  TextStyle? get _cardTitle =>
      Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 18);

  /// Nutrient values: Montserrat bold, the design's face for stat numbers,
  /// with tabular figures so the digits hold still while a value animates.
  static const _valueStyle = TextStyle(
    fontFamily: 'Montserrat',
    fontSize: 16,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  Widget _buildNutritionCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.nutritionInformation,
                    style: _cardTitle,
                  ),
                ),
                const SizedBox(width: 8),
                // The amount these values are for, now that the card sits
                // below the input rather than beside it.
                Text(
                  AppLocalizations.of(context)!.gramsShort(_actualGrams.round()),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // The labels are the bare names: the unit is already printed
            // beside every value, and `protein`/`carbs`/`fat` ("Protein (g)")
            // are the input-field labels, which said it a second time here.
            _buildNutrientRow(
              AppLocalizations.of(context)!.calories,
              _calculatedCalories,
              'kcal',
              Theme.of(context).colorScheme.primary,
              wholeNumber: true,
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.proteinLabel,
              _calculatedProtein,
              'g',
              // The fixed macro colours, as everywhere else. These were the
              // status tones, which are a different red, blue and green on
              // a light surface.
              ForgeColors.proteinColor,
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.carbsLabel,
              _calculatedCarbs,
              'g',
              ForgeColors.carbsColor,
            ),
            _buildNutrientRow(
              AppLocalizations.of(context)!.fatLabel,
              _calculatedFat,
              'g',
              ForgeColors.fatColor,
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
    Color color, {
    bool wholeNumber = false,
  }) {
    final locale = Localizations.localeOf(context).toString();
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
          // Takes what the value leaves, so a long label ("Kohlenhydrate")
          // at a large text size wraps instead of overflowing the card.
          Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
          const SizedBox(width: 8),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: numericValue),
            duration: ForgeMotion.of(context, ForgeMotion.emphasis),
            builder: (context, value, child) {
              // In the user's locale, so a German screen reads "2,5 g" like
              // the amount field it was typed into. Calories are always
              // whole; a gram value keeps one decimal only while it is under
              // 10, and drops it when it is zero ("0 g", not "0.0 g").
              final shown =
                  wholeNumber || value >= 10 ? value.roundToDouble() : value;
              return Text(
                '${NumberFormat('#,##0.#', locale).format(shown)} $unit',
                style: _valueStyle,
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
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _extendedNutrientsHeader(loc),
              const SizedBox(height: 12),
              Text(loc.premiumFeatureBody),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => openPaywall(context),
                  child: Text(loc.upgradeToPremium),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final locale = Localizations.localeOf(context).toString();
    Widget nutrientTile(String label, double? value, String unit) {
      if (value == null) return const SizedBox.shrink();
      final pattern = value >= 10 ? '#,##0.0' : '0.00';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
            const SizedBox(width: 8),
            Text(
              '${NumberFormat(pattern, locale).format(value)} $unit',
              style: _valueStyle.copyWith(fontSize: 14),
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
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _extendedNutrientsHeader(loc),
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

  /// The extended card's title and its Premium chip, locked or not. The chip
  /// was an amber fill under default-coloured 12px text — under 2:1 in both
  /// themes. [StatusBadge] carries the measured tint and foreground pair.
  Widget _extendedNutrientsHeader(AppLocalizations loc) {
    return Row(
      children: [
        Flexible(child: Text(loc.extendedNutrientsTitle, style: _cardTitle)),
        const SizedBox(width: 8),
        StatusBadge(
          tone: StatusTone.warn,
          label: loc.premiumBadge,
          compact: true,
        ),
      ],
    );
  }

  /// Shared by the amount field and the unit picker beside it. Left to their
  /// own defaults the two boxes differ in height (a `TextField` is not dense,
  /// a `DropdownButtonFormField` is), and on a narrow phone the difference is
  /// plain to see.
  static const _portionFieldPadding = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 16,
  );

  Widget _buildPortionMarcroCalc() {
    final loc = AppLocalizations.of(context)!;
    final hasPortions = _portionOptions.isNotEmpty;

    // Build dropdown items: always include "g" (null unit) first,
    // then each API serving size.
    final unitItems = <DropdownMenuItem<PortionOption?>>[
      DropdownMenuItem<PortionOption?>(
        value: null,
        child: Text(loc.gramsUnitOption, overflow: TextOverflow.ellipsis),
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

    // Shown under the whole row rather than as the field's `errorText`. The
    // field is two fifths of a phone's width, which cut both its label and
    // this message to "Die Menge …" — and the message's height pushed the
    // field up out of line with the picker beside it.
    final amountError = !_amountIsValid
        ? loc.foodAmountMinError
        : !_entryFits
        ? loc.foodEntryTooLarge
        : null;
    final showError = _amountTouched && amountError != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(loc.portionSize, style: _cardTitle),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // LEFT: quantity input — in grams or in servings, as the
                // picker beside it says, so its label names neither.
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _quantityController,
                    focusNode: _amountFocus,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    // Digits and a decimal separator: a phone's number pad
                    // also offers "-" and a space, which could only ever be
                    // refused after they were typed.
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: loc.foodAmountLabel,
                      contentPadding: _portionFieldPadding,
                      // Turns the border red; the words are below the row.
                      error: showError ? const SizedBox.shrink() : null,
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
                const SizedBox(width: 12),
                // RIGHT: unit dropdown (always visible; only serving sizes when available)
                Expanded(
                  flex: 3,
                  child: _isFetchingPortions
                      ? InputDecorator(
                          decoration: InputDecoration(
                            labelText: loc.unit,
                            contentPadding: _portionFieldPadding,
                          ),
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  loc.loading,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      : DropdownButtonFormField<PortionOption?>(
                          // ignore: deprecated_member_use
                          value: _selectedUnit,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: loc.unit,
                            contentPadding: _portionFieldPadding,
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
            if (showError) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  amountError,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ],
            // Show actual gram equivalent when in serving mode
            if (_selectedUnit != null) ...[
              const SizedBox(height: 8),
              Text(
                '= ${_actualGrams.round()} g',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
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

  /// The single primary action for this screen, pinned under the content.
  ///
  /// Which action that is depends entirely on where the user came from: a food
  /// opened while building a meal template belongs in the template, one opened
  /// from a meal belongs in the log. Both buttons used to be rendered always,
  /// with the wrong one disabled — a dead grey control that looks like a bug
  /// whenever the caller forgets to pass [isTemplate]. Rendering only the
  /// action that applies means a missing flag shows up as the wrong button
  /// rather than as two buttons neither of which the user can explain.
  ///
  /// Both take the theme's primary button. They used to be painted deep
  /// purple and status green, which made the same "save this food" step two
  /// different colours depending on the entry point, and neither of them the
  /// brand's. And the button names the meal it adds to, which a heading and a
  /// "Category: …" line at the foot of the scroll used to say instead.
  Widget _buildActionBar() {
    final loc = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      // Inside the bar, guarding only the bar: the system navigation strip
      // under it. The scroll view above keeps its own MediaQuery.
      child: SafeArea(
        top: false,
        child: ContentPane(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: widget.isTemplate
                  ? _buildAddToTemplateButton(loc)
                  : _buildAddToLogButton(loc),
            ),
          ),
        ),
      ),
    );
  }

  /// Hands the scaled food back to the template screen that pushed us. The
  /// template owns persistence — nothing is written to the food log here.
  Widget _buildAddToTemplateButton(AppLocalizations loc) {
    return FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
      onPressed: !_canAdd ? null : () {
        final grams = _actualGrams;
        final base =
            widget.foodItem.gramm > 0 ? widget.foodItem.gramm.toDouble() : 100.0;
        // Rescaled from `base`, exactly as `_addToLog` below does it — a
        // template item stores its micronutrients on the same basis as its
        // macros. See `docs/trainer-console-micronutrients.md`.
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
      child: Text(loc.addToTemplate),
    );
  }

  Widget _buildAddToLogButton(AppLocalizations loc) {
    final label = widget.isEditing
        ? loc.updatePortion
        : loc.addToLogMeal(_localizedMealLabel(widget.category, context));
    return FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
      ),
      onPressed: !_canAdd || _saving ? null : _addToLog,
      // The label stays while saving, so a screen reader still hears what
      // the button is; the spinner only adds to it.
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_saving) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }

  Future<void> _addToLog() async {
    // Checked before the first await: a second tap can land in the same
    // frame as the first, before the disabled button has been rebuilt.
    if (_saving) return;
    setState(() => _saving = true);
    final loc = AppLocalizations.of(context)!;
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
    try {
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
        if (newFood == null) throw StateError('food $newFoodId not found');
        await _repository.addFoodToMeal(
          widget.category,
          newFood,
          date: widget.date,
        );
      }
    } catch (_) {
      // Not `finally`: on success the screen pops with the flag still set,
      // and a failure has to say so rather than quietly re-enable the button.
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc.addFailed)),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${widget.foodItem.name} (${grams.round()}g) ${loc.addedSuccessfully}',
        ),
        backgroundColor: ForgeColors.statusOkFor(Theme.of(context).brightness),
      ),
    );
    Navigator.pop(context, true);
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }
}
