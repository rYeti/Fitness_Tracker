import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/exercise_demo_editor.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/licence_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../exercise_demo/demo_fakes.dart';
import 'licence_fakes.dart';

const _exercise = 'ex-squat';

/// Everything one editor test needs, so each test reads as the situation it describes.
class _Rig {
  _Rig({TrainerLicence? plan})
    : api = FakeExerciseDemoApi(),
      transfer = FakeTransfer(),
      picker = FakePicker(picked()),
      probe = FakeProbe(),
      plan = plan ?? licence();

  final FakeExerciseDemoApi api;
  final FakeTransfer transfer;
  final FakePicker picker;
  final FakeProbe probe;
  final TrainerLicence plan;
  late final ExerciseDemoProvider demos = ExerciseDemoProvider(
    api: api,
    transfer: transfer,
    picker: picker,
    probe: probe,
  );
}

Future<_Rig> _pump(
  WidgetTester tester, {
  TrainerLicence? plan,
  Locale locale = const Locale('en'),
  Size size = const Size(400, 1200),
  void Function(_Rig rig)? arrange,
  bool load = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final rig = _Rig(plan: plan);
  arrange?.call(rig);
  addTearDown(rig.demos.dispose);
  final licenceProvider = TrainerLicenceProvider(
    repository: FakeTrainerLicenceRepository(current: rig.plan),
  );
  await licenceProvider.load();
  if (load) await rig.demos.load();

  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<ExerciseDemoProvider>.value(value: rig.demos),
          ChangeNotifierProvider<TrainerLicenceProvider>.value(
            value: licenceProvider,
          ),
        ],
        child: Scaffold(
          body: ExerciseDemoEditor(
            exerciseId: _exercise,
            exerciseName: 'Back Squat',
            // The real player needs the native media library.
            previewBuilder:
                (context, source) => Container(
                  key: const Key('preview'),
                  height: 120,
                  alignment: Alignment.center,
                  child: Text(source),
                ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return rig;
}

/// Whether [finder]'s text sits on one line. Pessimistic: a widget test's glyphs
/// are about twice as wide as the real font's, so passing here means it fits;
/// failing here would prove nothing, which is why the long labels are checked
/// in a real browser instead (`e2e/tests/exercise-demo.spec.ts`).
bool _oneLine(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(
      baseOffset: 0,
      extentOffset: paragraph.text.toPlainText().length,
    ),
  );
  return boxes.map((b) => b.top.round()).toSet().length == 1;
}

void main() {
  group('the plan decides what is offered', () {
    testWidgets('the Free plan sees what it is missing, and where to get it', (
      tester,
    ) async {
      await _pump(tester, plan: freeLicence());

      expect(find.text('Demo videos come with a paid plan'), findsOneWidget);
      expect(find.text('See plans'), findsOneWidget);
      expect(find.text('Choose video'), findsNothing);
    });

    testWidgets('"See plans" opens the plan screen', (tester) async {
      await _pump(tester, plan: freeLicence());

      await tester.tap(find.text('See plans'));
      await tester.pumpAndSettle();

      expect(find.byType(LicenceScreen), findsOneWidget);
    });

    testWidgets('a lapsed plan can still see its demo and change nothing', (
      tester,
    ) async {
      await _pump(
        tester,
        plan: licence(status: LicenceStatus.canceled, isEntitled: false),
        arrange:
            (rig) => rig.api.stored.add(
              media(exerciseId: _exercise, cues: 'Brace.'),
            ),
      );

      expect(find.byKey(const Key('preview')), findsOneWidget);
      expect(find.textContaining('Your plan has lapsed'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Replace'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Remove'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('a paid plan offers the limits in plain words', (tester) async {
      await _pump(tester);

      expect(
        find.textContaining('MP4 or MOV, up to 30 s and 40.0 MB'),
        findsOneWidget,
      );
    });
  });

  group('states', () {
    testWidgets('nothing attached yet', (tester) async {
      await _pump(tester);

      expect(find.text('No demo yet'), findsOneWidget);
      expect(
        find.text('Shown to all your clients for this exercise.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Choose video'),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        find.text('Record video'),
        findsNothing,
        reason: 'a browser or desktop has no camera to offer',
      );
    });

    testWidgets('a phone can record as well', (tester) async {
      await _pump(tester, arrange: (rig) => rig.picker.canRecord = true);

      expect(find.text('Record video'), findsOneWidget);
    });

    testWidgets('choosing a video attaches it and shows it', (tester) async {
      final rig = await _pump(tester);

      await tester.tap(find.text('Choose video'));
      await tester.pumpAndSettle();

      expect(rig.api.stored, hasLength(1));
      expect(find.byKey(const Key('preview')), findsOneWidget);
      expect(find.text('Choose video'), findsNothing);
      expect(find.text('Replace'), findsOneWidget);
    });

    testWidgets('while it uploads: progress, and a way out', (tester) async {
      final rig = await _pump(
        tester,
        arrange: (rig) {
          rig.transfer.gate = Completer<void>();
          rig.transfer.progress = [(400, 1000)];
        },
      );

      await tester.tap(find.text('Choose video'));
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('Uploading… 40%'), findsOneWidget);
      expect(find.textContaining('squat.mp4'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0.4);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(
        find.text('No demo yet'),
        findsOneWidget,
        reason: 'cancelling is not an error',
      );
      expect(rig.api.stored, isEmpty);
    });

    testWidgets('a file that is too big says by how much, and offers another', (
      tester,
    ) async {
      await _pump(
        tester,
        arrange: (rig) => rig.picker.next = picked(length: 41 * 1024 * 1024),
      );

      await tester.tap(find.text('Choose video'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This video is 41.0 MB. Demos can be up to 40.0 MB. Export it at 1080p and 30 fps.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Retry'),
        findsNothing,
        reason: 'the same file would fail the same way',
      );
      expect(find.text('Choose video'), findsWidgets);
    });

    testWidgets('a video that is too long says how long', (tester) async {
      await _pump(
        tester,
        arrange: (rig) {
          rig.probe.result = const DemoVideoInfo(
            duration: Duration(seconds: 48),
          );
        },
      );

      await tester.tap(find.text('Choose video'));
      await tester.pumpAndSettle();

      expect(
        find.text('This video is 48 s long. Demos can be up to 30 s.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a file this device cannot play says how to export one that it can',
      (tester) async {
        await _pump(tester, arrange: (rig) => rig.probe.result = null);

        await tester.tap(find.text('Choose video'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Export it as MP4 (H.264)'), findsOneWidget);
      },
    );

    testWidgets('a dropped connection is retryable', (tester) async {
      final rig = await _pump(
        tester,
        arrange: (rig) => rig.transfer.errors.add(Exception('offline')),
      );

      await tester.tap(find.text('Choose video'));
      await tester.pumpAndSettle();
      expect(find.textContaining("The upload didn't finish"), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(rig.api.stored, hasLength(1));
      expect(find.textContaining("The upload didn't finish"), findsNothing);
    });

    testWidgets('the server having the feature off', (tester) async {
      await _pump(
        tester,
        arrange: (rig) => rig.api.caps = ExerciseMediaCapabilities.disabled,
      );

      expect(
        find.text("Demo videos aren't available right now."),
        findsOneWidget,
      );
      expect(find.text('Choose video'), findsNothing);
    });

    testWidgets(
      'a failed first load is an error with a retry, not a blank sheet',
      (tester) async {
        final rig = await _pump(
          tester,
          arrange: (rig) => rig.api.loadError = Exception('offline'),
        );
        expect(find.text("Couldn't load your demo videos."), findsOneWidget);

        rig.api.loadError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('No demo yet'), findsOneWidget);
      },
    );
  });

  group('an attached demo', () {
    Future<_Rig> populated(WidgetTester tester) => _pump(
      tester,
      arrange:
          (rig) => rig.api.stored.add(
            media(exerciseId: _exercise, cues: 'Brace first.'),
          ),
    );

    testWidgets('plays from a fresh address and shows its cues', (
      tester,
    ) async {
      await populated(tester);

      expect(find.text('https://bucket.test/play/media-1'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Brace first.'), findsOneWidget);
      expect(find.textContaining('12 s · 5.0 MB'), findsOneWidget);
    });

    testWidgets('cues are saved when the field loses focus', (tester) async {
      final rig = await populated(tester);

      await tester.enterText(find.byType(TextField), 'Chest up.');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(rig.api.calls, contains('cues:media-1:Chest up.'));
    });

    testWidgets('removing asks first', (tester) async {
      final rig = await populated(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Remove this demo?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(rig.api.stored, hasLength(1));
      expect(find.byKey(const Key('preview')), findsOneWidget);
    });

    testWidgets('and then removes it', (tester) async {
      final rig = await populated(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Remove'));
      await tester.pumpAndSettle();

      expect(rig.api.stored, isEmpty);
      expect(find.text('No demo yet'), findsOneWidget);
    });

    testWidgets('a removal that fails says so and keeps the demo', (
      tester,
    ) async {
      final rig = await populated(tester);
      rig.api.deleteError = Exception('offline');

      await tester.tap(find.widgetWithText(OutlinedButton, 'Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Remove'));
      await tester.pumpAndSettle();

      expect(find.text("Couldn't remove the demo. Try again."), findsOneWidget);
      expect(find.byKey(const Key('preview')), findsOneWidget);
    });

    testWidgets('a preview that cannot load offers to try again', (
      tester,
    ) async {
      final rig = await _pump(
        tester,
        arrange: (rig) {
          rig.api.stored.add(media(exerciseId: _exercise));
          rig.api.urlError = Exception('offline');
        },
      );
      expect(find.text("Couldn't load the preview."), findsOneWidget);

      rig.api.urlError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('preview')), findsOneWidget);
    });
  });

  group('in German, on a 360 dp phone', () {
    const de = Locale('de');
    const phone = Size(360, 1200);

    testWidgets('the empty state fits, and its labels stay on one line', (
      tester,
    ) async {
      await _pump(
        tester,
        locale: de,
        size: phone,
        arrange: (rig) => rig.picker.canRecord = true,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Noch kein Demo-Video'), findsOneWidget);
      expect(_oneLine(tester, find.text('Video auswählen')), isTrue);
      expect(_oneLine(tester, find.text('Video aufnehmen')), isTrue);
    });

    testWidgets('an attached demo fits, and its labels stay on one line', (
      tester,
    ) async {
      await _pump(
        tester,
        locale: de,
        size: phone,
        arrange: (rig) => rig.api.stored.add(media(exerciseId: _exercise)),
      );

      expect(tester.takeException(), isNull);
      expect(_oneLine(tester, find.text('Ersetzen')), isTrue);
      expect(_oneLine(tester, find.text('Entfernen')), isTrue);
      expect(
        find.textContaining('12 s · 5,0 MB'),
        findsOneWidget,
        reason: 'a decimal comma',
      );
    });

    testWidgets('the locked card fits', (tester) async {
      await _pump(tester, locale: de, size: phone, plan: freeLicence());

      expect(tester.takeException(), isNull);
      expect(_oneLine(tester, find.text('Tarife ansehen')), isTrue);
    });

    testWidgets('the longest error fits', (tester) async {
      await _pump(
        tester,
        locale: de,
        size: phone,
        arrange: (rig) => rig.probe.result = null,
      );

      await tester.tap(find.text('Video auswählen'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Maximale Kompatibilität'), findsOneWidget);
    });
  });
}
