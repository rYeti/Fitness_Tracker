import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/check_ins_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/check_in_questions_editor.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Opens the sheet where a coach writes their standard check-in questions:
/// what every client without a set of their own is asked.
///
/// Takes the provider rather than reading it: a sheet is a route of the
/// navigator, which sits above the console's providers.
Future<void> showCheckInQuestionsSheet(
  BuildContext context, {
  required CheckInsProvider provider,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CheckInQuestionsSheet(provider: provider),
  );
}

class _CheckInQuestionsSheet extends StatefulWidget {
  final CheckInsProvider provider;

  const _CheckInQuestionsSheet({required this.provider});

  @override
  State<_CheckInQuestionsSheet> createState() => _CheckInQuestionsSheetState();
}

class _CheckInQuestionsSheetState extends State<_CheckInQuestionsSheet> {
  /// The set as the server last confirmed it; null until it has been read.
  List<CheckInQuestion>? _loaded;
  List<CheckInQuestion> _questions = const [];
  bool _loadFailed = false;
  bool _saving = false;
  bool _triedToSave = false;
  ConsoleError? _saveError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final questions = await widget.provider.loadStandardQuestions();
      if (!mounted) return;
      setState(() => _loaded = _questions = questions);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _save() async {
    if (!CheckInQuestionsEditor.isComplete(_questions)) {
      setState(() => _triedToSave = true);
      return;
    }
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final (_, error) = await widget.provider.saveStandardQuestions(_questions);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _saveError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final loaded = _loaded;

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
              l10n.checkInQuestionsTitle,
              style: const TextStyle(
                fontFamily: 'Montserrat',
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.checkInQuestionsStandardBody,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (loaded == null && _loadFailed)
              ErrorStateView(
                message: ConsoleError.loadCheckInQuestions.localizedMessage(l10n),
                onRetry: _load,
              )
            else if (loaded == null)
              SizedBox(
                height: 240,
                child: LoadingSkeleton(semanticsLabel: l10n.checkInQuestionsLoading),
              )
            else ...[
              CheckInQuestionsEditor(
                initial: loaded,
                enabled: !_saving,
                showErrors: _triedToSave,
                onChanged: (q) => setState(() => _questions = q),
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _saveError!.localizedMessage(l10n),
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
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.save),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
