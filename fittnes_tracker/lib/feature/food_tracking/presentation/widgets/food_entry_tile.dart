import 'package:flutter/material.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// One logged food on the Food tab: its name, its macro line, and edit and
/// delete buttons named after it.
///
/// Its own widget so the tap-target test mounts this row, not a copy of it.
/// The copy the test used to build passed while the screen's row was 40px.
class FoodEntryTile extends StatelessWidget {
  const FoodEntryTile({
    super.key,
    required this.food,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final FoodItemData food;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      dense: true,
      // A dense tile caps its trailing slot at 48px plus its density, and the
      // platform default is compact (-8) on web and desktop: the buttons were
      // squeezed to 40. Standard density gives them the 44 the theme asks
      // for. Set here, on the one row that needs it, not for every list in
      // the app. docs/trainee-screens-audit-2026-10.md, "After the review".
      visualDensity: VisualDensity.standard,
      contentPadding: EdgeInsets.zero,
      title: Text(food.name),
      subtitle: Text(
        DisplayFormat.of(context).macroLine(
          calories: food.calories,
          protein: food.protein,
          carbs: food.carbs,
          fat: food.fat,
        ),
      ),
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.edit, size: 18),
            // Naming the food matters more here than anywhere else on the
            // screen: a row of bare "Edit"/"Delete" buttons gives a
            // screen-reader user no way to tell which entry they are about
            // to change.
            tooltip: l10n.editFoodEntry(food.name),
            onPressed: onEdit,
          ),
          // Destructive and non-destructive actions were adjacent with no
          // gap, so a mis-tap landed on delete.
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.deleteFoodEntry(food.name),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
