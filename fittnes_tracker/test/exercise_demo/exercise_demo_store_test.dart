import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_store.dart';

import 'demo_fakes.dart';

void main() {
  late Directory dir;
  late ExerciseDemoStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('demo_store_test');
    store = ExerciseDemoStore(baseDir: () async => dir.path);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  final bytes = Uint8List.fromList([9, 8, 7]);

  test('a video put is found by its id, and its bytes are on disk', () async {
    expect(await store.pathFor('m-1'), isNull);

    await store.put('m-1', bytes);

    final path = await store.pathFor('m-1');
    expect(path, isNotNull);
    expect(await File(path!).readAsBytes(), bytes);
    expect(await store.pathFor('m-2'), isNull);
  });

  test('the list and the videos are still there after a restart', () async {
    await store.saveList([clientMedia(mediaId: 'm-1', cues: 'Brace')]);
    await store.put('m-1', bytes);

    final restarted = ExerciseDemoStore(baseDir: () async => dir.path);

    expect((await restarted.savedList()).single.cues, 'Brace');
    expect(await restarted.pathFor('m-1'), isNotNull);
  });

  test('saving a list deletes the videos it no longer names', () async {
    await store.saveList([
      clientMedia(mediaId: 'm-1'),
      clientMedia(mediaId: 'm-2', exerciseId: 'e2'),
    ]);
    await store.put('m-1', bytes);
    await store.put('m-2', bytes);
    final gone = (await store.pathFor('m-1'))!;

    await store.saveList([clientMedia(mediaId: 'm-2', exerciseId: 'e2')]);

    expect(await store.pathFor('m-1'), isNull);
    expect(await File(gone).exists(), isFalse);
    expect(await store.pathFor('m-2'), isNotNull);
  });

  test('a file that was written but never indexed is not "stored"', () async {
    // What a download that died before the index was updated leaves behind.
    await File('${dir.path}/m-9.mp4').writeAsBytes(bytes);

    expect(await store.pathFor('m-9'), isNull);
  });

  group('clear', () {
    test('forgets the list and keeps the videos, for a sign-in', () async {
      await store.saveList([clientMedia(mediaId: 'm-1')]);
      await store.put('m-1', bytes);

      await store.clear();

      expect(await store.savedList(), isEmpty);
      expect(await store.pathFor('m-1'), isNotNull);
      final restarted = ExerciseDemoStore(baseDir: () async => dir.path);
      expect(await restarted.savedList(), isEmpty);
      expect(await restarted.pathFor('m-1'), isNotNull);
    });

    test('wiping removes the videos and the list, for a sign-out', () async {
      await store.saveList([clientMedia(mediaId: 'm-1')]);
      await store.put('m-1', bytes);
      final file = (await store.pathFor('m-1'))!;

      await store.clear(wipeFiles: true);

      expect(await File(file).exists(), isFalse);
      expect(await store.pathFor('m-1'), isNull);
      expect(await store.savedList(), isEmpty);
      // And it still works afterwards.
      await store.put('m-2', bytes);
      expect(await store.pathFor('m-2'), isNotNull);
    });
  });

  test('a corrupt index is an empty store, not an error', () async {
    await File('${dir.path}/index.json').writeAsString('{ not json');

    expect(await store.savedList(), isEmpty);
    expect(await store.pathFor('m-1'), isNull);
    await store.put('m-1', bytes);
    expect(await store.pathFor('m-1'), isNotNull);
  });

  test(
    'where there is no storage (the web) every call is a quiet no-op',
    () async {
      final web = ExerciseDemoStore(baseDir: () async => null);

      await web.saveList([clientMedia()]);
      await web.put('m-1', bytes);
      await web.clear(wipeFiles: true);

      expect(await web.savedList(), isEmpty);
      expect(await web.pathFor('m-1'), isNull);
    },
  );

  test('an id cannot name a path outside the folder', () async {
    await store.put('../../escape', bytes);

    final path = (await store.pathFor('../../escape'))!;
    expect(path.startsWith(dir.path), isTrue);
    expect(path.substring(dir.path.length + 1).contains('/'), isFalse);
  });

  test('a call made while the index is still being read waits for it', () async {
    await store.saveList([clientMedia(mediaId: 'm-1')]);
    await store.put('m-1', bytes);

    // A fresh start: the first call begins the read, and the second must not
    // find the store empty (it used to) or be overwritten when the read lands.
    final restarted = ExerciseDemoStore(baseDir: () async => dir.path);
    final results = await Future.wait<Object?>([
      restarted.saveList([clientMedia(mediaId: 'm-1')]),
      restarted.pathFor('m-1'),
    ]);

    expect(results[1], isNotNull, reason: 'm-1 is stored');
    expect(await restarted.pathFor('m-1'), isNotNull);
    expect((await restarted.savedList()).single.mediaId, 'm-1');
  });
}
