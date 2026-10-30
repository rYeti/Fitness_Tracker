import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/check_in_questions_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Opens the sheet where a coach picks a client's check-in day, the macro the
/// check-in counts days on target for, and whether the client is asked the
/// coach's standard questions or their own.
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

  /// The client's questions as the server last confirmed them. Not custom,
  /// they are the standard set, which is where a custom set starts from.
  late final List<CheckInQuestion> _shown = widget.provider.checkIn?.questions ?? const [];
  late final bool _wasCustom = widget.provider.checkIn?.hasCustomQuestions ?? false;
  late bool _custom = _wasCustom;
  late List<CheckInQuestion> _questions = _shown;
  bool _triedToSave = false;

  Future<void> _save() async {
    if (_custom && !CheckInQuestionsEditor.isComplete(_questions)) {
      setState(() => _triedToSave = true);
      return;
    }
    final provider = widget.provider;
    final questionsChanged = _custom != _wasCustom || (_custom && !listEquals(_questions, _shown));
    // Questions first: the settings save reads the current week again last.
    if (questionsChanged && !await provider.saveCheckInQuestions(_custom ? _questions : null)) return;
    final saved = await provider.saveCheckInSettings(day: _day, macro: _macro);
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
                const SizedBox(height: 16),
                Text(l10n.checkInQuestionsLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(0, 44))),
                  segments: [
                    ButtonSegment(value: false, label: Text(l10n.checkInQuestionsStandard)),
                    ButtonSegment(value: true, label: Text(l10n.checkInQuestionsCustom)),
                  ],
                  selected: {_custom},
                  onSelectionChanged: saving ? null : (s) => setState(() => _custom = s.first),
                ),
                const SizedBox(height: 8),
                if (_custom)
                  CheckInQuestionsEditor(
                    initial: _questions,
                    enabled: !saving,
                    showErrors: _triedToSave,
                    onChanged: (q) => setState(() => _questions = q),
                  )
                else
                  Text(
                    l10n.checkInQuestionsUsesStandard(widget.clientName),
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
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
