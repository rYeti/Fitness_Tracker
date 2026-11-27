import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_licence.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/exercise_demo_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/trainer_licence_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/exercise_demo_editor.dart';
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

  });

  group('an attached demo', () {
    Future<_Rig> populated(WidgetTester tester) => _pump(
      tester,
      arrange:
          (rig) => rig.api.stored.add(
            media(exerciseId: _exercise, cues: 'Brace first.'),
          ),
    );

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

  });

}
