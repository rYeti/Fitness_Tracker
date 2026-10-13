import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// The client's three answers: energy and sleep out of five, and their note.
/// Shared by the trainee's own read-only view and the coach's check-in card, so
/// both read the same words the same way.
class CheckInAnswerRows extends StatelessWidget {
  final CheckInSubmission submission;

  const CheckInAnswerRows({super.key, required this.submission});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final note = submission.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _line(l10n.checkInEnergy, l10n.checkInRatingShort(submission.energy)),
        _line(l10n.checkInSleep, l10n.checkInRatingShort(submission.sleep)),
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l10n.checkInNote,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(note),
        ],
      ],
    );
  }

  static Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
