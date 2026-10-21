import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/widgets/client_avatar.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/programme_assigner.dart';
import 'package:ForgeForm/core/widgets/status_badge.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// Gives any number of the trainer's clients their own copy of a programme.
///
/// The active client starts ticked, since that is who the trainer is most
/// likely working with. Clients are assigned one after another, each through
/// [ProgrammeAssigner], and each row says how it went: assigned, or why not —
/// a failed row stays ticked, and sending it again names the same copy if the
/// first may have reached the server. The sheet stays open, so one that failed
/// can be retried without the others being sent twice.
/// See `docs/trainer-programme-library.md`.
class AssignProgrammeSheet extends StatefulWidget {
  final String programmeId;
  final String programmeName;
  final List<TrainerRosterEntry> clients;
  final String? preselectedClientId;
  final ProgrammeAssigner assigner;

  const AssignProgrammeSheet({
    super.key,
    required this.programmeId,
    required this.programmeName,
    required this.clients,
    required this.preselectedClientId,
    required this.assigner,
  });

  /// Opens the sheet over [context]. Read here, not in the sheet: the sheet's
  /// route sits above the console's providers.
  static Future<void> show(
    BuildContext context, {
    required String programmeId,
    required String programmeName,
  }) {
    final assigner = context.read<ProgrammeAssigner>();
    final active = context.read<ActiveClientProvider>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AssignProgrammeSheet(
        programmeId: programmeId,
        programmeName: programmeName,
        clients: active.clients,
        preselectedClientId: active.activeClientId,
        assigner: assigner,
      ),
    );
  }

  @override
  State<AssignProgrammeSheet> createState() => _AssignProgrammeSheetState();
}

class _AssignProgrammeSheetState extends State<AssignProgrammeSheet> {
  late final Set<String> _selected = {
    if (widget.preselectedClientId != null &&
        widget.clients.any((c) => c.clientId == widget.preselectedClientId))
      widget.preselectedClientId!,
  };
  bool _makeActive = true;
  bool _running = false;

  /// How each client's assign ended, in this sheet.
  final Map<String, ProgrammeAssignment> _outcomes = {};

  bool _assigned(String clientId) => _outcomes[clientId] is ProgrammeAssigned;

  Future<void> _assign() async {
    final targets = [
      for (final client in widget.clients)
        if (_selected.contains(client.clientId) && !_assigned(client.clientId))
          client.clientId,
    ];
    if (targets.isEmpty) return;
    setState(() => _running = true);
    for (final clientId in targets) {
      final outcome = await widget.assigner.assign(
        widget.programmeId,
        clientId,
        makeActive: _makeActive,
      );
      if (!mounted) return;
      // A tap on a pair that is still in flight answers "already running", which
      // is not an outcome: the first send's answer is the one that counts.
      if (outcome is ProgrammeAssignAlreadyRunning) continue;
      setState(() => _outcomes[clientId] = outcome);
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final pending = _selected.where((id) => !_assigned(id)).length;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 8,
        // Above the keyboard and the system bar both.
        bottom:
            24 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.programmeAssignTitle(widget.programmeName),
              style: TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.programmeAssignHint,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 13,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (widget.clients.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  l10n.programmeAssignNoClients,
                  style: TextStyle(
                    fontFamily: 'Exo 2',
                    fontSize: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.programmeMakeCurrent),
                value: _makeActive,
                onChanged: _running
                    ? null
                    : (value) => setState(() => _makeActive = value),
              ),
              const Divider(height: 1),
              for (final client in widget.clients)
                _ClientRow(
                  client: client,
                  programmeId: widget.programmeId,
                  assigner: widget.assigner,
                  selected: _selected.contains(client.clientId),
                  outcome: _outcomes[client.clientId],
                  enabled: !_running,
                  onChanged: (value) => setState(() {
                    if (value) {
                      _selected.add(client.clientId);
                    } else {
                      _selected.remove(client.clientId);
                    }
                  }),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _running || pending == 0 ? null : _assign,
                  child: _running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.programmeAssignButton),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ClientRow extends StatelessWidget {
  final TrainerRosterEntry client;
  final String programmeId;
  final ProgrammeAssigner assigner;
  final bool selected;
  final ProgrammeAssignment? outcome;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _ClientRow({
    required this.client,
    required this.programmeId,
    required this.assigner,
    required this.selected,
    required this.outcome,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final done = outcome is ProgrammeAssigned;
    final failure = outcome is ProgrammeAssignFailed
        ? (outcome as ProgrammeAssignFailed).error
        : null;

    final Widget trailing = done
        ? StatusBadge(tone: StatusTone.ok, label: l10n.programmeAssigned)
        : ListenableBuilder(
            listenable: assigner,
            builder: (_, _) => assigner.isAssigning(programmeId, client.clientId)
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const SizedBox.shrink(),
          );

    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: selected,
      onChanged: enabled && !done ? (value) => onChanged(value ?? false) : null,
      secondary: trailing,
      title: Row(
        children: [
          ClientAvatar(
            initials: ClientAvatar.initialsFor(client.clientName),
            clientId: client.clientId,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              client.clientName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      subtitle: failure == null
          ? null
          : Text(
              failure.localizedMessage(l10n),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: StatusBadge.foregroundOf(
                  StatusTone.bad,
                  Theme.of(context).brightness,
                ),
              ),
            ),
    );
  }
}
