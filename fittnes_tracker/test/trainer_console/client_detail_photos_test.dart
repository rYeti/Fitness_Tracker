import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/widgets/app_widgets.dart';
import 'package:ForgeForm/feature/progress_photos/presentation/widgets/progress_photo_viewer.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../progress_photos/fakes.dart';
import 'fakes.dart';

/// Client Detail's progress-photos card: every state it can be in. The photos
/// are not a synced area, so the provider reads them with the rest and a
/// failing endpoint costs only this card.
void main() {
  group('the provider', () {
    test('loads the section with the rest, and a failing one costs only '
        'itself', () async {
      final repository = FakeTrainerConsoleRepository(nutrition: fakeNutrition())
        ..photos = photoList([photoJson('a', '2026-03-01T08:00:00Z')])
        ..throwOnPhotos = true;
      final provider = ClientDetailProvider(clientId: 'c1', repository: repository);

      await provider.load();

      expect(provider.photos, isNull);
      expect(provider.photosFailed, isTrue);
      expect(provider.workoutSummary, isNotNull, reason: 'the rest loaded');

      repository.throwOnPhotos = false;
      await provider.load(keepShown: true);

      expect(provider.photos!.photos, hasLength(1));
      expect(provider.photosFailed, isFalse);
    });

    test('a failed refresh keeps what was shown', () async {
      final repository = FakeTrainerConsoleRepository(nutrition: fakeNutrition())
        ..photos = photoList([photoJson('a', '2026-03-01T08:00:00Z')]);
      final provider = ClientDetailProvider(clientId: 'c1', repository: repository);
      await provider.load();

      repository.throwOnPhotos = true;
      await provider.load(keepShown: true);

      expect(provider.photos!.photos, hasLength(1));
      expect(provider.refreshFailed, isTrue);
    });
  });

  group('the card', () {
    Future<void> pump(
      WidgetTester tester,
      FakeTrainerConsoleRepository repository, {
      Size size = const Size(390, 3000),
      String locale = 'en',
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ClientDetailScreen(
            clientId: 'c1',
            clientName: 'Maya Chen',
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('populated: the latest few as thumbnails and the count of all; '
        'a tap opens the viewer without a delete', (tester) async {
      await pump(
        tester,
        FakeTrainerConsoleRepository(nutrition: fakeNutrition())
          ..photos = photoList([
            for (var i = 1; i <= 8; i++) photoJson('p$i', '2026-03-0${i}T08:00:00Z'),
          ]),
      );

      expect(find.text('Progress photos'), findsOneWidget);
      expect(find.text('8 photos'), findsOneWidget);
      expect(find.byType(ProgressPhotoThumbnail), findsNWidgets(6));

      await tester.tap(find.byType(ProgressPhotoThumbnail).first);
      await tester.pumpAndSettle();

      expect(find.byType(ProgressPhotoViewer), findsOneWidget);
      expect(find.text('Photo 1 of 8'), findsOneWidget, reason: 'all of them, not six');
      expect(find.byTooltip('Delete photo'), findsNothing, reason: "a client's photo is theirs to delete");
    });

    testWidgets('empty: a client with none', (tester) async {
      await pump(tester, FakeTrainerConsoleRepository(nutrition: fakeNutrition()));

      expect(find.text('No progress photos yet'), findsOneWidget);
      expect(find.text("This client hasn't added any progress photos yet."), findsOneWidget);
    });

    testWidgets('a server with no store says so and does not look empty', (tester) async {
      await pump(
        tester,
        FakeTrainerConsoleRepository(nutrition: fakeNutrition())
          ..photos = photoList([], enabled: false),
      );

      expect(find.textContaining("can't be stored on this server"), findsOneWidget);
      expect(find.text('No progress photos yet'), findsNothing);
    });

    testWidgets('error: its own card with its own retry, the rest of the '
        'picture still up', (tester) async {
      final repository = FakeTrainerConsoleRepository(nutrition: fakeNutrition())
        ..photos = photoList([photoJson('a', '2026-03-01T08:00:00Z')])
        ..throwOnPhotos = true;
      await pump(tester, repository);

      expect(find.text("Couldn't load progress photos"), findsOneWidget);
      expect(find.text('Not enough weight data'), findsOneWidget);

      repository.throwOnPhotos = false;
      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry').last);
      await tester.pumpAndSettle();

      expect(find.text("Couldn't load progress photos"), findsNothing);
      expect(find.byType(ProgressPhotoThumbnail), findsOneWidget);
    });

    testWidgets('the core reads failing is an error with a retry even when '
        'the photos came back', (tester) async {
      // Photos and measurements have cards of their own; they must not turn a
      // failed load of the client's training into empty cards and dashes.
      final repository = FakeTrainerConsoleRepository()
        ..throwOnWorkoutSummary = true
        ..throwOnNutrition = true
        ..photos = photoList([photoJson('a', '2026-03-01T08:00:00Z')]);
      await pump(tester, repository);

      expect(find.byType(ErrorStateView), findsOneWidget);
      expect(find.byType(ProgressPhotoThumbnail), findsNothing);
    });

    testWidgets('lays out at 360 dp in German', (tester) async {
      await pump(
        tester,
        FakeTrainerConsoleRepository(nutrition: fakeNutrition())
          ..photos = photoList([
            for (var i = 1; i <= 4; i++) photoJson('p$i', '2026-03-0${i}T08:00:00Z'),
          ]),
        size: const Size(360, 3000),
        locale: 'de',
      );

      expect(find.text('Fortschrittsfotos'), findsOneWidget);
      expect(find.text('4 Fotos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
