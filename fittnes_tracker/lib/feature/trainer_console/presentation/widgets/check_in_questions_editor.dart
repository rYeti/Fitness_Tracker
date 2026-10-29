import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Edits a list of check-in questions: each one's wording and kind, its place
/// in the list, adding and removing. Shared by the trainer's standard set and a
/// client's own set. See docs/trainer-weekly-check-in.md §14.
///
/// A built-in question shows its wording in the trainer's language and stays
/// built-in — worded in each client's own language — until the trainer changes
/// it; then it is the trainer's question, in the trainer's words.
class CheckInQuestionsEditor extends StatefulWidget {
  final List<CheckInQuestion> initial;

  /// Called with the whole list after every edit.
  final ValueChanged<List<CheckInQuestion>> onChanged;
  final bool enabled;

  /// Show what's missing on every question, not only the ones the trainer has
  /// left: set once they have tried to save.
  final bool showErrors;

  const CheckInQuestionsEditor({
    super.key,
    required this.initial,
    required this.onChanged,
    this.enabled = true,
    this.showErrors = false,
  });

  /// Whether [questions] can be saved: one to the maximum, none left blank.
  static bool isComplete(List<CheckInQuestion> questions) =>
      questions.isNotEmpty &&
      questions.length <= CheckInLimits.maxQuestions &&
      questions.every(
        (q) => q.builtIn != null || (q.text?.trim().isNotEmpty ?? false),
      );

  @override
  State<CheckInQuestionsEditor> createState() => _CheckInQuestionsEditorState();
}

class _Row {
  final Key key = UniqueKey();
  final String? id;
  final String? builtIn;
  final CheckInQuestionKind builtInKind;
  final String builtInPrompt;
  final TextEditingController text;
  final FocusNode focus = FocusNode();
  CheckInQuestionKind kind;
  bool touched = false;

  _Row(CheckInQuestion q, String prompt)
    : id = q.id,
      builtIn = q.builtIn,
      builtInKind = q.kind,
      builtInPrompt = prompt,
      kind = q.kind,
      text = TextEditingController(text: prompt);

  CheckInQuestion get question {
    final wording = text.text.trim();
    return builtIn != null && kind == builtInKind && wording == builtInPrompt
        ? CheckInQuestion(id: id, kind: kind, builtIn: builtIn)
        // The server keeps the id only if the wording is unchanged.
        : CheckInQuestion(id: id, kind: kind, text: wording);
  }

  bool get blank => text.text.trim().isEmpty;

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

class _CheckInQuestionsEditorState extends State<CheckInQuestionsEditor> {
  List<_Row>? _rows;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Built here rather than in initState: a built-in's wording needs l10n.
    _rows ??= [
      for (final q in widget.initial)
        _row(q, q.prompt(AppLocalizations.of(context)!)),
    ];
  }

  _Row _row(CheckInQuestion q, String prompt) {
    final row = _Row(q, prompt);
    row.focus.addListener(() {
      if (!row.focus.hasFocus && !row.touched) setState(() => row.touched = true);
    });
    return row;
  }

  @override
  void dispose() {
    for (final row in _rows ?? const <_Row>[]) {
      row.dispose();
    }
    super.dispose();
  }

  void _changed(VoidCallback edit) {
    setState(edit);
    widget.onChanged([for (final row in _rows!) row.question]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final rows = _rows!;
    final full = rows.length >= CheckInLimits.maxQuestions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          Container(
            key: row.key,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: row.text,
                  focusNode: row.focus,
                  enabled: widget.enabled,
                  maxLength: CheckInLimits.questionMaxLength,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(CheckInLimits.questionMaxLength),
                  ],
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: l10n.checkInQuestionLabel(i + 1),
                    errorText: row.blank && (row.touched || widget.showErrors)
                        ? l10n.checkInQuestionEmpty
                        : null,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (_) => _changed(() {}),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CheckInQuestionKind>(
                        initialValue: row.kind,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.checkInKindLabel,
                          isDense: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: [
                          for (final kind in CheckInQuestionKind.values)
                            DropdownMenuItem(value: kind, child: Text(kind.label(l10n))),
                        ],
                        onChanged: widget.enabled
                            ? (kind) => _changed(() => row.kind = kind ?? row.kind)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      tooltip: l10n.checkInMoveQuestionUp,
                      onPressed: !widget.enabled || i == 0
                          ? null
                          : () => _changed(() => rows.insert(i - 1, rows.removeAt(i))),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                      tooltip: l10n.checkInMoveQuestionDown,
                      onPressed: !widget.enabled || i == rows.length - 1
                          ? null
                          : () => _changed(() => rows.insert(i + 1, rows.removeAt(i))),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      tooltip: l10n.checkInRemoveQuestion,
                      // A check-in asks at least one thing.
                      onPressed: !widget.enabled || rows.length == 1
                          ? null
                          : () => _changed(() => rows.removeAt(i).dispose()),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.checkInAddQuestion),
            onPressed: !widget.enabled || full
                ? null
                : () => _changed(
                    () => rows.add(
                      _row(const CheckInQuestion(kind: CheckInQuestionKind.rating), ''),
                    ),
                  ),
          ),
        ),
        if (full)
          Text(
            l10n.checkInQuestionsMax(CheckInLimits.maxQuestions),
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
      ],
    );
  }
}

