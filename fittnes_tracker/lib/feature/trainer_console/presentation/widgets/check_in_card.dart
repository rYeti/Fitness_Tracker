import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_answer_rows.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_week_figures.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/check_in_settings_sheet.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// The client's weekly check-in, at the top of Client Detail: the week's
/// figures, the client's answers, and the coach's two actions on them.
///
/// The longer-term pictures — weight trend, attendance, macros — are the cards
/// below it, so this draws no charts of its own. See
/// docs/trainer-weekly-check-in.md.
class CheckInCard extends StatelessWidget {
  final ClientDetailProvider provider;
  final String clientName;

  /// Opens this client's chat; null where there is nowhere to send the coach.
  final VoidCallback? onMessage;

  const CheckInCard({
    super.key,
    required this.provider,
    required this.clientName,
    this.onMessage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final checkIn = provider.checkIn;

    if (checkIn == null) {
      if (provider.checkInError != null) {
        return AppCard(
          child: Row(
            children: [
              Expanded(child: Text(provider.checkInError!.localizedMessage(l10n))),
              TextButton(onPressed: provider.loadCheckIn, child: Text(l10n.retry)),
            ],
          ),
        );
      }
      return SizedBox(
        height: 96,
        child: LoadingSkeleton(
          rows: 1,
          rowHeight: 48,
          semanticsLabel: l10n.checkInCardLoading,
        ),
      );
    }

    final firstName = clientName.split(' ').first;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(provider: provider, checkIn: checkIn, clientName: clientName),
          if (checkIn.checkInDay == null && checkIn.weekEnding == null)
            _NoDay(provider: provider, clientName: clientName, firstName: firstName)
          else ...[
            const SizedBox(height: 12),
            if (checkIn.stats != null) CheckInWeekFigures(stats: checkIn.stats!),
            const SizedBox(height: 16),
            _Answers(
              checkIn: checkIn,
              firstName: firstName,
              provider: provider,
              onMessage: onMessage,
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final ClientDetailProvider provider;
  final TrainerCheckIn checkIn;
  final String clientName;

  const _Header({
    required this.provider,
    required this.checkIn,
    required this.clientName,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final stats = checkIn.stats;
    final day = checkIn.checkInDay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: SectionTitle(title: l10n.checkInTitle)),
            CheckInStatusBadge(status: checkIn.status),
            IconButton(
              tooltip: l10n.checkInEditSettings,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => showCheckInSettingsSheet(
                context,
                provider: provider,
                clientName: clientName,
              ),
            ),
          ],
        ),
        if (day != null)
          Text(
            l10n.checkInSettingsSummary(
              format.weekdayName(day),
              checkIn.macro.label(l10n),
            ),
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        if (stats != null)
          Row(
            children: [
              IconButton(
                tooltip: l10n.checkInPreviousWeek,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: checkIn.previousWeekEnding == null || provider.checkInLoading
                    ? null
                    : () => provider.stepCheckInWeek(-1),
              ),
              Expanded(
                child: Text(
                  l10n.checkInWeekRange(
                    format.dayMonth(stats.firstDay),
                    format.dayMonth(stats.lastDay),
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: l10n.checkInNextWeek,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: checkIn.nextWeekEnding == null || provider.checkInLoading
                    ? null
                    : () => provider.stepCheckInWeek(1),
              ),
            ],
          ),
      ],
    );
  }
}

/// A client no check-in day has been chosen for.
class _NoDay extends StatelessWidget {
  final ClientDetailProvider provider;
  final String clientName;
  final String firstName;

  const _NoDay({
    required this.provider,
    required this.clientName,
    required this.firstName,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.checkInSetDayTitle, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(l10n.checkInSetDayBody(firstName)),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: ForgeColors.forgeOrangeFill,
              foregroundColor: Colors.white,
            ),
            onPressed: () => showCheckInSettingsSheet(
              context,
              provider: provider,
              clientName: clientName,
            ),
            child: Text(l10n.checkInSetDay),
          ),
        ],
      ),
    );
  }
}

class _Answers extends StatelessWidget {
  final TrainerCheckIn checkIn;
  final String firstName;
  final ClientDetailProvider provider;
  final VoidCallback? onMessage;

  const _Answers({
    required this.checkIn,
    required this.firstName,
    required this.provider,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final submission = checkIn.submission;
    final error = provider.checkInWriteError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title: l10n.checkInAnswers),
        if (submission == null)
          Text(
            checkIn.status == CheckInStatus.missed
                ? l10n.checkInNotSubmitted
                : l10n.checkInWaitingFor(firstName),
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          )
        else ...[
          Text(
            l10n.checkInSubmittedOn(format.dayMonth(submission.submittedAt.toLocal())),
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          CheckInAnswerRows(submission: submission),
        ],
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error.localizedMessage(l10n),
            style: TextStyle(color: ForgeColors.statusBadFor(Theme.of(context).brightness)),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (checkIn.status == CheckInStatus.submitted)
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  backgroundColor: ForgeColors.forgeOrangeFill,
                  foregroundColor: Colors.white,
                ),
                onPressed: provider.savingCheckIn ? null : provider.markCheckInReviewed,
                child: Text(l10n.checkInMarkReviewed),
              ),
            if (onMessage != null)
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: onMessage,
                child: Text(
                  l10n.checkInMessageClient(firstName),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
