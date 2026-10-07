import 'dart:async';

import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/view/check_in_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// The dashboard's weekly check-in card: "due" until the week is answered,
/// then a quiet acknowledgement. Shows nothing for someone without a trainer,
/// and for a trainer who hasn't asked for check-ins.
///
/// Owns loading too, so the dashboard only has to place it: it loads when the
/// user turns out to have a trainer, again whenever the app resumes (a week
/// can turn over while the app sits in the background), and forgets
/// everything when they stop having one.
class CheckInDueCard extends StatefulWidget {
  const CheckInDueCard({super.key});

  @override
  State<CheckInDueCard> createState() => _CheckInDueCardState();
}

class _CheckInDueCardState extends State<CheckInDueCard>
    with WidgetsBindingObserver {
  bool? _hadTrainer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hasTrainer = context.watch<AccessProvider>().isTrainerClient;
    if (hasTrainer == _hadTrainer) return;
    _hadTrainer = hasTrainer;
    final provider = context.read<CheckInProvider>();
    // After this frame: both calls notify listeners, which is not allowed
    // while the tree is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (hasTrainer) {
        unawaited(provider.load(checkInReminderText(AppLocalizations.of(context)!)));
      } else if (provider.current != null) {
        unawaited(provider.reset());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _hadTrainer != true) return;
    unawaited(
      context.read<CheckInProvider>().load(
        checkInReminderText(AppLocalizations.of(context)!),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CheckInProvider>();
    final current = provider.current;
    if (!context.watch<AccessProvider>().isTrainerClient ||
        !provider.hasSomethingToShow ||
        current == null) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final due = current.status == CheckInStatus.due;
    final reviewed = current.status == CheckInStatus.reviewed;
    final trainer = current.trainerName.isEmpty ? l10n.coachChat : current.trainerName;

    final title = due
        ? l10n.checkInDueCardTitle
        : reviewed
        ? l10n.checkInReviewedCardTitle
        : l10n.checkInSentCardTitle;
    final body = due
        ? l10n.checkInDueCardBody(trainer)
        : reviewed
        ? (current.nextCheckIn == null
              ? ''
              : l10n.checkInNextOn(
                  DisplayFormat.of(context).weekdayDayMonth(current.nextCheckIn!),
                ))
        : l10n.checkInSentCardBody(trainer);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const CheckInScreen()),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(
                color: due
                    ? ForgeColors.forgeOrangeFill
                    : colorScheme.onSurface.withValues(alpha: 0.10),
                width: due ? 1.5 : 0.5,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  due ? Icons.edit_note_rounded : Icons.check_circle_outline_rounded,
                  color: due
                      ? ForgeColors.forgeOrangeFill
                      : ForgeColors.statusOkFor(Theme.of(context).brightness),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Montserrat',
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (body.isNotEmpty)
                        Text(
                          body,
                          style: TextStyle(
                            fontFamily: 'Exo 2',
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
