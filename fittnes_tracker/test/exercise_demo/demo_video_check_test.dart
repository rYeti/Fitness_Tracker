import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

import 'demo_fakes.dart';

void main() {
  const caps = enabledCaps;

  group('checkDemoVideo', () {
    test('a small MP4 passes', () {
      expect(
        checkDemoVideo(mime: 'video/mp4', byteLength: 5 << 20, caps: caps),
        isNull,
      );
    });

    test('a MOV passes: it is what an iPhone records', () {
      expect(
        checkDemoVideo(
          mime: 'video/quicktime',
          byteLength: 5 << 20,
          caps: caps,
        ),
        isNull,
      );
    });

    test('anything else is refused', () {
      expect(
        checkDemoVideo(mime: 'video/webm', byteLength: 1000, caps: caps),
        DemoFailure.unsupportedType,
      );
    });

    test('the size limit is inclusive, one byte over is refused', () {
      expect(
        checkDemoVideo(
          mime: 'video/mp4',
          byteLength: caps.maxBytes,
          caps: caps,
        ),
        isNull,
      );
      expect(
        checkDemoVideo(
          mime: 'video/mp4',
          byteLength: caps.maxBytes + 1,
          caps: caps,
        ),
        DemoFailure.tooLarge,
      );
    });

    test('an empty file is refused', () {
      expect(
        checkDemoVideo(mime: 'video/mp4', byteLength: 0, caps: caps),
        DemoFailure.tooLarge,
      );
    });

    test('the duration limit is inclusive too', () {
      DemoVideoInfo of(int ms) =>
          DemoVideoInfo(duration: Duration(milliseconds: ms));
      expect(
        checkDemoVideo(
          mime: 'video/mp4',
          byteLength: 1000,
          caps: caps,
          info: of(30000),
        ),
        isNull,
      );
      expect(
        checkDemoVideo(
          mime: 'video/mp4',
          byteLength: 1000,
          caps: caps,
          info: of(30001),
        ),
        DemoFailure.tooLong,
      );
    });

    test('the type is checked before the duration is known', () {
      expect(
        checkDemoVideo(
          mime: 'video/webm',
          byteLength: 1000,
          caps: caps,
          info: null,
        ),
        DemoFailure.unsupportedType,
      );
    });
  });

  group('models', () {
    test(
      'capabilities read what the server sent and fail closed without it',
      () {
        final read = ExerciseMediaCapabilities.fromJson({
          'enabled': true,
          'maxBytes': 1000,
          'maxDurationSeconds': 10,
          'contentTypes': ['video/mp4'],
        });
        expect(read.enabled, isTrue);
        expect(read.maxBytes, 1000);
        expect(ExerciseMediaCapabilities.fromJson({}).enabled, isFalse);
        expect(ExerciseMediaCapabilities.disabled.enabled, isFalse);
      },
    );

    test('a video reads from the API\'s shape', () {
      final read = ExerciseMedia.fromJson({
        'id': 'm',
        'exerciseId': 'e',
        'contentType': 'video/quicktime',
        'byteLength': 100,
        'durationMs': 9000,
        'width': 1280,
        'height': 720,
        'cues': 'Brace.',
        'updatedAt': '2026-10-07T10:00:00Z',
      });
      expect(read.contentType, 'video/quicktime');
      expect(read.cues, 'Brace.');
      expect(read.updatedAt, DateTime.utc(2026, 10, 7, 10));
    });
  });
}
