import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_store.dart';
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

  group('on the device', () {
    late Directory dir;
    late ExerciseDemoStore store;
    late FakeTransfer transfer;
    late bool unmetered;
    late List<bool> asked;

    ClientDemoProvider build() => ClientDemoProvider(
      api: api,
      now: () => clock,
      store: store,
      transfer: transfer,
      isUnmetered: () async {
        asked.add(unmetered);
        return unmetered;
      },
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('client_demo_provider_test');
      store = ExerciseDemoStore(baseDir: () async => dir.path);
      transfer = FakeTransfer();
      unmetered = true;
      asked = [];
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('a phone that starts offline still has its buttons', () async {
      api.forMeList = [clientMedia(cues: 'Brace')];
      final first = build();
      addTearDown(first.dispose);
      await first.refresh();

      // Relaunched, with no network.
      api.forMeError = Exception('offline');
      final second = build();
      addTearDown(second.dispose);
      expect(second.hasAny, isFalse);
      await second.restore();

      expect(second.mediaFor('ex-squat')?.cues, 'Brace');
      await second.refresh();
      expect(
        second.mediaFor('ex-squat'),
        isNotNull,
        reason: 'still, after a failed read',
      );
    });

    test('what is restored never replaces what was read', () async {
      api.forMeList = [clientMedia(mediaId: 'old')];
      final first = build();
      addTearDown(first.dispose);
      await first.refresh();

      api.forMeList = [clientMedia(mediaId: 'new')];
      final second = build();
      addTearDown(second.dispose);
      await second.refresh();
      await second.restore();

      expect(second.mediaFor('ex-squat')?.mediaId, 'new');
    });

    test('a restore that finishes after a clear fills nothing', () async {
      api.forMeList = [clientMedia()];
      final first = build();
      addTearDown(first.dispose);
      await first.refresh();

      final second = build();
      addTearDown(second.dispose);
      final restoring = second.restore();
      await second.clear();
      await restoring;

      expect(second.hasAny, isFalse);
    });

    test('a read drops the stored videos the list no longer names', () async {
      api.forMeList = [clientMedia(mediaId: 'm-1')];
      final provider = build();
      addTearDown(provider.dispose);
      await provider.refresh();
      await provider.prefetch(['ex-squat']);
      expect(await provider.cachedPath('m-1'), isNotNull);

      api.forMeList = [clientMedia(mediaId: 'm-2')];
      await provider.refresh(force: true);

      expect(await provider.cachedPath('m-1'), isNull);
    });

    group('prefetch', () {
      Future<ClientDemoProvider> withTwo() async {
        api.forMeList = [
          clientMedia(exerciseId: 'e1', mediaId: 'm-1'),
          clientMedia(exerciseId: 'e2', mediaId: 'm-2'),
        ];
        final provider = build();
        addTearDown(provider.dispose);
        await provider.refresh();
        return provider;
      }

      test('on Wi-Fi downloads each missing demo, once', () async {
        final provider = await withTwo();

        await provider.prefetch(['e1', 'e2', 'e-with-no-demo', null]);

        expect(transfer.downloads.map((u) => u.path), [
          '/play/m-1',
          '/play/m-2',
        ]);
        expect(await provider.cachedPath('m-1'), isNotNull);
        expect(await provider.cachedPath('m-2'), isNotNull);

        await provider.prefetch(['e1', 'e2']);
        expect(transfer.downloads, hasLength(2), reason: 'already stored');
      });

      test('on mobile data downloads nothing', () async {
        final provider = await withTwo();
        unmetered = false;

        await provider.prefetch(['e1', 'e2']);

        expect(transfer.downloads, isEmpty);
        expect(
          api.calls.where((c) => c.startsWith('url:')),
          isEmpty,
          reason: 'not even an address is asked for',
        );
      });

      test(
        'stops where the phone leaves Wi-Fi, keeping what arrived',
        () async {
          final provider = await withTwo();
          transfer.onDownload = (_) async => unmetered = false;

          await provider.prefetch(['e1', 'e2']);

          expect(transfer.downloads, hasLength(1));
          expect(await provider.cachedPath('m-1'), isNotNull);
          expect(await provider.cachedPath('m-2'), isNull);
          expect(asked, [true, false], reason: 'asked again before the second');
        },
      );

      test('a failed download is silent and leaves nothing stored', () async {
        final provider = await withTwo();
        transfer.downloadError = Exception('connection reset');

        await provider.prefetch(['e1', 'e2']);

        expect(transfer.downloads, hasLength(1), reason: 'the queue stops');
        expect(await provider.cachedPath('m-1'), isNull);
      });

      test('a second call while one is running does nothing', () async {
        final provider = await withTwo();
        final gate = Completer<void>();
        transfer.onDownload = (_) => gate.future;

        final first = provider.prefetch(['e1']);
        await provider.prefetch(['e2']);
        gate.complete();
        await first;

        expect(transfer.downloads.map((u) => u.path), ['/play/m-1']);
      });

      test(
        'a sign-out during a download keeps its bytes off the disk',
        () async {
          final provider = await withTwo();
          final gate = Completer<void>();
          transfer.onDownload = (_) => gate.future;

          final running = provider.prefetch(['e1']);
          await Future<void>.delayed(Duration.zero);
          await provider.clear(wipeFiles: true);
          gate.complete();
          await running;

          expect(await provider.cachedPath('m-1'), isNull);
        },
      );

      test('with no store (the web) nothing is asked of anyone', () async {
        final provider = ClientDemoProvider(api: api, transfer: transfer);
        addTearDown(provider.dispose);
        api.forMeList = [clientMedia()];
        await provider.refresh();

        await provider.prefetch(['ex-squat']);

        expect(transfer.downloads, isEmpty);
        expect(await provider.cachedPath('media-1'), isNull);
      });
    });

    group('clear', () {
      test(
        'for a sign-in keeps the videos, for a sign-out wipes them',
        () async {
          api.forMeList = [clientMedia(mediaId: 'm-1')];
          final provider = build();
          addTearDown(provider.dispose);
          await provider.refresh();
          await provider.prefetch(['ex-squat']);

          await provider.clear();
          expect(await provider.cachedPath('m-1'), isNotNull);
          expect(provider.hasAny, isFalse);

          await provider.clear(wipeFiles: true);
          expect(await provider.cachedPath('m-1'), isNull);
        },
      );

      test('the next account does not inherit the saved list', () async {
        api.forMeList = [clientMedia()];
        final provider = build();
        addTearDown(provider.dispose);
        await provider.refresh();
        await provider.clear();

        final next = build();
        addTearDown(next.dispose);
        await next.restore();
        expect(next.hasAny, isFalse);
      });
    });
  });
}
