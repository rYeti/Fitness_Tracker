import 'package:flutter/material.dart';

/// An explicit, unticked-by-default consent: a checkbox with its full wording beside it.
///
/// One widget for every consent (health data at registration and in the gate, sharing
/// with a trainer), so the wording stays tappable as a whole and none of them is
/// pre-ticked or bundled with anything else. Art. 9(2)(a) GDPR asks for exactly this.
class ConsentCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  /// Shown under the text, in the error colour, when a submit was refused for lack of it.
  final String? errorText;

  const ConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            label,
            style: TextStyle(
              fontFamily: 'Exo 2',
              fontSize: 13,
              color: colors.onSurface,
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Text(
              errorText!,
              style: TextStyle(
                fontFamily: 'Exo 2',
                fontSize: 12,
                color: colors.error,
              ),
            ),
          ),
      ],
    );
  }
}
