import 'package:flutter/material.dart';

import 'package:ForgeForm/l10n/app_localizations.dart';

/// A Cycle's days in order, as the create flow and the plan screen's cycle editor show
/// them: drag to reorder, delete a day, tap a workout to open it
/// (`docs/trainer-plan-schedules.md` §15). [slots] holds workout names, rest days as
/// "Rest Day", the trainee app's own format.
class CycleDayList extends StatelessWidget {
  final List<String> slots;
  final int Function(String name) exerciseCountOf;
  final int? Function(String name)? colorOf;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<int> onRemove;
  final ValueChanged<String>? onOpenWorkout;
  final void Function(String name, int color)? onColorChanged;

  /// Room below the last day; the create flow's leaves its floating button clear.
  final EdgeInsets padding;

  const CycleDayList({
    super.key,
    required this.slots,
    required this.exerciseCountOf,
    this.colorOf,
    required this.onReorder,
    required this.onRemove,
    this.onOpenWorkout,
    this.onColorChanged,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 88),
  });

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: slots.length,
      // Its newIndex is already the index after the item is taken out.
      onReorderItem: onReorder,
      itemBuilder: (context, index) {
        final entry = slots[index];
        final isRestDay = entry == 'Rest Day';
        return WorkoutDayCard(
          key: ValueKey('$entry-$index'),
          dayNumber: index + 1,
          workoutName: entry,
          isRestDay: isRestDay,
          exerciseCount: exerciseCountOf(entry),
          workoutColor: colorOf?.call(entry),
          onTap: onOpenWorkout == null ? null : () => onOpenWorkout!(entry),
          onDelete: () => onRemove(index),
          onColorChanged: onColorChanged == null ? null : (color) => onColorChanged!(entry, color),
        );
      },
    );
  }
}

/// One day of a Cycle: its number, its workout (or rest), a drag handle and a delete.
class WorkoutDayCard extends StatelessWidget {
  final int dayNumber;
  final String workoutName;
  final bool isRestDay;
  final int exerciseCount;
  final int? workoutColor;
  /// Opens the workout; null shows no arrow.
  final VoidCallback? onTap;
  final VoidCallback onDelete;

  /// Picks the workout's colour; null shows the colour, if any, without a picker.
  final ValueChanged<int>? onColorChanged;

  const WorkoutDayCard({
    super.key,
    required this.dayNumber,
    required this.workoutName,
    required this.isRestDay,
    required this.exerciseCount,
    this.workoutColor,
    this.onTap,
    required this.onDelete,
    this.onColorChanged,
  });

  static const List<int> _presetColors = [
    0xFFE53935, // red
    0xFFE91E63, // pink
    0xFF9C27B0, // purple
    0xFF3F51B5, // indigo
    0xFF2196F3, // blue
    0xFF00BCD4, // cyan
    0xFF009688, // teal
    0xFF4CAF50, // green
    0xFF8BC34A, // light green
    0xFFCDDC39, // lime
    0xFFFFEB3B, // yellow
    0xFFFF9800, // orange
    0xFFFF5722, // deep orange
    0xFF795548, // brown
    0xFF9E9E9E, // grey
    0xFF607D8B, // blue grey
  ];

  void _showColorPicker(BuildContext context) {
    showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(workoutName),
        content: SizedBox(
          width: 280,
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: _presetColors.map((colorValue) {
              final isSelected = workoutColor == colorValue;
              return GestureDetector(
                onTap: () => Navigator.pop(ctx, colorValue),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(colorValue),
                    border: isSelected
                        ? Border.all(
                            color: Theme.of(context).colorScheme.onSurface,
                            width: 3,
                          )
                        : null,
                    boxShadow: isSelected
                        ? [BoxShadow(color: Color(colorValue).withValues(alpha: 0.6), blurRadius: 6)]
                        : null,
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, color: Colors.white, size: 20)
                      : null,
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
        ],
      ),
    ).then((picked) {
      if (picked != null) onColorChanged?.call(picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: theme.dividerColor, width: 1),
        ),
        child: InkWell(
          onTap: isRestDay ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Drag handle
                Icon(
                  Icons.drag_handle,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),

                // Day number badge
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      '$dayNumber',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Icon
                Icon(
                  isRestDay ? Icons.hotel : Icons.fitness_center,
                  color:
                      isRestDay
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),

                // Color dot — tap to pick a color
                if (onColorChanged != null || workoutColor != null) ...[
                GestureDetector(
                  onTap: onColorChanged == null ? null : () => _showColorPicker(context),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: workoutColor != null
                          ? Color(workoutColor!)
                          : theme.colorScheme.surfaceContainerHighest,
                      border: Border.all(
                        color: theme.colorScheme.outline,
                        width: 1.5,
                      ),
                    ),
                    child: workoutColor == null
                        ? Icon(Icons.palette_outlined, size: 14,
                            color: theme.colorScheme.onSurfaceVariant)
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                ],

                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        workoutName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!isRestDay)
                        Text(
                          exerciseCount == 0
                              ? l10n.noExercisesCount
                              : l10n.exerciseCount(exerciseCount),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),

                // Arrow for workouts
                if (!isRestDay && onTap != null)
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),

                const SizedBox(width: 8),

                // Delete button
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                  tooltip: '${l10n.deleteWorkout}: $workoutName',
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
