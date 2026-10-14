import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/feature/food_tracking/presentation/view/edit_meal_template_screen.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/active_client_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/nutrition_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/nutrition_screen.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/send_meal_template_sheet.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import 'fakes.dart';

/// The Nutrition pane's targets editor and meal-template sending. See
/// docs/trainer-nutrition-targets.md.
Future<void> _pump(
  WidgetTester tester,
  FakeTrainerConsoleRepository repository, {
  Size size = const Size(1400, 1000),
  Locale? locale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final activeClient = ActiveClientProvider(repository: repository);
  await activeClient.loadClients();

  await tester.pumpWidget(
    ChangeNotifierProvider<ActiveClientProvider>.value(
      value: activeClient,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: NutritionScreen(repository: repository),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _sheetField(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.widgetWithText(TextFormField, label),
);

Finder _sheetButton(String label) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.text(label),
);

const _everyDay = NutritionTargets(
  trainingDay: DayTargets(calories: 2600, proteinG: 180, carbsG: 300, fatG: 75),
);

void main() {
  testWidgets('with no targets the pane says the client is on their own goal, '
      'and setting some sends them', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    );
    await _pump(tester, repository);

    expect(find.text('No targets set'), findsOneWidget);
    expect(find.text('Robert is on their own calorie goal.'), findsOneWidget);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '2600');
    await tester.enterText(_sheetField('Protein'), '180');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();

    expect(repository.savedTargets.single.clientId, 'client-1');
    expect(
      repository.savedTargets.single.targets,
      const NutritionTargets(
        trainingDay: DayTargets(calories: 2600, proteinG: 180),
      ),
    );
    // Closed once the server took it, and the day read again.
    expect(find.byType(BottomSheet), findsNothing);
    expect(repository.calls['nutrition'], 2);
  });

  testWidgets('a calorie target the API would refuse is refused here, '
      'and nothing is sent', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    );
    await _pump(tester, repository);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '300');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter calories between 500 and 20,000.'),
      findsOneWidget,
    );
    expect(repository.savedTargets, isEmpty);
  });

  testWidgets('macros far from the calorie target are flagged', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    );
    await _pump(tester, repository);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '2000');
    await tester.enterText(_sheetField('Protein'), '300');
    await tester.enterText(_sheetField('Carbs'), '300');
    await tester.enterText(_sheetField('Fat'), '100');
    await tester.pumpAndSettle();

    // 300·4 + 300·4 + 100·9 = 3,300 kcal against a 2,000 kcal target.
    expect(find.text('Macros add up to 3,300 kcal'), findsOneWidget);
    expect(find.text('Over 10% off the calorie target'), findsOneWidget);
  });

  testWidgets('separate rest-day targets are shown and sent as their own set', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(targets: _everyDay),
    );
    await _pump(tester, repository);

    expect(find.text('Every day'), findsOneWidget);
    expect(find.text('2,600 kcal · P 180 g · C 300 g · F 75 g'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Different targets on rest days'));
    await tester.pumpAndSettle();
    // The rest day starts from the training day's numbers.
    final restCalories = _sheetField('Calories').last;
    await tester.enterText(restCalories, '2200');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();

    final sent = repository.savedTargets.single.targets!;
    expect(sent.trainingDay, _everyDay.trainingDay);
    expect(
      sent.restDay,
      const DayTargets(calories: 2200, proteinG: 180, carbsG: 300, fatG: 75),
    );
  });

  testWidgets('a failed save keeps the sheet and what was typed, and says why', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    )..targetsFailure = Exception('boom');
    await _pump(tester, repository);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '2600');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Could not save the targets. Try again.'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('2600'), findsOneWidget);
    // The card still shows what the server holds: nothing.
    expect(find.text('No targets set'), findsOneWidget);
  });

  testWidgets('a failed save is not shown again when the sheet is reopened', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    )..targetsFailure = Exception('boom');
    await _pump(tester, repository);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '2600');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save the targets. Try again.'), findsOneWidget);

    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();

    // Before anything has been touched.
    expect(find.text('Could not save the targets. Try again.'), findsNothing);
  });

  testWidgets('a lapsed licence is named, not reported as a failed save', (
    tester,
  ) async {
    final options = RequestOptions(path: 'api/TrainerConsole');
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    )..targetsFailure = DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 402),
      );
    await _pump(tester, repository);

    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    await tester.enterText(_sheetField('Calories'), '2600');
    await tester.tap(_sheetButton('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Your licence has lapsed, so the console is read-only. '
        'Renew it to make changes.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('clearing asks first, then hands the client their goal back', (
    tester,
  ) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(targets: _everyDay),
    );
    await _pump(tester, repository);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(_sheetButton('Clear targets'));
    await tester.pumpAndSettle();

    expect(find.text('Robert goes back to their own calorie goal.'), findsOneWidget);
    expect(repository.savedTargets, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Clear targets'));
    await tester.pumpAndSettle();

    expect(repository.savedTargets.single.targets, isNull);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the day is labelled when rest days have their own targets, '
      'and each macro reads against its target', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(
        targets: const NutritionTargets(
          trainingDay: DayTargets(calories: 2800, proteinG: 180),
          restDay: DayTargets(calories: 2200, proteinG: 160),
        ),
        dayTargets: const DayTargets(calories: 2200, proteinG: 160),
        isTrainingDay: false,
      ),
    );
    await _pump(tester, repository);

    // The ring's label, and the card's two lines.
    expect(find.text('Rest day'), findsNWidgets(2));
    expect(find.text('Training day'), findsOneWidget);
    // fakeNutrition logs 140 g of protein.
    expect(find.text('Protein 140 / 160 g'), findsOneWidget);
  });

  group('sending a meal template', () {
    final oats = fakeMealTemplate();

    testWidgets('lists the trainer\'s templates and sends the chosen one', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..mealTemplates = [oats];
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      expect(find.text('Overnight oats'), findsOneWidget);

      await tester.tap(_sheetButton('Send'));
      await tester.pumpAndSettle();

      expect(repository.sentTemplates.single.templateId, 'tpl-oats');
      expect(repository.sentTemplates.single.clientId, 'client-1');
      expect(_sheetButton('Sent'), findsOneWidget);
    });

    testWidgets('a retry after a failed send names the same copy', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )
        ..mealTemplates = [oats]
        // The answer never came back: the copy may exist.
        ..sendTemplateFailure = DioException(
          requestOptions: RequestOptions(path: 'api/TrainerConsole'),
          type: DioExceptionType.receiveTimeout,
        );
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      await tester.tap(_sheetButton('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Could not send the template. Try again.'), findsOneWidget);

      await tester.tap(_sheetButton('Send'));
      await tester.pumpAndSettle();

      // The first send may have reached the server; the retry must resolve
      // to the copy it made rather than make a second.
      expect(repository.sentTemplates, hasLength(2));
      expect(
        repository.sentTemplates[1].copyId,
        repository.sentTemplates[0].copyId,
      );
      expect(_sheetButton('Sent'), findsOneWidget);
    });

    testWidgets('a trainer with no templates is offered a new one', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      );
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();

      expect(find.text('No meal templates yet'), findsOneWidget);
      expect(_sheetButton('New template'), findsOneWidget);
    });

    testWidgets('edits a library meal through the trainee form, saving to the '
        'library and not the diary', (tester) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..mealTemplates = [oats];
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Template actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      // The form is the trainee app's own, filled from the library meal.
      expect(find.text('Overnight oats'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Overnight oats'), 'Oats, no sugar');
      final save = find.widgetWithText(FilledButton, 'Save Changes');
      await tester.scrollUntilVisible(
        save,
        200,
        // The form's own list; every text field in it holds a Scrollable too.
        scrollable: find.descendant(
          of: find.byType(EditMealTemplateScreen),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();

      final write = repository.templateWrites.single;
      expect(write.op, 'update');
      expect(write.id, 'tpl-oats');
      expect(write.body!['name'], 'Oats, no sugar');
      expect((write.body!['items'] as List).single['foodName'], 'Oats');
      // Back on the sheet, which read the library again.
      expect(find.byType(SendMealTemplateSheet), findsOneWidget);
    });

    testWidgets('deletes a library meal only after a confirmation', (
      tester,
    ) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..mealTemplates = [oats];
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Template actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(repository.templateWrites, isEmpty);

      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Delete')));
      await tester.pumpAndSettle();

      expect(repository.templateWrites.single.op, 'delete');
      expect(repository.templateWrites.single.id, 'tpl-oats');
    });

    testWidgets('a failed list offers a retry', (tester) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..throwOnMealTemplates = true;
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load your meal templates.'), findsOneWidget);

      repository
        ..throwOnMealTemplates = false
        ..mealTemplates = [oats];
      await tester.tap(_sheetButton('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Overnight oats'), findsOneWidget);
    });
  });

  test('a targets write answered after a switch to another client lands on '
      'nobody', () async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(),
    )..targetsGate = Completer<void>();
    final nutrition = NutritionProvider(repository: repository);
    await nutrition.load('client-1');

    final saving = nutrition.saveTargets('client-1', _everyDay);
    expect(nutrition.savingTargets, isTrue);
    await nutrition.load('client-2');
    // The new visit isn't waiting on the last one's write.
    expect(nutrition.savingTargets, isFalse);

    repository.targetsFailure = Exception('boom');
    repository.targetsGate!.complete();

    expect(await saving, isFalse);
    // Its failure was the last client's, and isn't shown on this one.
    expect(nutrition.targetsError, isNull);
    expect(nutrition.loadedClientId, 'client-2');
  });

  testWidgets('fits a 360 px phone in German, rest day and all', (tester) async {
    // docs/text-wrap-check.md: a layout is checked where it is narrowest, in
    // the longer language. An overflow fails the test by itself.
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(targets: _everyDay),
    )..mealTemplates = [
        fakeMealTemplate(name: 'Overnight oats mit Beeren und Skyr'),
      ];
    await _pump(
      tester,
      repository,
      size: const Size(360, 800),
      locale: const Locale('de'),
    );

    // The pane overflowed at this width before any of this was added (a row
    // 163 px too wide, on the untouched base too), and is not this test's
    // subject. Taken here so what follows answers for the new cards and
    // sheets alone: an overflow is reported once per render object, so only
    // a new one can show up below.
    tester.takeException();

    await tester.scrollUntilVisible(find.text('Bearbeiten'), 200);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Andere Ziele an Ruhetagen'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Vorlage senden'), 200);
    await tester.tap(find.text('Vorlage senden'));
    await tester.pumpAndSettle();
    expect(find.text('Overnight oats mit Beeren und Skyr'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('a send that is still in flight', () {
    final oats = fakeMealTemplate();

    test('answers a second tap as not sent, not as sent', () async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..sendTemplateGate = Completer<void>();
      final nutrition = NutritionProvider(repository: repository);
      await nutrition.load('client-1');

      final first = nutrition.sendMealTemplate('client-1', 'tpl-oats');
      final second = await nutrition.sendMealTemplate('client-1', 'tpl-oats');

      expect(second, isA<TemplateSendAlreadySending>());
      expect(repository.sentTemplates, hasLength(1));
      repository.sendTemplateGate!.complete();
      expect(await first, isA<TemplateSent>());
    });

    testWidgets('a double tap that then fails shows the error and keeps the '
        'Send button', (tester) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )
        ..mealTemplates = [oats]
        ..sendTemplateGate = Completer<void>()
        ..sendTemplateFailure = Exception('boom');
      await _pump(tester, repository);

      await tester.tap(find.text('Send a template'));
      await tester.pumpAndSettle();
      // Two taps before the first send has answered.
      await tester.tap(_sheetButton('Send'));
      await tester.pump();
      final button = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(OutlinedButton),
      ).last; // the row's; "New template" is the first
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      repository.sendTemplateGate!.complete();
      await tester.pumpAndSettle();

      expect(find.text('Could not send the template. Try again.'), findsOneWidget);
      expect(_sheetButton('Sent'), findsNothing);
      expect(_sheetButton('Send'), findsOneWidget);
    });
  });

  group('the copy id of a failed send', () {
    DioException answered(int status) {
      final options = RequestOptions(path: 'api/TrainerConsole');
      return DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: status),
      );
    }

    Future<({String first, String second})> sendTwice(Object failure) async {
      final repository = FakeTrainerConsoleRepository(
        rosterWithStats: [fakeRosterEntry()],
        nutrition: fakeNutrition(),
      )..sendTemplateFailure = failure;
      final nutrition = NutritionProvider(repository: repository);
      await nutrition.load('client-1');
      await nutrition.sendMealTemplate('client-1', 'tpl-oats');
      await nutrition.sendMealTemplate('client-1', 'tpl-oats');
      return (
        first: repository.sentTemplates[0].copyId,
        second: repository.sentTemplates[1].copyId,
      );
    }

    test('is kept when the request may have created the copy', () async {
      final options = RequestOptions(path: 'api/TrainerConsole');
      final timeout = DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
      );
      for (final failure in [timeout, answered(503)]) {
        final ids = await sendTwice(failure);
        // The retry resolves to the copy the first attempt may have made.
        expect(ids.second, ids.first, reason: '$failure');
      }
    });

    test('is dropped after an answer that says it never will succeed', () async {
      for (final status in [400, 402, 404, 409, 410]) {
        final ids = await sendTwice(answered(status));
        // 410: the client deleted the copy. Resending its id would be refused
        // on every tap; the next one starts afresh.
        expect(ids.second, isNot(ids.first), reason: '$status');
      }
    });
  });

  testWidgets('grams are grouped like every other number, and the editor '
      'holds plain digits', (tester) async {
    final repository = FakeTrainerConsoleRepository(
      rosterWithStats: [fakeRosterEntry()],
      nutrition: fakeNutrition(
        targets: const NutritionTargets(
          trainingDay: DayTargets(calories: 5000, proteinG: 2000),
        ),
        dayTargets: const DayTargets(calories: 5000, proteinG: 2000),
      ),
    );
    await _pump(tester, repository, locale: const Locale('de'));

    // The legend against its target, and the card beside it.
    expect(find.textContaining('140 / 2.000 g'), findsOneWidget);
    expect(find.textContaining('2.000 g'), findsNWidgets(2));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pumpAndSettle();
    // Parsed back as it stands, so never grouped.
    expect(find.text('2000'), findsOneWidget);
    expect(find.text('2.000'), findsNothing);
  });
}
