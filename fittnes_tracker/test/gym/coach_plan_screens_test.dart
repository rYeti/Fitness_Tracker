import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/data/csv_workout_importer.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/providers/workout_provider.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/workouts/edit_view.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/view/workouts/workouts_list_view.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// What a trainee sees of a plan their trainer gave them
/// (docs/trainer-plan-schedules.md): its schedule isn't theirs to switch, the
/// server refuses to let them delete it, and it doesn't use up the one plan a
/// free account may make. Each of those is a screen that works, and the user
/// finds out by pressing it.
void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    await sl.reset();
    sl.registerSingleton<AppDatabase>(db);
  });

  tearDown(() async {
    await sl.reset();
    await db.close();
  });

  Future<int> addPlan(String name, {required bool coach, bool active = false}) =>
      db.into(db.workoutPlanTable).insert(
        WorkoutPlanTableCompanion.insert(
          name: name,
          startDate: DateTime(2026, 10, 26),
          cyclePatternJson: '[]',
          isActive: Value(active),
          assignedByTrainer: Value(coach),
        ),
      );

  Future<void> pump(WidgetTester tester, Widget screen, {bool premium = false}) async {
    await tester.pumpWidget(
      // The app's root has one; the paywall reads the server and the session from it.
      ProviderScope(
        child: MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider(
            create: (_) => WorkoutProvider(dao: db.workoutDao, planDao: db.workoutPlanDao),
          ),
          ChangeNotifierProvider<AccessProvider>.value(
            value: _NoWebSales(isPremium: premium),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('the plan editor', () {
    testWidgets('a trainer plan shows whose schedule it is, not the Free-choice switch', (tester) async {
      final id = await addPlan('Block 1', coach: true);

      await pump(tester, EditWorkoutView(planId: id));

      expect(find.text('From your trainer'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.textContaining('still postpone a session'), findsOneWidget);
    });

    testWidgets('a plan the user made keeps its switch', (tester) async {
      final id = await addPlan('Mine', coach: false);

      await pump(tester, EditWorkoutView(planId: id));

      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(find.text('From your trainer'), findsNothing);
    });

    testWidgets('a free user cannot switch their plan to Free choice', (tester) async {
      final id = await addPlan('Mine', coach: false);

      await pump(tester, EditWorkoutView(planId: id));
      await tester.tap(find.byType(SwitchListTile));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      expect(find.text('Switch to Free Choice?'), findsNothing);
      final plan = await (db.select(db.workoutPlanTable)..where((t) => t.id.equals(id))).getSingle();
      expect(plan.isFreeChoice, isFalse);
    });

    testWidgets('a Premium user can switch their plan to Free choice', (tester) async {
      final id = await addPlan('Mine', coach: false);

      await pump(tester, EditWorkoutView(planId: id), premium: true);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();

      expect(find.text('Switch to Free Choice?'), findsOneWidget);
    });

    testWidgets('only a plan the user made can be deleted from the list of plans', (tester) async {
      await addPlan('Coach block', coach: true);
      await addPlan('Mine', coach: false);

      await pump(tester, const EditWorkoutView());

      expect(find.byTooltip('Delete plan'), findsOneWidget);
      expect(find.text('From your trainer'), findsOneWidget);
    });
  });

  group('the list of plans', () {
    testWidgets('a trainer plan says so, and has no delete in its menu', (tester) async {
      await addPlan('Coach block', coach: true);

      await pump(tester, const WorkoutsListView());

      expect(find.text('From your trainer'), findsOneWidget);
      await tester.tap(find.byTooltip('More Options'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Name'), findsOneWidget);
      expect(find.text('Delete Workout'), findsNothing);
    });

    testWidgets('a plan the user made can be deleted from its menu', (tester) async {
      await addPlan('Mine', coach: false);

      await pump(tester, const WorkoutsListView());
      await tester.tap(find.byTooltip('More Options'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Workout'), findsOneWidget);
    });

    testWidgets('a free user with only a trainer plan can still make their own', (tester) async {
      await addPlan('Coach block', coach: true);

      await pump(tester, const WorkoutsListView());
      await tester.tap(find.byTooltip('Import Options'));
      await tester.pumpAndSettle();

      expect(find.text('Premium — upgrade to create unlimited plans'), findsNothing);
    });

    testWidgets('a free user with a plan of their own still meets the limit', (tester) async {
      await addPlan('Coach block', coach: true);
      await addPlan('Mine', coach: false);

      await pump(tester, const WorkoutsListView());
      await tester.tap(find.byTooltip('Import Options'));
      await tester.pumpAndSettle();

      expect(find.text('Premium — upgrade to create unlimited plans'), findsOneWidget);
    });
  });

  // Issues #155 and #154: every way of making a plan asks `mayCreatePlan`.
  group('the one-plan limit', () {
    Future<void> tapAdd(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Create Workout Plan'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
    }

    testWidgets("the plan editor's add button meets it too", (tester) async {
      await addPlan('Mine', coach: false);

      await pump(tester, const EditWorkoutView());
      await tapAdd(tester);

      expect(find.text('Get Pro in the app'), findsOneWidget);
      expect(find.text('Plan Name'), findsNothing);
    });

    testWidgets('a trainer plan does not use it up there either', (tester) async {
      await addPlan('Coach block', coach: true);

      await pump(tester, const EditWorkoutView());
      await tapAdd(tester);

      expect(find.text('Plan Name'), findsOneWidget);
    });

    testWidgets('Premium has no limit', (tester) async {
      await addPlan('Mine', coach: false);

      await pump(tester, const EditWorkoutView(), premium: true);
      await tapAdd(tester);

      expect(find.text('Plan Name'), findsOneWidget);
    });

    // #154 expected a gate on the imports. Neither makes a plan, so there is
    // nothing to gate; an import that starts making one must ask mayCreatePlan.
    test('neither import in the sheet makes a plan', () async {
      await db.workoutDao.importFitNotesCsv(
        'Date,Exercise,Category,Weight,Unit,Reps\n'
        '2026-10-05,Back Squat,Legs,100,kgs,5\n',
      );
      final exercises = await CsvWorkoutImporter(db).importExercises(
        csvContent: 'Exercise\nDeadlift\n',
      );

      expect(exercises.isSuccess, isTrue);
      expect(await db.select(db.scheduledWorkoutTable).get(), isNotEmpty);
      expect(await db.select(db.workoutPlanTable).get(), isEmpty);
    });
  });
}

/// The paywall asks the server for a web purchase link off a phone; these tests
/// are about the plan editor, so the answer is "the web sells nothing".
class _NoWebSales extends AccessProvider {
  _NoWebSales({required super.isPremium}) : super.withState();

  @override
  Future<Uri?> webPurchaseLink({
    required String serverBaseUrl,
    required String bearerToken,
  }) async => null;
}
