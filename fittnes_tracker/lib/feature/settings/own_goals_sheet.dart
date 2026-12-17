import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/providers/user_goals_provider.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/day_targets_fields.dart';
import 'package:ForgeForm/feature/premium/paywall_launcher.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The editor for the user's own nutrition goals: calories and protein, carbs
/// and fat in grams, and — with Pro — a second set for rest days. The same
/// fields as the trainer's targets sheet ([DayTargetsGroup]).
///
/// Turning the rest-day set on is Pro; a set already there keeps applying and
/// can always be turned off. See docs/own-nutrition-goals.md.
class OwnGoalsSheet extends StatefulWidget {
  const OwnGoalsSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const OwnGoalsSheet(),
  );

  @override
  State<OwnGoalsSheet> createState() => _OwnGoalsSheetState();
}

class _OwnGoalsSheetState extends State<OwnGoalsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final DayTargetsFields _training;
  late final DayTargetsFields _rest;
  late bool _separateRestDay;
  bool _initialised = false;
  bool _saving = false;
  bool _failed = false;

  /// Built here rather than in `initState`, as in the trainer's sheet: the
  /// fields' text goes through `DisplayFormat`, which reads the locale.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final format = DisplayFormat.of(context);
    final current = context.read<UserGoalsProvider>().ownGoals;
    _training = DayTargetsFields(
      current.trainingDay,
      format: format,
      onChanged: _rebuild,
    );
    _rest = DayTargetsFields(
      current.restDay ?? current.trainingDay,
      format: format,
      onChanged: _rebuild,
    );
    _separateRestDay = current.hasRestDay;
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _training.dispose();
    _rest.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await context.read<UserGoalsProvider>().saveOwnGoals(
        NutritionTargets(
          trainingDay: _training.value()!,
          restDay: _separateRestDay ? _rest.value() : null,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final hasPremium = context.watch<AccessProvider>().hasPremiumAccess;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 8,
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
                l10n.ownGoalsTitle,
                style: TextStyle(
                  fontFamily: 'Montserrat',
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.ownGoalsSheetBody,
                style: TextStyle(
                  fontFamily: 'Exo 2',
                  fontSize: 13,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.ownGoalsSeparateRestDay),
                subtitle: Text(l10n.ownGoalsSeparateRestDayHint),
                // Free users see the lock and are taken to the paywall;
                // turning a set off is never locked.
                secondary:
                    hasPremium
                        ? null
                        : Icon(
                          Icons.lock_outline,
                          semanticLabel: l10n.premiumBadge,
                        ),
                value: _separateRestDay,
                onChanged:
                    _saving
                        ? null
                        : (on) {
                          if (on && !hasPremium) {
                            openPaywall(context);
                            return;
                          }
                          setState(() => _separateRestDay = on);
                        },
              ),
              const SizedBox(height: 8),
              DayTargetsGroup(
                title:
                    _separateRestDay
                        ? l10n.trainingDay
                        : l10n.nutritionTargetsEveryDay,
                fields: _training,
                enabled: !_saving,
              ),
              if (_separateRestDay) ...[
                const SizedBox(height: 16),
                DayTargetsGroup(
                  title: l10n.restDay,
                  fields: _rest,
                  // Kept as it is after Pro lapses: shown, applied, removable.
                  enabled: !_saving && hasPremium,
                ),
              ],
              if (_failed) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.ownGoalsSaveFailed,
                    style: TextStyle(color: colors.error),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(l10n.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
