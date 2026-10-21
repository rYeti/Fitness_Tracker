import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/nutrition/food_item_limits.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../data/models/meal_template.dart';

/// Asks how many grams of [food], and answers with an amount one diary entry
/// can hold — or null if the user cancelled.
///
/// The diary's edit-portion and the recent list's quick-add used to be two
/// copies of this sheet, each accepting any whole number above 0. An amount
/// too large for one entry was saved as typed and then sent to the server as
/// something else, with nothing on screen to say so
/// (`docs/mobile-data-usage.md`). One sheet, so both refuse the same way.
Future<int?> showPortionSheet(
  BuildContext context, {
  required FoodItemData food,
  required String title,
  String? subtitle,
  String? confirmLabel,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  builder: (_) => PortionSheet(
    food: food,
    title: title,
    subtitle: subtitle,
    confirmLabel: confirmLabel,
  ),
);

/// [showPortionSheet] for a meal template's item, so a mistyped amount is
/// changed in place rather than removed and searched for again. The item
/// stands in as a food only for the sheet's limits; nothing is stored.
Future<int?> showTemplateItemPortionSheet(
  BuildContext context, {
  required MealTemplateItem item,
  required String title,
}) => showPortionSheet(
  context,
  title: title,
  subtitle: item.foodName,
  food: FoodItemData(
    id: 0,
    name: item.foodName,
    calories: item.calories.round(),
    protein: item.protein.round(),
    carbs: item.carbs.round(),
    fat: item.fat.round(),
    gramm: item.quantity.round(),
    hiddenFromRecent: false,
    syncStatus: 0,
    localRev: 0,
  ),
);

class PortionSheet extends StatefulWidget {
  const PortionSheet({
    super.key,
    required this.food,
    required this.title,
    this.subtitle,
    this.confirmLabel,
  });

  final FoodItemData food;
  final String title;
  final String? subtitle;

  /// What the confirm button says. Null is "Update", for editing a logged
  /// portion. The recent list's quick-add logs a new entry, and said
  /// "Update" too.
  final String? confirmLabel;

  @override
  State<PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<PortionSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: '$_base',
  );

  /// How much of the food its values describe — 0 means "per 100 g", as
  /// every screen reads a food.
  int get _base => widget.food.gramm > 0 ? widget.food.gramm : 100;

  int? get _gramm => FoodItemLimits.parseAmount(_controller.text)?.round();

  String? _error(AppLocalizations l10n) {
    final gramm = _gramm;
    if (gramm == null || gramm < FoodItemLimits.minGramm) {
      return l10n.foodAmountMinError;
    }
    final ratio = gramm / _base;
    final food = widget.food;
    final fits = FoodItemLimits.fitsOneEntry(
      gramm: gramm,
      calories: (food.calories * ratio).round(),
      protein: (food.protein * ratio).round(),
      carbs: (food.carbs * ratio).round(),
      fat: (food.fat * ratio).round(),
    );
    return fits ? null : l10n.foodEntryTooLarge;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final error = _error(l10n);
    return Padding(
      padding: EdgeInsets.only(
        // Above the keyboard and the system bar both.
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
        left: 16,
        right: 16,
        top: 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          if (widget.subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              widget.subtitle!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.portionGrams,
              border: const OutlineInputBorder(),
              errorText: error,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed:
                    error == null
                        ? () => Navigator.pop(context, _gramm)
                        : null,
                child: Text(widget.confirmLabel ?? l10n.updatePortion),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
