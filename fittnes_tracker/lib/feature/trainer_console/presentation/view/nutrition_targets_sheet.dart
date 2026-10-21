import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/nutrition_provider.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The editor for a client's nutrition targets: calories and protein, carbs
/// and fat in grams, and optionally a second set for rest days.
///
/// Saves the whole state in one write ([NutritionProvider.saveTargets]) and
/// closes only once the server has taken it; a failure keeps the sheet open
/// with what the trainer typed and says why. See
/// docs/trainer-nutrition-targets.md.
class NutritionTargetsSheet extends StatefulWidget {
  final String clientId;
  final String clientName;
  final NutritionTargets? current;

  const NutritionTargetsSheet({
    super.key,
    required this.clientId,
    required this.clientName,
    required this.current,
  });

  static Future<void> show(
    BuildContext context, {
    required String clientId,
    required String clientName,
    required NutritionTargets? current,
  }) {
    final provider = context.read<NutritionProvider>()..clearTargetsError();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder:
          (_) => ChangeNotifierProvider.value(
            value: provider,
            child: NutritionTargetsSheet(
              clientId: clientId,
              clientName: clientName,
              current: current,
            ),
          ),
    );
  }

  /// The ranges the API takes (`DayTargetsDto`), refused here out loud rather
  /// than sent to be refused there.
  static const minCalories = 500;
  static const maxCalories = 20000;
  static const maxGrams = 2000;

  @override
  State<NutritionTargetsSheet> createState() => _NutritionTargetsSheetState();
}

class _NutritionTargetsSheetState extends State<NutritionTargetsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _DayFields _training;
  late final _DayFields _rest;
  late bool _separateRestDay;
  bool _initialised = false;

  /// Built here rather than in `initState`: the fields' text goes through
  /// `DisplayFormat`, which reads the locale, and a State can't depend on an
  /// inherited widget before `initState` has returned.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final format = DisplayFormat.of(context);
    final current = widget.current;
    _training = _DayFields(
      current?.trainingDay,
      format: format,
      onChanged: _rebuild,
    );
    // A rest day starts from the training day's numbers when there is none
    // yet: switching it on is usually "the same, with fewer carbs".
    _rest = _DayFields(
      current?.restDay ?? current?.trainingDay,
      format: format,
      onChanged: _rebuild,
    );
    _separateRestDay = current?.restDay != null;
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _training.dispose();
    _rest.dispose();
    super.dispose();
  }

  Future<void> _save(NutritionProvider nutrition) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final targets = NutritionTargets(
      trainingDay: _training.value()!,
      restDay: _separateRestDay ? _rest.value() : null,
    );
    final saved = await nutrition.saveTargets(widget.clientId, targets);
    if (saved && mounted) Navigator.of(context).pop();
  }

  Future<void> _clear(NutritionProvider nutrition) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(l10n.nutritionTargetsClearTitle),
            content: Text(l10n.nutritionTargetsClearBody(widget.clientName)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ForgeColors.statusBad,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.nutritionTargetsClear),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    final cleared = await nutrition.saveTargets(widget.clientId, null);
    if (cleared && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final nutrition = context.watch<NutritionProvider>();
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final saving = nutrition.savingTargets;
    final error = nutrition.targetsError;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 8,
        // Above the keyboard and the system bar both.
        bottom:
            24 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.nutritionTargetsSheetTitle(widget.clientName),
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.nutritionTargetsSheetBody,
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 13,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.nutritionTargetsSeparateRestDay),
                subtitle: Text(l10n.nutritionTargetsSeparateRestDayHint),
                value: _separateRestDay,
                onChanged:
                    saving
                        ? null
                        : (on) => setState(() => _separateRestDay = on),
              ),
              const SizedBox(height: 8),
              _DayGroup(
                title:
                    _separateRestDay
                        ? l10n.trainingDay
                        : l10n.nutritionTargetsEveryDay,
                fields: _training,
                enabled: !saving,
              ),
              if (_separateRestDay) ...[
                const SizedBox(height: 16),
                _DayGroup(title: l10n.restDay, fields: _rest, enabled: !saving),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                _InlineError(message: error.localizedMessage(l10n)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: saving ? null : () => _save(nutrition),
                child:
                    saving
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : Text(l10n.save),
              ),
              if (widget.current != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: saving ? null : () => _clear(nutrition),
                  style: TextButton.styleFrom(
                    foregroundColor: ForgeColors.statusBad,
                  ),
                  child: Text(l10n.nutritionTargetsClear),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The four fields of one day's targets.
class _DayFields {
  final TextEditingController calories;
  final TextEditingController protein;
  final TextEditingController carbs;
  final TextEditingController fat;

  _DayFields(
    DayTargets? day, {
    required DisplayFormat format,
    required VoidCallback onChanged,
  }) : calories = TextEditingController(text: _text(format, day?.calories)),
       protein = TextEditingController(text: _text(format, day?.proteinG)),
       carbs = TextEditingController(text: _text(format, day?.carbsG)),
       fat = TextEditingController(text: _text(format, day?.fatG)) {
    for (final c in [calories, protein, carbs, fat]) {
      c.addListener(onChanged);
    }
  }

  /// A stored number as it goes into a field: plain digits, since the fields
  /// take digits only and are parsed back as they stand.
  static String _text(DisplayFormat format, int? value) =>
      value == null ? '' : format.field(value);

  static int? _whole(TextEditingController c) => int.tryParse(c.text.trim());

  /// The day's targets, or null while the calories aren't a number.
  DayTargets? value() {
    final kcal = _whole(calories);
    if (kcal == null) return null;
    return DayTargets(
      calories: kcal,
      proteinG: _whole(protein),
      carbsG: _whole(carbs),
      fatG: _whole(fat),
    );
  }

  void dispose() {
    for (final c in [calories, protein, carbs, fat]) {
      c.dispose();
    }
  }
}

class _DayGroup extends StatelessWidget {
  final String title;
  final _DayFields fields;
  final bool enabled;

  const _DayGroup({
    required this.title,
    required this.fields,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final day = fields.value();
    final macroKcal = day?.macroCalories;

    String? caloriesError(String? text) {
      final value = int.tryParse(text?.trim() ?? '');
      if (value == null ||
          value < NutritionTargetsSheet.minCalories ||
          value > NutritionTargetsSheet.maxCalories) {
        return l10n.nutritionTargetsCaloriesError(
          format.decimal(NutritionTargetsSheet.minCalories, digits: 0),
          format.decimal(NutritionTargetsSheet.maxCalories, digits: 0),
        );
      }
      return null;
    }

    String? gramsError(String? text) {
      final trimmed = text?.trim() ?? '';
      if (trimmed.isEmpty) return null; // no target for this macro
      final value = int.tryParse(trimmed);
      if (value == null || value > NutritionTargetsSheet.maxGrams) {
        return l10n.nutritionTargetsGramsError(
          format.decimal(NutritionTargetsSheet.maxGrams, digits: 0),
        );
      }
      return null;
    }

    Widget field(
      TextEditingController controller,
      String label,
      String? Function(String?) validator, {
      String? suffix,
    }) => TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        border: const OutlineInputBorder(),
      ),
    );

    // An error under a narrow field goes under the whole row
    // (docs/food-details-ui.md), so the macros take a row each on a phone.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'Montserrat',
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        field(fields.calories, l10n.calories, caloriesError, suffix: l10n.kcal),
        const SizedBox(height: 12),
        field(
          fields.protein,
          l10n.proteinLabel,
          gramsError,
          suffix: l10n.unitG,
        ),
        const SizedBox(height: 12),
        field(fields.carbs, l10n.carbsLabel, gramsError, suffix: l10n.unitG),
        const SizedBox(height: 12),
        field(fields.fat, l10n.fatLabel, gramsError, suffix: l10n.unitG),
        if (macroKcal != null && day != null) ...[
          const SizedBox(height: 8),
          _MacroSum(macroKcal: macroKcal, calories: day.calories),
        ],
      ],
    );
  }
}

/// "Macros add up to 2,540 kcal", with a warning when that is more than 10%
/// away from the calorie target: nothing forces the two numbers a trainer
/// types to agree, and the client sees both.
class _MacroSum extends StatelessWidget {
  final int macroKcal;
  final int calories;

  const _MacroSum({required this.macroKcal, required this.calories});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final off = calories > 0 && (macroKcal - calories).abs() > calories * 0.1;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l10n.nutritionTargetsMacroSum(format.kcal(macroKcal)),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (off)
          StatusBadge(
            tone: StatusTone.warn,
            label: l10n.nutritionTargetsMacroSumOff,
          ),
      ],
    );
  }
}

class _InlineError extends StatelessWidget {
  final String message;

  const _InlineError({required this.message});

  @override
  Widget build(BuildContext context) {
    final color = StatusBadge.foregroundOf(
      StatusTone.bad,
      Theme.of(context).brightness,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontFamily: 'Exo 2', fontSize: 13, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
