import 'package:ForgeForm/core/workouts/workout_limits.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A planned set's optional target weight, in kg, as both plan editors ask
/// for it. Empty means no target. A value the API would refuse (0, or over
/// [WorkoutLimits.maxTargetWeight]) is said under the field as it is typed;
/// the editor asks [WorkoutLimits.parseTargetWeight] before it keeps one.
class TargetWeightField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  /// The plan wizard's dense row; the edit dialog uses the default height.
  final bool isDense;

  const TargetWeightField({
    super.key,
    required this.controller,
    this.onChanged,
    this.isDense = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final (_, ok) = WorkoutLimits.parseTargetWeight(value.text);
        return TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          // A weight, with a decimal point or comma: "82,5". Four digits
          // before it are enough to say "over 2000" out loud below.
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              RegExp(r'^\d{0,4}([.,]\d{0,2})?'),
            ),
          ],
          decoration: InputDecoration(
            labelText: l10n.targetWeightKg,
            hintText: l10n.targetWeightHint,
            errorMaxLines: 2,
            errorText:
                ok
                    ? null
                    : l10n.targetWeightOutOfRange(
                      WorkoutLimits.maxTargetWeight.round(),
                    ),
            border: const OutlineInputBorder(),
            isDense: isDense,
            contentPadding:
                isDense
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
                    : null,
          ),
          onChanged: onChanged,
        );
      },
    );
  }
}
