import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/chat/data/attachment_opener_io.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_open_outcome.dart';

/// The test host is a desktop (Linux), so this is the desktop branch for real:
/// a refused file returns before a temp file is written or the shell is asked.
void main() {
  for (final (name, mime) in [
    ('Lab\u202Efdp.exe', 'application/pdf'),
    ('plan.pdf${' ' * 60}.bat', 'application/pdf'),
    ('', 'application/x-bat'),
    ('setup', 'application/octet-stream'),
  ]) {
    test('a peer\'s "$name" ($mime) is refused, never launched', () async {
      final outcome = await openAttachmentExternally(
        bytes: Uint8List.fromList([1, 2, 3]),
        name: name,
        mime: mime,
        id: 'a',
      );
      expect(outcome, AttachmentOpenOutcome.refused);
    });
  }
}
