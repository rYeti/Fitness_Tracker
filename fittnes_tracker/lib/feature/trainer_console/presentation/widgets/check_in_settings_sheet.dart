import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Opens the sheet where a coach picks a client's check-in day and the macro
/// the check-in counts days on target for.
///
/// Takes the provider rather than reading it: a sheet is a route of the
/// navigator, which sits above the screen's providers.
Future<void> showCheckInSettingsSheet(
  BuildContext context, {
  required ClientDetailProvider provider,
  required String clientName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CheckInSettingsSheet(provider: provider, clientName: clientName),
  );
}

class _CheckInSettingsSheet extends StatefulWidget {
  final ClientDetailProvider provider;
  final String clientName;

  const _CheckInSettingsSheet({required this.provider, required this.clientName});

  @override
  State<_CheckInSettingsSheet> createState() => _CheckInSettingsSheetState();
}

class _CheckInSettingsSheetState extends State<_CheckInSettingsSheet> {
  late int? _day = widget.provider.checkIn?.checkInDay;
  late CheckInMacro _macro = widget.provider.checkIn?.macro ?? CheckInMacro.protein;

  Future<void> _save() async {
    final saved = await widget.provider.saveCheckInSettings(day: _day, macro: _macro);
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.provider,
      builder: (context, _) {
        final saving = widget.provider.savingCheckIn;
        final error = widget.provider.checkInWriteError;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            // Above the keyboard and the system bar both.
            24 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.checkInSettingsTitle,
                  style: const TextStyle(
                    fontFamily: 'Montserrat',
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.clientName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int?>(
                  initialValue: _day,
                  decoration: InputDecoration(
                    labelText: l10n.checkInDayLabel,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(l10n.checkInDayOff)),
                    for (var d = 1; d <= 7; d++)
                      DropdownMenuItem<int?>(value: d, child: Text(format.weekdayName(d))),
                  ],
                  onChanged: saving ? null : (d) => setState(() => _day = d),
                ),
                const SizedBox(height: 16),
                Text(l10n.checkInMacroLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<CheckInMacro>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(0, 44))),
                  segments: [
                    for (final macro in CheckInMacro.values)
                      ButtonSegment(value: macro, label: Text(macro.label(l10n))),
                  ],
                  selected: {_macro},
                  onSelectionChanged: saving ? null : (s) => setState(() => _macro = s.first),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error.localizedMessage(l10n),
                    style: TextStyle(color: ForgeColors.statusBadFor(Theme.of(context).brightness)),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: ForgeColors.forgeOrangeFill,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: saving ? null : _save,
                    child: saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.save),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
