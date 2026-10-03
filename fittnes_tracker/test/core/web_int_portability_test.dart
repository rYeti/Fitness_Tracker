import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The web build compiles Dart to JavaScript, where `<<` works on 32 bits:
/// `1 << 32` is 4294967296 on the VM and 0 in a browser. `SyncLease` used it
/// as `Random().nextInt(1 << 32)`, which throws on the web, so every sync run
/// in the web trainee app failed before its first request and was swallowed
/// as "no network". Every VM test passed, because the VM is not where it
/// breaks. See `docs/food-details-ui.md` §8.
void main() {
  test('nothing in lib shifts by 32 bits or more', () {
    final shift = RegExp(r'<<\s*(3[2-9]|[4-9]\d)\b');
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].split('//').first;
        if (shift.hasMatch(code)) offenders.add('${entity.path}:${i + 1}');
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'A shift of 32 or more is 0 on the web. Spell the constant out '
          '(0xFFFFFFFF) or use BigInt.',
    );
  });
}
