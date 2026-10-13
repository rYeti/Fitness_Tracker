import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';

import 'licence_fakes.dart';

void main() {
  test(
    'load() tells nobody synchronously, but is already "loading" for the first frame',
    () async {
      final provider = TrainerLicenceProvider(
        repository: FakeTrainerLicenceRepository(current: licence()),
      );
      var notified = 0;
      provider.addListener(() => notified++);

      final loading = provider.load();

      // `LicenceScreen` and the dashboard start this from `initState`. A listener
      // told synchronously there is marked dirty while the framework is building.
      // The flag is already set, so that first build shows the skeleton.
      expect(notified, 0);
      expect(provider.isLoading, isTrue);

      await loading;
      expect(notified, greaterThan(0));
      expect(provider.isLoading, isFalse);
      expect(provider.licence, isNotNull);
    },
  );
}
