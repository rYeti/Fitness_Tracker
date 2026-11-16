import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_store.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/widgets/exercise_demo_sheet.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'demo_fakes.dart';

/// Stands in for the media_kit player, which a widget test has no native
/// library for. It records what it was asked to open, and can be told to fail.
class _PlayerProbe {
  final List<String> opened = [];
  final List<double> ratios = [];
  VoidCallback? fail;

  Widget build(
    BuildContext context,
    String source,
    double aspectRatio,
    VoidCallback onFailed,
  ) {
    opened.add(source);
    ratios.add(aspectRatio);
    fail = onFailed;
    return AspectRatio(aspectRatio: aspectRatio, child: Text('PLAYER $source'));
  }
}

Future<ClientDemoProvider> _pump(
  WidgetTester tester, {
  required FakeExerciseDemoApi api,
  required _PlayerProbe player,
  ClientExerciseMedia? media,
  Locale locale = const Locale('en'),
  ExerciseDemoStore? store,
}) async {
  final demos = ClientDemoProvider(api: api, store: store);
  addTearDown(demos.dispose);
  final shown = media ?? clientMedia(cues: 'Brace first, then lower slowly');

  await tester.pumpWidget(
    ChangeNotifierProvider<ClientDemoProvider>.value(
      value: demos,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder:
                (context) => Center(
                  child: FilledButton(
                    onPressed:
                        () => showExerciseDemoSheet(
                          context,
                          media: shown,
                          exerciseName: 'Back Squat',
                          playerBuilder: player.build,
                        ),
                    child: const Text('open'),
                  ),
                ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  return demos;
}

void main() {
  late FakeExerciseDemoApi api;
  late _PlayerProbe player;

  setUp(() {
    api = FakeExerciseDemoApi();
    player = _PlayerProbe();
  });

  group('the sheet', () {
    testWidgets('asks for an address, then plays that address', (tester) async {
      await _pump(tester, api: api, player: player);
      await tester.pumpAndSettle();

      expect(api.calls, ['url:media-1']);
      expect(player.opened, ['https://bucket.test/play/media-1']);
      expect(find.text('Back Squat'), findsOneWidget);
    });

    testWidgets('a video that is gone says so, and the list is read again', (
      tester,
    ) async {
      // Replaced, removed, or the relationship ended: the server answers 404
      // for all three, and the button that led here should go away.
      api.urlError = refusal(DemoFailure.notFound, status: 404);
      final demos = await _pump(tester, api: api, player: player);
      await tester.pumpAndSettle();

      expect(find.text('This demo is no longer available.'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(api.forMeCalls, 1, reason: 'asked for the list again');
      expect(demos.hasAny, isFalse);
    });

    testWidgets(
      'a player that cannot open the address gets one fresh address, then '
      'an error',
      (tester) async {
        // An address lives fifteen minutes; a sheet can outlive it.
        await _pump(tester, api: api, player: player);
        await tester.pumpAndSettle();
        expect(api.calls, ['url:media-1']);

        player.fail!();
        await tester.pumpAndSettle();
        expect(api.calls, [
          'url:media-1',
          'url:media-1',
        ], reason: 'the first failure asks for a new address');
        expect(player.opened, hasLength(2));

        player.fail!();
        await tester.pumpAndSettle();
        expect(api.calls, hasLength(2), reason: 'only once');
        expect(find.textContaining("Couldn't load the video"), findsOneWidget);
      },
    );

    group('a video already on the device', () {
      Future<ExerciseDemoStore> stored(WidgetTester tester) async {
        final dir =
            (await tester.runAsync(
              () => Directory.systemTemp.createTemp('sheet_store'),
            ))!;
        addTearDown(() => dir.deleteSync(recursive: true));
        final store = ExerciseDemoStore(baseDir: () async => dir.path);
        await tester.runAsync(
          () => store.put('media-1', Uint8List.fromList([1, 2, 3])),
        );
        return store;
      }

      testWidgets('is played from there, without asking for an address', (
        tester,
      ) async {
        final store = await stored(tester);
        await _pump(tester, api: api, player: player, store: store);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(api.calls, isEmpty, reason: 'works with no network at all');
        expect(player.opened.single, endsWith('media-1.mp4'));
        expect(player.opened.single, isNot(startsWith('http')));
      });

      testWidgets('that the player cannot open falls back to the address', (
        tester,
      ) async {
        final store = await stored(tester);
        await _pump(tester, api: api, player: player, store: store);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        player.fail!();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(api.calls, ['url:media-1']);
        expect(player.opened.last, 'https://bucket.test/play/media-1');
      });
    });

  });

  group('the button', () {
    Future<ClientDemoProvider?> pumpButton(
      WidgetTester tester, {
      ClientDemoProvider? demos,
      bool provide = true,
      bool compact = false,
      Locale locale = const Locale('en'),
      double width = 390,
    }) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final button = WatchDemoButton(
        serverId: 'ex-squat',
        exerciseName: 'Back Squat',
        compact: compact,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body:
                provide && demos != null
                    ? ChangeNotifierProvider<ClientDemoProvider>.value(
                      value: demos,
                      child: button,
                    )
                    : button,
          ),
        ),
      );
      return demos;
    }

    Future<ClientDemoProvider> withDemo({
      String exerciseId = 'ex-squat',
    }) async {
      final demos = ClientDemoProvider(api: api);
      addTearDown(demos.dispose);
      api.forMeList = [clientMedia(exerciseId: exerciseId)];
      await demos.refresh();
      return demos;
    }

    testWidgets('is nothing at all for an exercise with no demo', (
      tester,
    ) async {
      await pumpButton(tester, demos: await withDemo(exerciseId: 'ex-other'));
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('appears when the list arrives, and goes when it is emptied', (
      tester,
    ) async {
      final demos = ClientDemoProvider(api: api);
      addTearDown(demos.dispose);
      await pumpButton(tester, demos: demos);
      expect(find.byType(TextButton), findsNothing);

      api.forMeList = [clientMedia()];
      await demos.refresh();
      await tester.pump();
      expect(find.byType(TextButton), findsOneWidget);

      demos.clear();
      await tester.pump();
      expect(find.byType(TextButton), findsNothing);
    });

  });
}
