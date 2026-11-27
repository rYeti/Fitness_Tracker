import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_router.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/widgets/trainer_console_shell.dart';

void main() {
  test('every section has an address of its own', () {
    final segments = [
      for (final route in TrainerConsoleRoute.values) AppRouter.segmentFor(route),
    ];

    expect(segments.toSet(), hasLength(TrainerConsoleRoute.values.length));
    expect(AppRouter.segmentFor(TrainerConsoleRoute.programmes), 'programmes');
  });
}
