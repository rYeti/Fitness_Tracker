import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/feature/exercise_demo/presentation/providers/client_demo_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/exercise_list_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../exercise_demo/demo_fakes.dart';

void main() {
  late AppDatabase db;
  late FakeExerciseDemoApi api;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    api = FakeExerciseDemoApi();
  });

  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester, {ClientDemoProvider? demos}) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          if (demos != null)
            ChangeNotifierProvider<ClientDemoProvider>.value(value: demos),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: ExerciseListView()),
        ),
      ),
    );
    for (var i = 0; i < 20 && find.text('Back Squat').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  Future<List<ExerciseTableData>> twoExercises() async {
    for (final name in ['Back Squat', 'Bench Press']) {
      await db
          .into(db.exerciseTable)
          .insert(
            ExerciseTableCompanion.insert(
              name: name,
              type: 0,
              targetMuscleGroups: '[]',
            ),
          );
    }
    return (db.select(db.exerciseTable)
      ..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  }

  testWidgets('only the exercise with a demo gets the play icon, and it asks '
      'for the list when it opens', (tester) async {
    final rows = (await tester.runAsync(twoExercises))!;
    api.forMeList = [clientMedia(exerciseId: rows.first.serverId!)];
    final demos = ClientDemoProvider(api: api);
    addTearDown(demos.dispose);

    await pump(tester, demos: demos);
    await tester.runAsync(() => demos.refresh());
    await tester.pump();

    expect(api.forMeCalls, greaterThanOrEqualTo(1));
    expect(find.byTooltip('Watch demo for Back Squat · 18 s'), findsOneWidget);
    expect(find.byTooltip(RegExp('Watch demo for Bench')), findsNothing);
    // The edit button is still there for both.
    expect(find.byTooltip('Edit Exercise'), findsNWidgets(2));
  });

  testWidgets('the row still fits its trailing buttons at 44 px', (
    tester,
  ) async {
    final rows = (await tester.runAsync(twoExercises))!;
    api.forMeList = [clientMedia(exerciseId: rows.first.serverId!)];
    final demos = ClientDemoProvider(api: api);
    addTearDown(demos.dispose);
    await pump(tester, demos: demos);
    await tester.runAsync(() => demos.refresh());
    await tester.pump();

    final size = tester.getSize(
      find.byTooltip('Watch demo for Back Squat · 18 s'),
    );
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with no provider the list is as it was', (tester) async {
    await tester.runAsync(twoExercises);
    await pump(tester);

    expect(find.byTooltip(RegExp('Watch demo')), findsNothing);
    expect(find.byTooltip('Edit Exercise'), findsNWidgets(2));
  });
}
