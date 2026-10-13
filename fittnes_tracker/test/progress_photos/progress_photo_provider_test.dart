import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/providers/progress_photo_provider.dart';

import 'fakes.dart';

/// The model and the trainee's provider: the list as the API sends it, and an
/// upload that can fail and be tried again under the same id.
void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  Future<PreparedPhoto?> prepare(Uint8List original, int max) async =>
      (image: original, thumbnail: original);

  ProgressPhotoProvider build(
    FakeProgressPhotoRepository repository, {
    PhotoPreparer? preparer,
  }) => ProgressPhotoProvider(
    repository: repository,
    prepare: preparer ?? prepare,
    now: () => DateTime.utc(2026, 10, 12, 9, 30),
  );

  group('the model', () {
    test('is newest first, a time with no zone is UTC and a malformed entry '
        'costs only itself', () {
      final list = ProgressPhotoList.fromJson({
        'enabled': true,
        'maxImageBytes': 100,
        'photos': [
          photoJson('old', '2026-01-02T08:00:00Z'),
          photoJson('new', '2026-03-04T08:00:00'), // no Z: still an instant
          {'id': 'no-date', 'url': 'https://x.test/a', 'thumbUrl': 'https://x.test/b'},
          photoJson('sentinel', '0001-01-01T00:00:00Z'),
        ],
      });

      expect(list.photos.map((p) => p.id), ['new', 'old']);
      expect(list.photos.first.takenAt, DateTime.utc(2026, 3, 4, 8));
      expect(list.photos.first.takenAt.isUtc, isTrue);
      expect(list.maxImageBytes, 100);
    });

    test('an answer without the flag is not enabled', () {
      expect(ProgressPhotoList.fromJson({'photos': []}).enabled, isFalse);
    });
  });

  group('reading', () {
    test('loads, and says so while it does', () async {
      final repository = FakeProgressPhotoRepository(
        photoList([photoJson('a', '2026-01-02T08:00:00Z')]),
      );
      final provider = build(repository);

      final loading = provider.load();
      expect(provider.isLoading, isTrue);
      await loading;

      expect(provider.isLoading, isFalse);
      expect(provider.hasError, isFalse);
      expect(provider.enabled, isTrue);
      expect(provider.photos.map((p) => p.id), ['a']);
    });

    test('a failed read is an error and not an empty list, and a retry '
        'recovers', () async {
      final repository = FakeProgressPhotoRepository()
        ..listError = Exception('offline');
      final provider = build(repository);

      await provider.load();
      expect(provider.hasError, isTrue);
      expect(provider.photos, isEmpty);

      repository.listError = null;
      await provider.load();
      expect(provider.hasError, isFalse);
    });

    test('a failed refresh keeps what was shown', () async {
      final repository = FakeProgressPhotoRepository(
        photoList([photoJson('a', '2026-01-02T08:00:00Z')]),
      );
      final provider = build(repository);
      await provider.load();

      repository.listError = Exception('offline');
      await provider.load(keepShown: true);

      expect(provider.hasError, isFalse);
      expect(provider.photos, hasLength(1));
      expect(provider.refreshFailed, isTrue);
    });

    test('a store that is off is enabled false and nothing to add', () async {
      final provider = build(
        FakeProgressPhotoRepository(photoList([], enabled: false)),
      );

      await provider.load();

      expect(provider.enabled, isFalse);
    });
  });

  group('adding', () {
    test('uploads, reads the list again, and drops the pending tile only '
        'after the photo is in it', () async {
      final repository = FakeProgressPhotoRepository();
      final provider = build(repository);
      await provider.load();
      repository.addGate = Completer();

      final adding = provider.add(bytes);
      await Future<void>.delayed(Duration.zero);
      expect(provider.pending, hasLength(1));
      expect(provider.pending.single.failed, isFalse);

      repository.addGate!.complete();
      expect(await adding, PhotoAddResult.added);

      expect(provider.pending, isEmpty);
      expect(provider.photos.map((p) => p.id), repository.addedIds);
      expect(provider.photos.single.takenAt, DateTime.utc(2026, 10, 12, 9, 30));
    });

    test('a photo whose create landed stays on the grid when the list cannot '
        'be read afterwards', () async {
      final repository = FakeProgressPhotoRepository();
      final provider = build(repository);
      await provider.load();
      repository.listError = Exception('offline');

      expect(await provider.add(bytes), PhotoAddResult.added);

      expect(provider.photos.map((p) => p.id), repository.addedIds);
      expect(provider.pending, isEmpty);
    });

    test('a failed upload stays as a tile, and a retry sends the same id',
        () async {
      final repository = FakeProgressPhotoRepository()
        ..addError = Exception('offline');
      final provider = build(repository);
      await provider.load();

      expect(await provider.add(bytes), PhotoAddResult.failed);
      final tile = provider.pending.single;
      expect(tile.failed, isTrue);
      expect(provider.photos, isEmpty);

      repository.addError = null;
      expect(await provider.retryUpload(tile), PhotoAddResult.added);

      expect(repository.addedIds, [tile.id, tile.id]);
      expect(provider.photos, hasLength(1));
      expect(provider.pending, isEmpty);
    });

    test('a failed upload can be discarded', () async {
      final repository = FakeProgressPhotoRepository()
        ..addError = Exception('offline');
      final provider = build(repository);
      await provider.load();
      await provider.add(bytes);

      provider.discard(provider.pending.single);

      expect(provider.pending, isEmpty);
    });

    test('a photo that cannot be made to fit is refused before anything is '
        'sent', () async {
      final repository = FakeProgressPhotoRepository();
      final provider = build(repository, preparer: (_, __) async => null);
      await provider.load();

      expect(await provider.add(bytes), PhotoAddResult.tooLarge);

      expect(repository.addedIds, isEmpty);
      expect(provider.pending, isEmpty);
    });

    test('the cap handed to the preparer is the server\'s', () async {
      int? seen;
      final provider = build(
        FakeProgressPhotoRepository(),
        preparer: (o, max) async {
          seen = max;
          return (image: o, thumbnail: o);
        },
      );
      await provider.load();

      await provider.add(bytes);

      expect(seen, 8 * 1024 * 1024);
    });

    test('leaving the screen mid-upload does not throw', () async {
      final repository = FakeProgressPhotoRepository();
      final provider = build(repository);
      await provider.load();
      repository.addGate = Completer();

      final adding = provider.add(bytes);
      await Future<void>.delayed(Duration.zero);
      provider.dispose();
      repository.addGate!.complete();

      expect(await adding, PhotoAddResult.added);
    });
  });

  group('deleting', () {
    Future<(ProgressPhotoProvider, FakeProgressPhotoRepository)> two() async {
      final repository = FakeProgressPhotoRepository(
        photoList([
          photoJson('a', '2026-01-02T08:00:00Z'),
          photoJson('b', '2026-03-04T08:00:00Z'),
        ]),
      );
      final provider = build(repository);
      await provider.load();
      return (provider, repository);
    }

    test('removes the photo once the server confirms', () async {
      final (provider, repository) = await two();

      expect(await provider.delete(provider.photos.first), isTrue);

      expect(repository.deletedIds, ['b']);
      expect(provider.photos.map((p) => p.id), ['a']);
    });

    test('a failure changes nothing and says so', () async {
      final (provider, repository) = await two();
      repository.deleteError = Exception('offline');

      expect(await provider.delete(provider.photos.first), isFalse);

      expect(provider.photos, hasLength(2));
    });

    test('a 404 is a delete whose answer was lost, not a failure', () async {
      final (provider, repository) = await two();
      repository.deleteError = DioException(
        requestOptions: RequestOptions(path: 'x'),
        response: Response(
          requestOptions: RequestOptions(path: 'x'),
          statusCode: 404,
        ),
      );

      expect(await provider.delete(provider.photos.first), isTrue);
      expect(provider.photos.map((p) => p.id), ['a']);
    });
  });
}
