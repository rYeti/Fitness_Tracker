import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_labels.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// The client's answers, each beside the question as it was asked: a rating
/// out of five, a yes or no, and text (only when they wrote some). Shared by
/// the trainee's own read-only view and the coach's check-in card, so both
/// read the same words the same way.
class CheckInAnswerRows extends StatelessWidget {
  final CheckInSubmission submission;

  const CheckInAnswerRows({super.key, required this.submission});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final a in submission.answers)
          switch (a.question.kind) {
            CheckInQuestionKind.rating => _line(
              a.question.label(l10n),
              a.rating == null ? '—' : l10n.checkInRatingShort(a.rating!),
            ),
            CheckInQuestionKind.yesNo => _line(
              a.question.label(l10n),
              switch (a.yes) {
                true => l10n.checkInYes,
                false => l10n.checkInNo,
                null => '—',
              },
            ),
            CheckInQuestionKind.text when a.text?.isNotEmpty ?? false => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.question.label(l10n),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(a.text!),
                ],
              ),
            ),
            CheckInQuestionKind.text => const SizedBox.shrink(),
          },
      ],
    );
  }

  static Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label)),
        const SizedBox(width: 8),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
