import 'package:flutter/material.dart';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A plan's schedule in one line: "Free choice", or "Cycle · 7 days · 12 wk
/// from Mon 26 Oct".
String scheduleSummary(BuildContext context, PlanSchedule schedule) {
  final l10n = AppLocalizations.of(context)!;
  if (schedule.isFreeChoice) return l10n.scheduleFreeChoice;
  if (schedule.slots.isEmpty) return l10n.scheduleCycleNotLaidOut;
  return l10n.scheduleCycleSummary(
    schedule.slots.length,
    schedule.weeks,
    DisplayFormat.of(context).shortWeekdayDate(schedule.startDate),
  );
}

/// What [showPlanScheduleEditor] answered: the schedule, and whether the
/// trainer asked for it on every client being assigned.
typedef PlanScheduleChoice = ({PlanSchedule schedule, bool forAll});

/// Opens the schedule editor over [context], starting from [initial].
///
/// [days] are what a Cycle's days can be, as (id, name), in order. [firstDate]
/// is the earliest day the schedule can start: tomorrow when it replaces
/// sessions already laid, so today's is never taken from under the client.
/// [allowUseForAll] adds "Use for all selected", for the assign sheet.
Future<PlanScheduleChoice?> showPlanScheduleEditor(
  BuildContext context, {
  required List<(String, String)> days,
  required PlanSchedule initial,
  required DateTime firstDate,
  bool allowUseForAll = false,
}) {
  return showDialog<PlanScheduleChoice>(
    context: context,
    builder: (_) => _PlanScheduleDialog(
      days: days,
      initial: initial,
      firstDate: firstDate,
      allowUseForAll: allowUseForAll,
    ),
  );
}

/// Asks how many weeks to add to [planName]'s Cycle; null when cancelled.
/// The days stay as they are, so only the length is asked.
Future<int?> showExtendPlanDialog(BuildContext context, {required String planName}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _ExtendPlanDialog(planName: planName),
  );
}

class _ExtendPlanDialog extends StatefulWidget {
  final String planName;
  const _ExtendPlanDialog({required this.planName});

  @override
  State<_ExtendPlanDialog> createState() => _ExtendPlanDialogState();
}

class _ExtendPlanDialogState extends State<_ExtendPlanDialog> {
  int _weeks = kScheduleWeekOptions.first;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.extendPlanTitle(widget.planName), maxLines: 2, overflow: TextOverflow.ellipsis),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.extendPlanBody,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          ScheduleWeeksChips(weeks: _weeks, onChanged: (weeks) => setState(() => _weeks = weeks)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(_weeks), child: Text(l10n.scheduleExtend)),
      ],
    );
  }
}

class _PlanScheduleDialog extends StatefulWidget {
  final List<(String, String)> days;
  final PlanSchedule initial;
  final DateTime firstDate;
  final bool allowUseForAll;

  const _PlanScheduleDialog({
    required this.days,
    required this.initial,
    required this.firstDate,
    required this.allowUseForAll,
  });

  @override
  State<_PlanScheduleDialog> createState() => _PlanScheduleDialogState();
}

class _PlanScheduleDialogState extends State<_PlanScheduleDialog> {
  late PlanSchedule _schedule = _start();
  bool _showError = false;

  /// [PlanSchedule.initial], with a Cycle's slots filled in when it has none
  /// yet and any slot naming a day that's gone read as rest.
  PlanSchedule _start() {
    final known = {for (final (id, _) in widget.days) id};
    final slots = widget.initial.slots.isEmpty
        ? PlanSchedule.defaultSlots([for (final (id, _) in widget.days) id])
        : [for (final s in widget.initial.slots) known.contains(s) ? s : null];
    return widget.initial.copyWith(slots: slots);
  }

  void _submit({bool forAll = false}) {
    if (!_schedule.isFreeChoice && !_schedule.hasAWorkout) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop((schedule: _schedule, forAll: forAll));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final hint = TextStyle(fontFamily: 'Exo 2', fontSize: 13, color: colors.onSurfaceVariant);

    return AlertDialog(
      title: Text(l10n.scheduleTitle),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScheduleModeSelector(
              isFreeChoice: _schedule.isFreeChoice,
              onChanged: (free) => setState(() {
                _schedule = _schedule.copyWith(isFreeChoice: free);
                _showError = false;
              }),
            ),
            const SizedBox(height: 8),
            Text(
              _schedule.isFreeChoice ? l10n.scheduleFreeChoiceHint : l10n.scheduleCycleHint,
              style: hint,
            ),
            if (!_schedule.isFreeChoice) ...[
              const SizedBox(height: 16),
              for (var i = 0; i < _schedule.slots.length; i++) _slotRow(l10n, i),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(
                    () => _schedule = _schedule.copyWith(slots: [..._schedule.slots, null]),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.scheduleAddDay),
                ),
              ),
              const SizedBox(height: 8),
              ScheduleStartField(
                date: _schedule.startDate,
                firstDate: widget.firstDate,
                onChanged: (date) => setState(() => _schedule = _schedule.copyWith(startDate: date)),
              ),
              const SizedBox(height: 16),
              ScheduleWeeksChips(
                weeks: _schedule.weeks,
                onChanged: (weeks) => setState(() => _schedule = _schedule.copyWith(weeks: weeks)),
              ),
              if (_showError) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.scheduleNeedsAWorkout,
                  style: const TextStyle(fontFamily: 'Exo 2', fontSize: 12, color: ForgeColors.statusBad),
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.cancel)),
        if (widget.allowUseForAll)
          TextButton(onPressed: () => _submit(forAll: true), child: Text(l10n.scheduleUseForAll)),
        FilledButton(onPressed: _submit, child: Text(l10n.scheduleApply)),
      ],
    );
  }

  Widget _slotRow(AppLocalizations l10n, int index) {
    final label = l10n.scheduleDayNumber(index + 1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(label, style: const TextStyle(fontFamily: 'Exo 2', fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: Semantics(
              label: label,
              child: DropdownButton<String?>(
                isExpanded: true,
                value: _schedule.slots[index],
                items: [
                  DropdownMenuItem(value: null, child: Text(l10n.restDay)),
                  for (final (id, name) in widget.days)
                    DropdownMenuItem(value: id, child: Text(name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) => setState(() {
                  _schedule = _schedule.copyWith(slots: [..._schedule.slots]..[index] = value);
                  _showError = false;
                }),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded),
            tooltip: l10n.scheduleRemoveDay(index + 1),
            onPressed: _schedule.slots.length == 1
                ? null
                : () => setState(
                    () => _schedule = _schedule.copyWith(slots: [..._schedule.slots]..removeAt(index)),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Free choice or Cycle.
class ScheduleModeSelector extends StatelessWidget {
  final bool isFreeChoice;
  final ValueChanged<bool> onChanged;

  const ScheduleModeSelector({super.key, required this.isFreeChoice, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SegmentedButton<bool>(
      segments: [
        ButtonSegment(value: true, label: Text(l10n.scheduleFreeChoice)),
        ButtonSegment(value: false, label: Text(l10n.scheduleCycle)),
      ],
      selected: {isFreeChoice},
      showSelectedIcon: false,
      // The dialog is ~230 px of content on a 360 px phone: "Freie Auswahl"
      // needs 94 px and the default segment padding leaves it 92.
      style: SegmentedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
      onSelectionChanged: (selected) => onChanged(selected.first),
    );
  }
}

/// The day a Cycle starts on, picked from [firstDate] on.
class ScheduleStartField extends StatelessWidget {
  final DateTime date;
  final DateTime firstDate;
  final ValueChanged<DateTime> onChanged;

  const ScheduleStartField({
    super.key,
    required this.date,
    required this.firstDate,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: date.isBefore(firstDate) ? firstDate : date,
            firstDate: firstDate,
            lastDate: firstDate.add(const Duration(days: 365)),
          );
          if (picked != null) onChanged(picked);
        },
        icon: const Icon(Icons.event_rounded, size: 18),
        label: Text(l10n.scheduleStartsOn(DisplayFormat.of(context).shortWeekdayDate(date))),
      ),
    );
  }
}

/// How many weeks a Cycle is laid for.
class ScheduleWeeksChips extends StatelessWidget {
  final int weeks;
  final ValueChanged<int> onChanged;

  const ScheduleWeeksChips({super.key, required this.weeks, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.scheduleWeeksLabel,
          style: TextStyle(
            fontFamily: 'Exo 2',
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in kScheduleWeekOptions)
              ChoiceChip(
                label: Text(l10n.scheduleWeeksOption(option)),
                selected: option == weeks,
                onSelected: (_) => onChanged(option),
              ),
          ],
        ),
      ],
    );
  }
}
