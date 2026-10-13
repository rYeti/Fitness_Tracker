import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/providers/progress_photo_provider.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/view/progress_photos_screen.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/widgets/progress_photo_viewer.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// The trainee's Progress photos screen: every state it can be in, the add
/// action only where it can work, a failed upload that can be retried, and the
/// viewer's delete behind a confirmation. Photos are never loaded in these
/// tests (the test binding refuses every image request), so the thumbnails
/// show what a photo shows when its bytes can't be fetched, and text is laid out
/// in the test font, which says nothing about whether a German date fits a
/// tile: `e2e/tests/text-wrap.spec.ts` measures that in a browser.
void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<ProgressPhotoProvider> open(
    WidgetTester tester,
    FakeProgressPhotoRepository repository, {
    String locale = 'en',
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final provider = ProgressPhotoProvider(
      repository: repository,
      prepare: (o, _) async => (image: o, thumbnail: o),
      now: () => DateTime.utc(2026, 10, 12, 9, 30),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        themeAnimationDuration: Duration.zero,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ProgressPhotosScreen(provider: provider),
      ),
    );
    await settle(tester);
    return provider;
  }

  FakeProgressPhotoRepository withPhotos([int n = 2]) =>
      FakeProgressPhotoRepository(
        photoList([
          for (var i = 0; i < n; i++)
            photoJson('p$i', '2026-0${n - i}-04T08:00:00Z'),
        ]),
      );

  group('empty', () {
    testWidgets('offers the first photo and says who can see it', (tester) async {
      await open(tester, FakeProgressPhotoRepository());

      expect(find.text('No progress photos yet'), findsOneWidget);
      expect(find.textContaining('Only you and your trainer'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add photo'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('on a server with no store there is nothing to add to', (tester) async {
      await open(
        tester,
        FakeProgressPhotoRepository(photoList([], enabled: false)),
      );

      expect(find.textContaining("can't be stored on this server"), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add photo'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
    });
  });

  group('loading and error', () {
    testWidgets('a skeleton while the first read is out, and no add action', (tester) async {
      final repository = FakeProgressPhotoRepository();
      final gate = Completer<void>();
      final slow = _Slow(repository, gate);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProgressPhotosScreen(provider: ProgressPhotoProvider(repository: slow)),
        ),
      );
      await tester.pump();

      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);

      gate.complete();
      await settle(tester);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
    });

    testWidgets('a failed read is an error with a retry, never "no photos"', (tester) async {
      final repository = FakeProgressPhotoRepository()
        ..listError = Exception('offline');
      await open(tester, repository);

      expect(find.text('No progress photos yet'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);

      repository.listError = null;
      await tester.tap(find.text('Retry'));
      await settle(tester);

      expect(find.text('Retry'), findsNothing);
      expect(find.text('No progress photos yet'), findsOneWidget);
    });
  });

  group('populated', () {
    testWidgets('a tile per photo, newest first, each with a name for a '
        'screen reader and a 44 px target', (tester) async {
      await open(tester, withPhotos());

      final tiles = find.byType(ProgressPhotoThumbnail);
      expect(tiles, findsNWidgets(2));
      expect(
        find.bySemanticsLabel('Progress photo from October 4, 2026. Open'),
        findsNothing,
        reason: 'dates are day-first in English, not the US spelling',
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Progress photo from 4 February 2026\. Open$')),
        findsOneWidget,
      );
      expect(tester.getSize(tiles.first).shortestSide, greaterThanOrEqualTo(44));
      // Newest first: p0 is Feb (n - i = 2), p1 is Jan.
      expect(tester.getTopLeft(tiles.first).dx, lessThan(tester.getTopLeft(tiles.last).dx));
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('opening a photo shows the viewer, and deleting it asks first', (tester) async {
      final repository = withPhotos();
      await open(tester, repository);

      await tester.tap(find.byType(ProgressPhotoThumbnail).first);
      await settle(tester);
      expect(find.text('Photo 1 of 2'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete photo'));
      await settle(tester);
      expect(find.textContaining('deletes the photo for good'), findsOneWidget);
      expect(repository.deletedIds, isEmpty);

      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await settle(tester);

      expect(repository.deletedIds, ['p0']);
      expect(find.text('Photo 1 of 1'), findsOneWidget);
    });

    testWidgets('cancelling the confirmation deletes nothing', (tester) async {
      final repository = withPhotos();
      await open(tester, repository);
      await tester.tap(find.byType(ProgressPhotoThumbnail).first);
      await settle(tester);

      await tester.tap(find.byTooltip('Delete photo'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settle(tester);

      expect(repository.deletedIds, isEmpty);
    });

    testWidgets('a delete the server did not confirm says so and keeps the photo', (tester) async {
      final repository = withPhotos()..deleteError = Exception('offline');
      await open(tester, repository);
      await tester.tap(find.byType(ProgressPhotoThumbnail).first);
      await settle(tester);

      await tester.tap(find.byTooltip('Delete photo'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await settle(tester);

      expect(find.text("Couldn't delete the photo. Try again."), findsOneWidget);
      expect(find.text('Photo 1 of 2'), findsOneWidget);
    });

    testWidgets('the last photo deleted closes the viewer', (tester) async {
      await open(tester, withPhotos(1));
      await tester.tap(find.byType(ProgressPhotoThumbnail));
      await settle(tester);

      await tester.tap(find.byTooltip('Delete photo'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(ProgressPhotoViewer), findsNothing);
      expect(find.text('No progress photos yet'), findsOneWidget);
    });

    testWidgets('the viewer pages with its arrows', (tester) async {
      await open(tester, withPhotos(3));
      await tester.tap(find.byType(ProgressPhotoThumbnail).first);
      await settle(tester);
      expect(find.text('Photo 1 of 3'), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_left)).onPressed, isNull);

      await tester.tap(find.byTooltip('Next photo'));
      await settle(tester);

      expect(find.text('Photo 2 of 3'), findsOneWidget);
    });
  });

  group('a photo on its way', () {
    testWidgets('shows as a tile while it uploads and gives way to the photo', (tester) async {
      final repository = withPhotos(1);
      final provider = await open(tester, repository);
      repository.addGate = Completer();

      final adding = provider.add(bytes);
      await settle(tester);
      expect(find.bySemanticsLabel('Uploading photo'), findsOneWidget);
      expect(find.byType(ProgressPhotoThumbnail), findsOneWidget);

      repository.addGate!.complete();
      await adding;
      await settle(tester);

      expect(find.bySemanticsLabel('Uploading photo'), findsNothing);
      expect(find.byType(ProgressPhotoThumbnail), findsNWidgets(2));
    });

    testWidgets('a failed upload says so and can be retried or removed, with '
        '44 px buttons', (tester) async {
      final repository = withPhotos(1)..addError = Exception('offline');
      final provider = await open(tester, repository);

      await provider.add(bytes);
      await settle(tester);

      expect(find.text('Upload failed'), findsOneWidget);
      expect(tester.getSize(find.byTooltip('Retry')).shortestSide, greaterThanOrEqualTo(44));
      expect(tester.getSize(find.byTooltip('Remove')).shortestSide, greaterThanOrEqualTo(44));

      repository.addError = null;
      await tester.tap(find.byTooltip('Retry'));
      await settle(tester);
      expect(find.text('Upload failed'), findsNothing);
      expect(repository.addedIds, hasLength(2));
      expect(repository.addedIds.toSet(), hasLength(1), reason: 'same id on the retry');
    });

    testWidgets('removing a failed upload takes its tile away', (tester) async {
      final repository = withPhotos(1)..addError = Exception('offline');
      final provider = await open(tester, repository);
      await provider.add(bytes);
      await settle(tester);

      await tester.tap(find.byTooltip('Remove'));
      await settle(tester);

      expect(find.text('Upload failed'), findsNothing);
    });
  });

  group('German at 360 dp', () {
    testWidgets('the states and tiles fit without overflow', (tester) async {
      final repository = withPhotos()..addError = Exception('offline');
      final provider = await open(
        tester,
        repository,
        locale: 'de',
        size: const Size(360, 640),
      );
      await provider.add(bytes);
      await settle(tester);

      expect(find.text('Upload fehlgeschlagen'), findsOneWidget);
      expect(find.byType(ProgressPhotoThumbnail), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the empty state in German names who can see the photos', (tester) async {
      await open(
        tester,
        FakeProgressPhotoRepository(),
        locale: 'de',
        size: const Size(360, 640),
      );

      expect(find.text('Noch keine Fortschrittsfotos'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Foto hinzufügen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// A repository whose first read waits for [gate].
class _Slow extends FakeProgressPhotoRepository {
  final FakeProgressPhotoRepository inner;
  final Completer<void> gate;

  _Slow(this.inner, this.gate);

  @override
  Future<ProgressPhotoList> list() async {
    await gate.future;
    return inner.list();
  }
}
