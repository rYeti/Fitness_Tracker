import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/stat_tile.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// The four figures of a check-in week: sessions, calories, days on target for
/// the chosen macro, and the weight trend.
///
/// One widget for both surfaces — the trainee's check-in screen and the card
/// in the Trainer Console's Client Detail — so the client and their coach are
/// always reading the same numbers the same way. A figure with nothing behind
/// it reads "—" or "No target", never "0": a day nobody logged is missing
/// data, and a macro with no target has nothing to be on.
class CheckInWeekFigures extends StatelessWidget {
  final CheckInWeekStats stats;

  const CheckInWeekFigures({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);

    final macroLabel = switch (stats.macro) {
      CheckInMacro.protein => l10n.checkInProteinOnTarget,
      CheckInMacro.carbs => l10n.checkInCarbsOnTarget,
      CheckInMacro.fat => l10n.checkInFatOnTarget,
    };
    final macroColor = switch (stats.macro) {
      CheckInMacro.protein => ForgeColors.proteinColor,
      CheckInMacro.carbs => ForgeColors.carbsColor,
      CheckInMacro.fat => ForgeColors.fatColor,
    };

    final tiles = <Widget>[
      StatTile(
        icon: Icons.fitness_center_rounded,
        accentColor: ForgeColors.forgeOrange,
        value: stats.sessionsPlanned == 0
            ? '—'
            : l10n.checkInOfValue(stats.sessionsCompleted, stats.sessionsPlanned),
        label: l10n.checkInSessions,
      ),
      StatTile(
        icon: Icons.local_fire_department_outlined,
        accentColor: ForgeColors.statusWarn,
        value: stats.averageCalories == null
            ? '—'
            : l10n.checkInCaloriesValue(
                format.decimal(stats.averageCalories!, digits: 0),
                format.decimal(stats.averageCalorieTarget, digits: 0),
              ),
        label: l10n.checkInAvgCalories,
      ),
      StatTile(
        icon: Icons.flag_outlined,
        accentColor: macroColor,
        value: stats.macroDaysHit == null
            ? l10n.checkInNoMacroTarget
            : l10n.checkInDaysValue(stats.macroDaysHit!, stats.daysLogged),
        label: macroLabel,
      ),
      StatTile(
        icon: (stats.weightChangeKg ?? 0) < 0
            ? Icons.south_rounded
            : Icons.north_rounded,
        accentColor: ForgeColors.carbsColor,
        value: stats.weightChangeKg == null
            ? '—'
            : format.signedKg(stats.weightChangeKg!),
        label: l10n.checkInWeightVsLastWeek,
      ),
    ];

    Widget cell(Widget tile) => Expanded(child: AppCard(child: tile));
    return Column(
      children: [
        Row(children: [cell(tiles[0]), const SizedBox(width: 12), cell(tiles[1])]),
        const SizedBox(height: 12),
        Row(children: [cell(tiles[2]), const SizedBox(width: 12), cell(tiles[3])]),
      ],
    );
  }
}
