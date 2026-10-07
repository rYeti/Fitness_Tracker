import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/core/widgets/content_pane.dart';
import 'package:ForgeForm/core/widgets/forge_app_bar.dart';
import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_week_figures.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// The weekly check-in: the client's week already filled in, and three
/// questions. Once answered it shows what was sent. See
/// docs/trainer-weekly-check-in.md.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  int? _energy;
  int? _sleep;
  final _note = TextEditingController();

  /// Set once the user has tried to send, so an unanswered rating is called
  /// out then rather than on a form they have not touched.
  bool _triedToSend = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<CheckInProvider>();
    if (_energy == null || _sleep == null) {
      setState(() => _triedToSend = true);
      return;
    }
    final trainer = provider.current?.trainerName ?? '';
    final error = await provider.submit(
      energy: _energy!,
      sleep: _sleep!,
      note: _note.text,
      reminder: checkInReminderText(l10n),
    );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (error) {
          null => l10n.checkInSentTo(trainer.isEmpty ? l10n.coachChat : trainer),
          CheckInSubmitError.alreadySubmitted => l10n.checkInAlreadySent,
          CheckInSubmitError.weekClosed => l10n.checkInWeekClosed,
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
                ..._questions(context, provider),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _questions(BuildContext context, CheckInProvider provider) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return [
      _RatingQuestion(
        question: l10n.checkInEnergyQuestion,
        value: _energy,
        showError: _triedToSend && _energy == null,
        onChanged: (v) => setState(() => _energy = v),
      ),
      const SizedBox(height: 20),
      _RatingQuestion(
        question: l10n.checkInSleepQuestion,
        value: _sleep,
        showError: _triedToSend && _sleep == null,
        onChanged: (v) => setState(() => _sleep = v),
      ),
      const SizedBox(height: 20),
      Text(
        l10n.checkInNoteQuestion,
        style: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _note,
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
      const SizedBox(height: 16),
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

/// A 1–5 rating, five 44 px segments, with the scale spelled out beneath.
class _RatingQuestion extends StatelessWidget {
  final String question;
  final int? value;
  final bool showError;
  final ValueChanged<int> onChanged;

  const _RatingQuestion({
    required this.question,
    required this.value,
    required this.showError,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          question,
          style: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size(0, 44)),
          ),
          segments: [
            for (var r = CheckInLimits.minRating; r <= CheckInLimits.maxRating; r++)
              ButtonSegment<int>(
                value: r,
                label: Text('$r'),
                tooltip: l10n.checkInRatingSemantics(r),
              ),
          ],
          selected: {if (value != null) value!},
          onSelectionChanged: (s) {
            if (s.isNotEmpty) onChanged(s.first);
          },
        ),
        const SizedBox(height: 4),
        Text(
          showError ? l10n.checkInPickRating : l10n.checkInRatingScale,
          style: TextStyle(
            fontSize: 12,
            color: showError
                ? ForgeColors.statusBadFor(Theme.of(context).brightness)
                : colorScheme.onSurfaceVariant,
          ),
        ),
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
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(title: l10n.checkInYourAnswers),
          Text(
            l10n.checkInSentTo(trainer),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          Text(
            l10n.checkInSubmittedOn(format.dayMonth(s.submittedAt.toLocal())),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          _Line(label: l10n.checkInEnergy, value: l10n.checkInRatingShort(s.energy)),
          _Line(label: l10n.checkInSleep, value: l10n.checkInRatingShort(s.sleep)),
          if (s.note != null && s.note!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l10n.checkInNote, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(s.note!),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;

  const _Line({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [Text(label), Text(value, style: const TextStyle(fontWeight: FontWeight.w700))],
    ),
  );
}
