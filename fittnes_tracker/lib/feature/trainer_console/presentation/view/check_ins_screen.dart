import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/check_ins_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/check_in_questions_sheet.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/refresh_failed_notice.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// The Check-ins section: every client and where their check-in stands, answers
/// waiting for the coach first. It is an inbox and nothing more — a row opens
/// the client in Client Detail, which is where a check-in is read and
/// reviewed, beside the rest of the client's picture.
class CheckInsScreen extends StatelessWidget {
  /// Opens [row]'s client. Told which clients are waiting too, so Client Detail
  /// can step through them.
  final void Function(CheckInInboxRow row, List<CheckInInboxRow> waiting) onOpen;

  const CheckInsScreen({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final inbox = context.watch<CheckInsProvider>();
    final isDesktop = Breakpoints.isDesktop(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isDesktop ? 32 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.consoleNavCheckIns,
                      style: TextStyle(
                        fontFamily: 'Montserrat',
                        fontWeight: FontWeight.w800,
                        fontSize: isDesktop ? 26 : 20,
                        letterSpacing: -0.3,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                    icon: const Icon(Icons.edit_note_rounded),
                    label: Text(l10n.checkInQuestionsLabel),
                    onPressed: () => showCheckInQuestionsSheet(context, provider: inbox),
                  ),
                ],
              ),
              Text(
                l10n.checkInInboxSubtitle,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              RefreshFailedNotice(
                failed: inbox.refreshFailed,
                onRetry: () => inbox.load(keepShown: true),
                padding: const EdgeInsets.only(top: 8),
              ),
              const SizedBox(height: 16),
              Expanded(child: _Body(inbox: inbox, onOpen: onOpen)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final CheckInsProvider inbox;
  final void Function(CheckInInboxRow, List<CheckInInboxRow>) onOpen;

  const _Body({required this.inbox, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (!inbox.hasLoaded) {
      if (inbox.error != null) {
        return ErrorStateView(
          message: inbox.error!.localizedMessage(l10n),
          onRetry: inbox.load,
        );
      }
      return LoadingSkeleton(semanticsLabel: l10n.checkInInboxLoading);
    }
    if (inbox.rows.isEmpty) {
      return EmptyStateView(
        icon: Icons.group_outlined,
        title: l10n.rosterEmptyTitle,
        message: l10n.rosterEmptyBody,
      );
    }

    return ListView.separated(
      itemCount: inbox.rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final row = inbox.rows[index];
        return _Row(row: row, onTap: () => onOpen(row, inbox.queue));
      },
    );
  }
}

class _Row extends StatelessWidget {
  final CheckInInboxRow row;
  final VoidCallback onTap;

  const _Row({required this.row, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final colors = Theme.of(context).colorScheme;

    final day = row.checkInDay;
    final subtitle = switch (row.status) {
      CheckInStatus.submitted when row.submittedAt != null =>
        l10n.checkInSubmittedOn(format.dayMonth(row.submittedAt!.toLocal())),
      _ when day != null => format.weekdayName(day),
      _ => l10n.checkInSetDayTitle,
    };

    return Semantics(
      button: true,
      label: '${row.clientName}, ${row.status.label(l10n)}',
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ClientAvatar(
                  initials: ClientAvatar.initialsFor(row.clientName),
                  clientId: row.clientId,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.clientName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Montserrat',
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        subtitle,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CheckInStatusBadge(status: row.status),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
