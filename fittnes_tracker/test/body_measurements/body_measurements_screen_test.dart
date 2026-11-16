import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/view/body_measurements_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// The trainee's measurements screen: every state it can be in, the premium
/// gate on adding (and only on adding), and the entry form's refusals.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    bool premium = true,
    String locale = 'en',
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<AccessProvider>.value(
            value: AccessProvider.withState(isPremium: premium),
          ),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          themeAnimationDuration: Duration.zero,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const BodyMeasurementsScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  /// Unmount first, then let the timers the stream leaves behind run out.
  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> add(
    DateTime date, {
    double? waist,
    double? hips,
    double? bodyFat,
    String? note,
    int status = 1,
  }) => db.untracked(
    () => db.bodyMeasurementDao.add(
      BodyMeasurementRecordCompanion.insert(
        date: date,
        waistCm: Value(waist),
        hipsCm: Value(hips),
        bodyFatPercent: Value(bodyFat),
        note: Value(note),
        syncStatus: Value(status),
      ),
    ),
  );

  Future<void> type(WidgetTester tester, String key, String text) =>
      tester.enterText(find.byKey(ValueKey(key)), text);

  group('with nothing recorded', () {
    testWidgets('a Premium user is offered the first entry', (tester) async {
      await open(tester);

      expect(find.text('No measurements yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Add measurements'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      await disposeTree(tester);
    });

    testWidgets('anyone else sees why they cannot, and the add action is '
        'locked', (tester) async {
      await open(tester, premium: false);

      expect(
        find.text('Body measurements are part of Premium. Unlock them to start tracking.'),
        findsOneWidget,
      );
      // Locked, with words for a screen reader and a lock for the eye.
      expect(find.byIcon(Icons.lock_outline), findsWidgets);
      expect(
        find.bySemanticsLabel('Body measurements are a Premium feature'),
        findsWidgets,
      );
      expect(find.byType(AlertDialog), findsNothing);
      await disposeTree(tester);
    });
  });

  group('with entries', () {

    testWidgets('history stays readable, editable and deletable without '
        'Premium; only adding is locked', (tester) async {
      await add(DateTime(2026, 3, 1), waist: 90);
      await open(tester, premium: false);

      expect(find.text('90.0 cm'), findsWidgets);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.byIcon(Icons.edit), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      await disposeTree(tester);
    });

    testWidgets('deleting asks first, and then takes the entry off the '
        'list', (tester) async {
      await add(DateTime(2026, 3, 1), waist: 90);
      await open(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await settle(tester);
      expect(find.text('Delete measurements'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(await db.bodyMeasurementDao.getAll(), hasLength(1));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await settle(tester);

      expect(find.text('No measurements yet'), findsOneWidget);
      await disposeTree(tester);
    });

  });

  group('the entry form', () {
    Future<void> openForm(WidgetTester tester) async {
      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);
    }

    testWidgets('saves what was typed, with a decimal comma, and leaves the '
        'rest null', (tester) async {
      await open(tester);
      await openForm(tester);

      await type(tester, 'measure-waist', '84,5');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await settle(tester);

      final saved = (await db.bodyMeasurementDao.getAll()).single;
      expect(saved.waistCm, 84.5);
      expect(saved.hipsCm, isNull);
      expect(saved.syncStatus, SyncStatus.pending.index);
      await disposeTree(tester);
    });

  });

}
