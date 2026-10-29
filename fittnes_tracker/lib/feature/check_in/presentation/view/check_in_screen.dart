import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_answer_rows.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_week_figures.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// The weekly check-in: the client's week already filled in, and the
/// questions their coach asks. Once answered it shows what was sent. See
/// docs/trainer-weekly-check-in.md.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  // Answers by question id, so a reload that brings other questions keeps
  // the answers to the ones that are still asked.
  final _ratings = <String?, int>{};
  final _yes = <String?, bool>{};
  final _texts = <String?, TextEditingController>{};

  /// Set once the user has tried to send, so an unanswered question is called
  /// out then rather than on a form they have not touched.
  bool _triedToSend = false;

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _textFor(String? id) =>
      _texts.putIfAbsent(id, TextEditingController.new);

  bool _unanswered(CheckInQuestion q) => switch (q.kind) {
    CheckInQuestionKind.rating => !_ratings.containsKey(q.id),
    CheckInQuestionKind.yesNo => !_yes.containsKey(q.id),
    CheckInQuestionKind.text => false,
  };

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<CheckInProvider>();
    final questions = provider.current?.questions ?? const <CheckInQuestion>[];
    if (questions.any(_unanswered)) {
      setState(() => _triedToSend = true);
      return;
    }
    final trainer = provider.current?.trainerName ?? '';
    final error = await provider.submit(
      answers: [
        for (final q in questions)
          CheckInAnswer(
            question: q,
            rating: _ratings[q.id],
            yes: _yes[q.id],
            text: q.kind == CheckInQuestionKind.text ? _texts[q.id]?.text : null,
          ),
      ],
      reminder: checkInReminderText(l10n),
    );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (error) {
          null => l10n.checkInSentTo(trainer.isEmpty ? l10n.coachChat : trainer),
          CheckInSubmitError.alreadySubmitted => l10n.checkInAlreadySent,
          CheckInSubmitError.weekClosed => l10n.checkInWeekClosed,
          CheckInSubmitError.questionsChanged => l10n.checkInQuestionsChanged,
          CheckInSubmitError.failed => l10n.checkInSendFailed,
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<CheckInProvider>();
    final current = provider.current;

    return Scaffold(
      appBar: ForgeAppBar(title: l10n.checkInTitle),
      body: SafeArea(
        child: switch (current) {
          null when provider.isLoading =>
            LoadingSkeleton(semanticsLabel: l10n.checkInLoading),
          null => Padding(
            padding: const EdgeInsets.all(16),
            child: ErrorStateView(
              message: l10n.checkInLoadFailed,
              onRetry: () =>
                  provider.load(checkInReminderText(l10n)),
            ),
          ),
          final c => _body(context, provider, c),
        },
      ),
    );
  }

  Widget _body(BuildContext context, CheckInProvider provider, MyCheckIn current) {
    final l10n = AppLocalizations.of(context)!;
    final format = DisplayFormat.of(context);
    final trainer = current.trainerName.isEmpty ? l10n.coachChat : current.trainerName;

    if (current.status == CheckInStatus.notScheduled ||
        current.status == CheckInStatus.upcoming ||
        current.stats == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyStateView(
          icon: Icons.event_available_outlined,
          title: l10n.checkInNotScheduledTitle,
          message: current.status == CheckInStatus.upcoming &&
                  current.nextCheckIn != null
              ? l10n.checkInUpcomingBody(
                  format.weekdayDayMonth(current.nextCheckIn!),
                )
              : l10n.checkInNotScheduledBody(trainer),
        ),
      );
    }

    final stats = current.stats!;
    final answered = current.status.isAnswered;
    return SingleChildScrollView(
      child: ContentPane(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (provider.loadFailed) ...[
                Text(
                  l10n.checkInLoadFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 8),
              ],
              SectionTitle(title: l10n.checkInYourWeek),
              Text(
                l10n.checkInWeekRange(
                  format.dayMonth(stats.firstDay),
                  format.dayMonth(stats.lastDay),
                ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              CheckInWeekFigures(stats: stats),
              const SizedBox(height: 24),
              if (answered)
                _Answers(submission: current.submission, trainer: trainer)
              else
                ..._questions(context, provider, current.questions),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _questions(
    BuildContext context,
    CheckInProvider provider,
    List<CheckInQuestion> questions,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return [
      for (final q in questions) ...[
        switch (q.kind) {
          CheckInQuestionKind.rating => _ChoiceQuestion<int>(
            question: q.prompt(l10n),
            choices: {
              for (var r = CheckInLimits.minRating; r <= CheckInLimits.maxRating; r++)
                r: ('$r', l10n.checkInRatingSemantics(r)),
            },
            value: _ratings[q.id],
            help: l10n.checkInRatingScale,
            error: _triedToSend && _unanswered(q) ? l10n.checkInPickRating : null,
            onChanged: (v) => setState(() => _ratings[q.id] = v),
          ),
          CheckInQuestionKind.yesNo => _ChoiceQuestion<bool>(
            question: q.prompt(l10n),
            choices: {
              true: (l10n.checkInYes, null),
              false: (l10n.checkInNo, null),
            },
            value: _yes[q.id],
            error: _triedToSend && _unanswered(q) ? l10n.checkInPickYesNo : null,
            onChanged: (v) => setState(() => _yes[q.id] = v),
          ),
          CheckInQuestionKind.text => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                q.prompt(l10n),
                style: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _textFor(q.id),
                minLines: 3,
                maxLines: 6,
                maxLength: CheckInLimits.noteMaxLength,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(CheckInLimits.noteMaxLength),
                ],
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: l10n.checkInNoteHint,
                  filled: true,
                  fillColor: colorScheme.onSurface.withValues(alpha: 0.07),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        },
        const SizedBox(height: 20),
      ],
      SizedBox(
        height: 48,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: ForgeColors.forgeOrangeFill,
            foregroundColor: Colors.white,
          ),
          onPressed: provider.isSubmitting ? null : _send,
          child: provider.isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.checkInSend),
        ),
      ),
    ];
  }
}

/// A question answered by picking one of a few 44 px segments — a 1–5 rating
/// or yes/no — with a line beneath that explains the scale or says what's
/// missing.
class _ChoiceQuestion<T> extends StatelessWidget {
  final String question;

  /// Each choice's label, and a tooltip where the label alone is a bare number.
  final Map<T, (String, String?)> choices;
  final T? value;
  final String? help;
  final String? error;
  final ValueChanged<T> onChanged;

  const _ChoiceQuestion({
    required this.question,
    required this.choices,
    required this.value,
    this.help,
    required this.error,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final line = error ?? help;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          question,
          style: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SegmentedButton<T>(
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(0, 44)),
          ),
          segments: [
            for (final MapEntry(key: v, value: (label, tooltip)) in choices.entries)
              ButtonSegment<T>(value: v, label: Text(label), tooltip: tooltip),
          ],
          selected: {if (value != null) value as T},
          onSelectionChanged: (s) {
            if (s.isNotEmpty) onChanged(s.first);
          },
        ),
        if (line != null) ...[
          const SizedBox(height: 4),
          Text(
            line,
            style: TextStyle(
              fontSize: 12,
              color: error != null
                  ? ForgeColors.statusBadFor(Theme.of(context).brightness)
                  : colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// What the client sent, read-only.
class _Answers extends StatelessWidget {
  final CheckInSubmission? submission;
  final String trainer;

  const _Answers({required this.submission, required this.trainer});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = submission;
    if (s == null) return const SizedBox.shrink();
    final format = DisplayFormat.of(context);
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title: l10n.checkInYourAnswers),
          Text(l10n.checkInSentTo(trainer), style: muted),
          Text(
            l10n.checkInSubmittedOn(format.dayMonth(s.submittedAt.toLocal())),
            style: muted,
          ),
          const SizedBox(height: 12),
          CheckInAnswerRows(submission: s),
        ],
      ),
    );
  }
}
