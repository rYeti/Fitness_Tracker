import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/core/services/plan_end_reminder.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/cycle_day_list.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/plan_duration_chips.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Builds or changes the Cycle of the user's own plan [planId]: its days, their order
/// and how long it runs (`docs/trainer-plan-schedules.md` §15). Pops true once saved.
class CycleEditorView extends StatefulWidget {
  final int planId;

  const CycleEditorView({super.key, required this.planId});

  @override
  State<CycleEditorView> createState() => _CycleEditorViewState();
}

class _CycleEditorViewState extends State<CycleEditorView> {
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  late DateTime _firstDay;
  List<String> _slots = [];
  List<String> _savedSlots = [];
  int _days = 0;
  int _savedDays = 0;
  bool _isFreeChoice = false;
  Map<String, int> _exerciseCounts = {};

  bool get _changed => _isFreeChoice || _days != _savedDays || !listEquals(_slots, _savedSlots);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final dao = sl<AppDatabase>().workoutPlanDao;
      final draft = await dao.cycleDraft(widget.planId);
      final plan = await dao.getCompletePlanById(widget.planId);
      if (!mounted) return;
      if (draft == null || plan == null) throw StateError('No own plan ${widget.planId}');
      setState(() {
        _firstDay = draft.firstDay;
        _slots = [...draft.slots];
        _savedSlots = draft.slots;
        _days = _savedDays = draft.days;
        _isFreeChoice = plan.isFreeChoice;
        _exerciseCounts = {
          for (final w in plan.workouts)
            if (w.name != 'Rest Day') w.name: w.exercises.length,
        };
        _loading = false;
      });
    } catch (e, st) {
      AppLogger.e('Cycle editor load failed', e, st);
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _addWorkout() async {
    final l10n = AppLocalizations.of(context)!;
    final name = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l10n.addWorkout, style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final name in _exerciseCounts.keys)
              ListTile(
                leading: const Icon(Icons.fitness_center),
                title: Text(name),
                onTap: () => Navigator.pop(ctx, name),
              ),
          ],
        ),
      ),
    );
    if (name != null) setState(() => _slots.add(name));
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!_slots.any((s) => s != 'Rest Day')) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.pleaseEnterAtLeastOneWorkoutDay)));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.saveCycleTitle),
        content: Text(l10n.saveCycleBody(DisplayFormat.of(ctx).shortWeekdayDate(_firstDay))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.save)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    final db = sl<AppDatabase>();
    try {
      await db.workoutPlanDao.setOwnCycle(widget.planId, _slots, _days);
    } catch (e, st) {
      AppLogger.e('Cycle save failed', e, st);
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.somethingWentWrongRetry)));
      return;
    }
    try {
      await armPlanEndReminder(
        db: db,
        notifications: sl<NotificationService>(),
        text: PlanEndReminderText.of(l10n),
      );
    } catch (_) {
      // A reminder that can't be armed doesn't undo a saved cycle.
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: ForgeAppBar(title: l10n.cyclePattern),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? ErrorStateView(message: l10n.somethingWentWrongRetry, onRetry: _load)
          : _exerciseCounts.isEmpty
          ? EmptyStateView(
              icon: Icons.event_available,
              title: l10n.noWorkoutsAddedYet,
              message: l10n.cycleNeedsAWorkout,
            )
          : _buildEditor(context, l10n),
    );
  }

  Widget _buildEditor(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final format = DisplayFormat.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final lastDay = DateTime(_firstDay.year, _firstDay.month, _firstDay.day + _days - 1);
    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.planDurationLabel, style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    )),
                    const SizedBox(height: 8),
                    PlanDurationChips(
                      // A length that is no chip (what is left of a running plan) selects none.
                      weeks: _days % 7 == 0 ? _days ~/ 7 : 0,
                      onChanged: (weeks) => setState(() => _days = weeks * 7),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.cycleRunsUntil(format.shortWeekdayDate(lastDay)), style: muted),
                    const SizedBox(height: 16),
                    Text(l10n.cycleDayOneOn(format.shortWeekdayDate(_firstDay)), style: muted),
                  ],
                ),
              ),
              if (_slots.isEmpty)
                EmptyStateView(
                  icon: Icons.event_available,
                  title: l10n.noWorkoutsAddedYet,
                  message: l10n.addWorkoutsToBuildCycle,
                )
              else
                CycleDayList(
                  slots: _slots,
                  padding: const EdgeInsets.all(16),
                  exerciseCountOf: (name) => _exerciseCounts[name] ?? 0,
                  onReorder: (oldIndex, newIndex) =>
                      setState(() => _slots.insert(newIndex, _slots.removeAt(oldIndex))),
                  onRemove: (index) => setState(() => _slots.removeAt(index)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _addWorkout,
                      icon: const Icon(Icons.fitness_center),
                      label: Text(l10n.addWorkout),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _slots.add('Rest Day')),
                      icon: const Icon(Icons.hotel),
                      label: Text(l10n.addRestDay),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // A pinned action bar is the body's last child (docs/food-details-ui.md).
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _changed && !_saving ? _save : null,
                child: Text(l10n.save),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
