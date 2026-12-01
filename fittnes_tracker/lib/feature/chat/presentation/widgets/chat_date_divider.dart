import 'package:flutter/material.dart';

import 'package:ForgeForm/core/utils/display_format.dart';
import 'package:ForgeForm/feature/chat/domain/chat_timestamps.dart';

/// Day separator between runs of messages.
class ChatDateDivider extends StatelessWidget {
  final DateTime date;

  const ChatDateDivider({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Semantics(
          header: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              ChatTimestamps.dayLabel(date, DisplayFormat.of(context)),
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Whether a divider belongs between [previous] and [next].
  static bool needed(DateTime? previous, DateTime next) =>
      ChatTimestamps.crossesDay(previous, next);
}
