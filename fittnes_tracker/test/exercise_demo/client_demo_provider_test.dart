import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';

import 'demo_fakes.dart';

void main() {
  late FakeExerciseDemoApi api;
  late DateTime clock;
  late ClientDemoProvider provider;

  setUp(() {
    api = FakeExerciseDemoApi();
    clock = DateTime.utc(2026, 10, 12, 9);
    provider = ClientDemoProvider(api: api, now: () => clock);
  });

  tearDown(() => provider.dispose());

  test(
    'reads the list and finds a demo by the exercise\'s server id',
    () async {
      api.forMeList = [clientMedia(exerciseId: 'ex-squat', cues: 'Brace')];
      await provider.refresh();

      expect(provider.mediaFor('ex-squat')?.cues, 'Brace');
      expect(provider.mediaFor('ex-other'), isNull);
      expect(provider.mediaFor(null), isNull);
      expect(provider.hasAny, isTrue);
    },
  );

  test('notifies once the list has arrived, not before', () async {
    api.forMeGate = Completer();
    var notified = 0;
    provider.addListener(() => notified++);

    final read = provider.refresh();
    expect(notified, 0);

    api.forMeGate!.complete();
    await read;
    expect(notified, 1);
  });

  test('asks again only after the interval, unless forced', () async {
    await provider.refresh();
    await provider.refresh();
    expect(api.forMeCalls, 1, reason: 'inside ten minutes');

    clock = clock.add(const Duration(minutes: 9));
    await provider.refresh();
    expect(api.forMeCalls, 1);

    clock = clock.add(const Duration(minutes: 2));
    await provider.refresh();
    expect(api.forMeCalls, 2, reason: 'eleven minutes on');

    await provider.refresh(force: true);
    expect(api.forMeCalls, 3);
  });

  test('a read made while one is in flight joins it', () async {
    api.forMeGate = Completer();
    final a = provider.refresh();
    final b = provider.refresh(force: true);
    expect(api.forMeCalls, 1);

    api.forMeGate!.complete();
    await Future.wait([a, b]);
    expect(api.forMeCalls, 1);
  });

  test('a removed demo is gone after the next read', () async {
    api.forMeList = [clientMedia()];
    await provider.refresh();
    expect(provider.hasAny, isTrue);

    api.forMeList = [];
    await provider.refresh(force: true);
    expect(provider.hasAny, isFalse);
  });

  group('a failed read', () {
    test('keeps the list the trainee already has, and says nothing', () async {
      api.forMeList = [clientMedia()];
      await provider.refresh();

      api.forMeError = Exception('offline');
      var notified = 0;
      provider.addListener(() => notified++);
      await provider.refresh(force: true);

      expect(provider.mediaFor('ex-squat'), isNotNull);
      expect(notified, 0);
    });

    test(
      'does not start the interval, so the next screen asks again',
      () async {
        api.forMeError = Exception('offline');
        await provider.refresh();
        expect(api.forMeCalls, 1);

        api.forMeError = null;
        api.forMeList = [clientMedia()];
        await provider.refresh();
        expect(api.forMeCalls, 2);
        expect(provider.hasAny, isTrue);
      },
    );
  });

  group('clear', () {
    test('forgets the list, so another account never inherits it', () async {
      api.forMeList = [clientMedia()];
      await provider.refresh();

      provider.clear();
      expect(provider.hasAny, isFalse);
      expect(provider.mediaFor('ex-squat'), isNull);
    });

    test('forgets the interval too: the next account reads at once', () async {
      await provider.refresh();
      provider.clear();
      await provider.refresh();
      expect(api.forMeCalls, 2);
    });

    test('a read that was under way for the old account is dropped', () async {
      api.forMeList = [clientMedia(exerciseId: 'previous-trainers')];
      api.forMeGate = Completer();
      final read = provider.refresh();

      provider.clear();
      api.forMeGate!.complete();
      await read;

      expect(provider.hasAny, isFalse);
    });

    test('is silent when there was nothing to forget', () {
      var notified = 0;
      provider.addListener(() => notified++);
      provider.clear();
      expect(notified, 0);
    });
  });

  test('asks the server for a playable address by the media id', () async {
    final url = await provider.urlFor('media-9');
    expect(api.calls, ['url:media-9']);
    expect(url.url.toString(), contains('media-9'));
  });
}
