import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The four fields of one day's targets: calories, and protein, carbs and fat
/// in grams. Shared by the console's targets sheet and the user's own goals
/// sheet, so the two editors can't drift apart.
class DayTargetsFields {
  /// The ranges the API takes (`DayTargetsDto`), refused here out loud rather
  /// than sent to be refused there.
  static const minCalories = 500;
  static const maxCalories = 20000;
  static const maxGrams = 2000;

  final TextEditingController calories;
  final TextEditingController protein;
  final TextEditingController carbs;
  final TextEditingController fat;

  DayTargetsFields(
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

/// One day's [DayTargetsFields] under a title, with the macro-kcal line.
class DayTargetsGroup extends StatelessWidget {
  final String title;
  final DayTargetsFields fields;
  final bool enabled;

  const DayTargetsGroup({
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
          value < DayTargetsFields.minCalories ||
          value > DayTargetsFields.maxCalories) {
        return l10n.nutritionTargetsCaloriesError(
          format.decimal(DayTargetsFields.minCalories, digits: 0),
          format.decimal(DayTargetsFields.maxCalories, digits: 0),
        );
      }
      return null;
    }

    String? gramsError(String? text) {
      final trimmed = text?.trim() ?? '';
      if (trimmed.isEmpty) return null; // no target for this macro
      final value = int.tryParse(trimmed);
      if (value == null || value > DayTargetsFields.maxGrams) {
        return l10n.nutritionTargetsGramsError(
          format.decimal(DayTargetsFields.maxGrams, digits: 0),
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
/// away from the calorie target: nothing forces the numbers someone types to
/// agree, and whoever is held to them sees both.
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
