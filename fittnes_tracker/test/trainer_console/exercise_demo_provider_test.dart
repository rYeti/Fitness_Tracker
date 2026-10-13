import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';

import '../exercise_demo/demo_fakes.dart';

void main() {
  late FakeExerciseDemoApi api;
  late FakeTransfer transfer;
  late FakePicker picker;
  late FakeProbe probe;
  late ExerciseDemoProvider demos;

  const exercise = 'ex-squat';

  setUp(() {
    api = FakeExerciseDemoApi();
    transfer = FakeTransfer();
    picker = FakePicker(picked());
    probe = FakeProbe();
    demos = ExerciseDemoProvider(
      api: api,
      transfer: transfer,
      picker: picker,
      probe: probe,
    );
  });

  tearDown(() => demos.dispose());

  Future<void> loaded() async {
    await demos.load();
  }

  group('loading', () {
    test('says nothing is possible until the server has said so', () {
      expect(demos.isLoaded, isFalse);
      expect(demos.capabilities.enabled, isFalse);
    });

    test(
      'reads what the server accepts and what the trainer already has',
      () async {
        api.stored.add(media(exerciseId: exercise));

        await loaded();

        expect(demos.isLoaded, isTrue);
        expect(demos.capabilities.enabled, isTrue);
        expect(demos.mediaFor(exercise)!.id, 'media-1');
        expect(demos.mediaFor('ex-other'), isNull);
      },
    );

    test(
      'a failed load keeps what was loaded and recovers on the next',
      () async {
        api.stored.add(media(exerciseId: exercise));
        await loaded();

        api.loadError = Exception('offline');
        await demos.load();
        expect(demos.loadFailed, isTrue);
        expect(
          demos.mediaFor(exercise),
          isNotNull,
          reason: 'a refresh must not empty a populated screen',
        );

        api.loadError = null;
        await demos.load();
        expect(demos.loadFailed, isFalse);
      },
    );

    test(
      'a load tells nobody synchronously, so starting one in initState is safe',
      () async {
        var notified = 0;
        demos.addListener(() => notified++);

        final loading = demos.load();

        // Mid-build, a listener told at once is marked dirty during the build.
        expect(notified, 0);
        expect(demos.isLoading, isTrue);
        await loading;
        expect(notified, greaterThan(0));
      },
    );

    test('two loads at once are one read', () async {
      api.loadGate = Completer<void>();

      final a = demos.load();
      final b = demos.load();
      api.loadGate!.complete();
      await Future.wait([a, b]);

      expect(api.calls.where((c) => c == 'capabilities'), hasLength(1));
    });
  });

  group('attaching', () {
    setUp(() async => loaded());

    test('checks, mints, uploads and confirms, in that order', () async {
      await demos.choose(exercise);

      expect(probe.probes, 1);
      expect(api.calls.skip(2).map((c) => c.split(':').first), [
        'mint',
        'confirm',
      ]);
      expect(transfer.puts, hasLength(1));
      expect(demos.mediaFor(exercise), isNotNull);
      expect(demos.uploadFor(exercise).phase, DemoUploadPhase.idle);
    });

    test(
      'sends the file the trainer picked, to the address the server minted',
      () async {
        picker.next = picked(length: 7 * 1024 * 1024, mime: 'video/quicktime');

        await demos.choose(exercise);

        final mint = api.mints.single;
        expect(mint['byteLength'], 7 * 1024 * 1024);
        expect(mint['contentType'], 'video/quicktime');
        expect(mint['durationMs'], 12000);
        expect(mint['width'], 1920);
        expect(
          transfer.puts.single['url'],
          'https://bucket.test/exercise-media/${mint['id']}',
        );
        expect(transfer.puts.single['contentType'], 'video/quicktime');
        expect(transfer.puts.single['length'], 7 * 1024 * 1024);
      },
    );

    test(
      'a player that cannot say the picture size gets a 16:9 placeholder',
      () async {
        probe.result = const DemoVideoInfo(duration: Duration(seconds: 8));

        await demos.choose(exercise);

        expect(api.mints.single['width'], 1280);
        expect(api.mints.single['height'], 720);
      },
    );

    test('reports progress in steps, not every callback', () async {
      transfer.progress = [(10, 1000), (11, 1000), (500, 1000), (1000, 1000)];
      final seen = <double>[];
      demos.addListener(() {
        final p = demos.uploadFor(exercise).progress;
        if (p != null && (seen.isEmpty || seen.last != p)) seen.add(p);
      });

      await demos.choose(exercise);

      // 1% and 1.1% are under the 2% step from where it started, so neither is
      // worth rebuilding every listener for; 50% and completion are.
      expect(seen, [0.0, 0.5, 1.0]);
    });

    test('backing out of the picker does nothing at all', () async {
      picker.next = null;

      await demos.choose(exercise);

      expect(api.calls.where((c) => c.startsWith('mint')), isEmpty);
      expect(demos.uploadFor(exercise).phase, DemoUploadPhase.idle);
    });

    test(
      'a replacement leaves the live video in place until it is confirmed',
      () async {
        api.stored.add(
          media(id: 'old', exerciseId: exercise, cues: 'Brace first.'),
        );
        await demos.load();
        final gate = Completer<void>();
        transfer.gate = gate;

        final replacing = demos.choose(exercise);
        await pumpEventQueue();
        expect(demos.mediaFor(exercise)!.id, 'old');
        expect(demos.uploadFor(exercise).phase, DemoUploadPhase.uploading);

        gate.complete();
        await replacing;
        expect(demos.mediaFor(exercise)!.id, isNot('old'));
        // The cues the trainer wrote carry over to the new file.
        expect(api.mints.single['cues'], 'Brace first.');
      },
    );

    test('asking again while one is running does not start a second', () async {
      transfer.gate = Completer<void>();

      final first = demos.choose(exercise);
      await pumpEventQueue();
      await demos.choose(exercise);

      expect(api.mints, hasLength(1));
      transfer.gate!.complete();
      await first;
    });

    test('two exercises keep their own state', () async {
      transfer.gate = Completer<void>();
      final first = demos.choose('ex-a');
      await pumpEventQueue();

      expect(demos.uploadFor('ex-a').isBusy, isTrue);
      expect(demos.uploadFor('ex-b').phase, DemoUploadPhase.idle);

      transfer.gate!.complete();
      await first;
    });
  });

  group('refused before anything is sent', () {
    setUp(() async => loaded());

    test('a file over the size limit', () async {
      picker.next = picked(length: 41 * 1024 * 1024);

      await demos.choose(exercise);

      expect(demos.uploadFor(exercise).failure, DemoFailure.tooLarge);
      expect(demos.uploadFor(exercise).picked!.length, 41 * 1024 * 1024);
      expect(
        probe.probes,
        0,
        reason: 'no player is started for a file that cannot be used',
      );
      expect(api.mints, isEmpty);
    });

    test('a file that is not an MP4 or a MOV', () async {
      picker.next = picked(name: 'clip.webm', mime: 'video/webm');

      await demos.choose(exercise);

      expect(demos.uploadFor(exercise).failure, DemoFailure.unsupportedType);
      expect(api.mints, isEmpty);
    });

    test('a file this device cannot play', () async {
      probe.result = null;

      await demos.choose(exercise);

      expect(demos.uploadFor(exercise).failure, DemoFailure.unplayable);
      expect(api.mints, isEmpty);
    });

    test('a file that is too long, remembering how long', () async {
      probe.result = const DemoVideoInfo(
        duration: Duration(seconds: 48),
        width: 1920,
        height: 1080,
      );

      await demos.choose(exercise);

      final state = demos.uploadFor(exercise);
      expect(state.failure, DemoFailure.tooLong);
      expect(state.info!.duration.inSeconds, 48);
      expect(api.mints, isEmpty);
    });

    test('a server that has the feature off', () async {
      api.caps = ExerciseMediaCapabilities.disabled;
      await demos.load();

      expect(demos.capabilities.enabled, isFalse);
    });
  });

  group('when the server refuses', () {
    setUp(() async => loaded());

    test('a lapsed plan, with nothing uploaded', () async {
      api.mintErrors.add(refusal(DemoFailure.licenceLapsed, status: 402));

      await demos.choose(exercise);

      expect(demos.uploadFor(exercise).failure, DemoFailure.licenceLapsed);
      expect(transfer.puts, isEmpty);
    });

    test('a plan without demo videos', () async {
      api.mintErrors.add(refusal(DemoFailure.paidPlanRequired, status: 403));

      await demos.choose(exercise);

      expect(demos.uploadFor(exercise).failure, DemoFailure.paidPlanRequired);
    });

    test('an id that is taken is replaced with a fresh one, once', () async {
      api.mintErrors.add(
        refusal(DemoFailure.uploadFailed, status: 409, code: 'id_in_use'),
      );

      await demos.choose(exercise);

      expect(api.mints, hasLength(2));
      expect(api.mints[0]['id'], isNot(api.mints[1]['id']));
      expect(demos.mediaFor(exercise), isNotNull);
    });
  });

  group('when the upload goes wrong', () {
    setUp(() async => loaded());

    test(
      'a failed PUT is a retryable failure, and the retry is the same row',
      () async {
        transfer.errors.add(
          DioException(
            requestOptions: RequestOptions(path: 'x'),
            type: DioExceptionType.connectionError,
          ),
        );

        await demos.choose(exercise);
        expect(demos.uploadFor(exercise).failure, DemoFailure.uploadFailed);
        expect(demos.mediaFor(exercise), isNull);

        await demos.retry(exercise);

        expect(demos.mediaFor(exercise), isNotNull);
        expect(api.mints, hasLength(2));
        expect(
          api.mints[0]['id'],
          api.mints[1]['id'],
          reason: 'a retry overwrites the same object',
        );
        expect(probe.probes, 1, reason: 'the file was already looked at');
      },
    );

    test(
      'the server finding nothing at confirm sends the file once more',
      () async {
        api.confirmErrors.add(
          refusal(
            DemoFailure.uploadFailed,
            status: 409,
            code: 'upload_missing',
          ),
        );

        await demos.choose(exercise);

        expect(transfer.puts, hasLength(2));
        expect(demos.mediaFor(exercise), isNotNull);
      },
    );

    test('but only once', () async {
      api.confirmErrors
        ..add(
          refusal(
            DemoFailure.uploadFailed,
            status: 409,
            code: 'upload_missing',
          ),
        )
        ..add(
          refusal(
            DemoFailure.uploadFailed,
            status: 409,
            code: 'upload_missing',
          ),
        );

      await demos.choose(exercise);

      expect(transfer.puts, hasLength(2));
      expect(demos.uploadFor(exercise).failure, DemoFailure.uploadFailed);
      expect(demos.mediaFor(exercise), isNull);
    });

    test(
      'cancelling is not a failure and changes nothing the trainer had',
      () async {
        api.stored.add(media(id: 'old', exerciseId: exercise));
        await demos.load();
        transfer.gate = Completer<void>();

        final upload = demos.choose(exercise);
        await pumpEventQueue();
        demos.cancel(exercise);
        await upload;

        expect(demos.uploadFor(exercise).phase, DemoUploadPhase.idle);
        expect(demos.uploadFor(exercise).failure, isNull);
        expect(demos.mediaFor(exercise)!.id, 'old');
        expect(api.calls.where((c) => c.startsWith('confirm')), isEmpty);
      },
    );

    test('dismissing a failure forgets the attempt', () async {
      picker.next = picked(length: 41 * 1024 * 1024);
      await demos.choose(exercise);

      demos.dismissFailure(exercise);

      expect(demos.uploadFor(exercise).phase, DemoUploadPhase.idle);
    });
  });

  group('the rest of the editor', () {
    setUp(() async {
      api.stored.add(media(exerciseId: exercise, cues: 'Brace.'));
      await loaded();
    });

    test('saves cues, trimmed', () async {
      expect(await demos.setCues(exercise, '  Chest up.  '), isNull);
      expect(demos.mediaFor(exercise)!.cues, 'Chest up.');
    });

    test('blank cues are cleared, not saved as spaces', () async {
      expect(await demos.setCues(exercise, '   '), isNull);
      expect(demos.mediaFor(exercise)!.cues, isNull);
    });

    test('unchanged cues send nothing', () async {
      await demos.setCues(exercise, 'Brace.');

      expect(api.calls.where((c) => c.startsWith('cues')), isEmpty);
    });

    test(
      'a cues failure is reported and the text on the server stays as it was',
      () async {
        api.setCuesError = Exception('offline');

        expect(
          await demos.setCues(exercise, 'New'),
          DemoFailure.saveCuesFailed,
        );
        expect(demos.mediaFor(exercise)!.cues, 'Brace.');
      },
    );

    test('a lapsed plan on cues is the plan, not "could not save"', () async {
      api.setCuesError = refusal(DemoFailure.licenceLapsed, status: 402);

      expect(await demos.setCues(exercise, 'New'), DemoFailure.licenceLapsed);
    });

    test('removes the demo', () async {
      expect(await demos.remove(exercise), isNull);
      expect(demos.mediaFor(exercise), isNull);
    });

    test('a failed removal keeps the demo and says so', () async {
      api.deleteError = Exception('offline');

      expect(await demos.remove(exercise), DemoFailure.removeFailed);
      expect(demos.mediaFor(exercise), isNotNull);
    });

    test('asks for a fresh address to preview it', () async {
      final url = await demos.previewUrl(exercise);

      expect(url.url.toString(), 'https://bucket.test/play/media-1');
    });
  });
}
