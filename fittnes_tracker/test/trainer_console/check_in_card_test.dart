import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/client_detail_provider.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/view/client_detail_screen.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

import '../check_in/fakes.dart' show fakeStats;
import 'fakes.dart';

/// The check-in card at the top of Client Detail: the week's figures, the
/// client's answers, and the coach's review. See docs/trainer-weekly-check-in.md.
void main() {
  late FakeTrainerConsoleRepository repo;

  setUp(() {
    repo = FakeTrainerConsoleRepository();
    repo.checkIns['c1'] = fakeTrainerCheckIn();
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(420, 3000),
    Locale locale = const Locale('en'),
    List<CheckInQueueEntry>? queue,
    ValueChanged<CheckInQueueEntry>? onOpenNext,
    ValueChanged<String>? onMessage,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ClientDetailScreen(
          clientId: 'c1',
          clientName: 'Maya Chen',
          repository: repo,
          reviewQueue: queue,
          onOpenNext: onOpenNext,
          onMessage: onMessage,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('an answered week', () {
    testWidgets('shows the figures and the answers, waiting for review', (tester) async {
      await pump(tester);

      expect(find.text('Weekly check-in'), findsOneWidget);
      expect(find.text('To review'), findsOneWidget);
      expect(find.text('Sunday · Protein'), findsOneWidget);
      expect(find.text('3 of 4'), findsOneWidget);
      expect(find.text('2,140 / 2,300'), findsOneWidget);
      expect(find.text('5 of 6 days'), findsOneWidget);
      expect(find.text('−0.4 kg'), findsOneWidget);
      expect(find.text('4/5'), findsOneWidget);
      expect(find.text('3/5'), findsOneWidget);
      expect(find.text('Knee felt better on Thursday.'), findsOneWidget);
      expect(find.text('Mark reviewed'), findsOneWidget);
    });

    testWidgets('marking it reviewed asks the server and then reads as reviewed', (tester) async {
      await pump(tester);

      await tester.tap(find.text('Mark reviewed'));
      await tester.pumpAndSettle();

      expect(repo.reviewedCheckIns.single.clientId, 'c1');
      expect(find.text('Reviewed'), findsOneWidget);
      expect(find.text('Mark reviewed'), findsNothing);
    });

    testWidgets('a failed review leaves it as the server last had it, and says so', (tester) async {
      await pump(tester);
      repo.checkInWriteFailure = Exception('offline');

      await tester.tap(find.text('Mark reviewed'));
      await tester.pumpAndSettle();

      expect(find.text('Could not mark it reviewed. Try again.'), findsOneWidget);
      expect(find.text('To review'), findsOneWidget);
      // Still there to try again.
      expect(find.text('Mark reviewed'), findsOneWidget);
    });

    testWidgets('a lapsed licence says the console is read-only, not "try again"', (tester) async {
      await pump(tester);
      repo.checkInWriteFailure = DioException(
        requestOptions: RequestOptions(path: ''),
        response: Response(requestOptions: RequestOptions(path: ''), statusCode: 402),
      );

      await tester.tap(find.text('Mark reviewed'));
      await tester.pumpAndSettle();

      expect(find.textContaining('read-only'), findsOneWidget);
    });

    testWidgets('a second tap while the first is in flight sends once', (tester) async {
      await pump(tester);
      final gate = repo.checkInWriteGate = Completer<void>();

      await tester.tap(find.text('Mark reviewed'));
      await tester.pump();
      // The button is disabled while the write is out.
      await tester.tap(find.text('Mark reviewed'), warnIfMissed: false);
      gate.complete();
      await tester.pumpAndSettle();

      expect(repo.reviewedCheckIns, hasLength(1));
    });

    testWidgets('Message opens that clients chat', (tester) async {
      String? messaged;
      await pump(tester, onMessage: (id) => messaged = id);

      await tester.tap(find.text('Message Maya'));

      expect(messaged, 'c1');
    });
  });

  group('the other weeks and states', () {
    testWidgets('a week nobody answered says so, with its figures', (tester) async {
      repo.checkIns['c1'] = fakeTrainerCheckIn(status: CheckInStatus.missed);

      await pump(tester);

      expect(find.text('Missed'), findsOneWidget);
      expect(find.text('Not submitted'), findsOneWidget);
      expect(find.text('3 of 4'), findsOneWidget);
      expect(find.text('Mark reviewed'), findsNothing);
    });

    testWidgets('a week still open says who it is waiting for', (tester) async {
      repo.checkIns['c1'] = fakeTrainerCheckIn(status: CheckInStatus.due);

      await pump(tester);

      expect(find.text('Waiting for Maya’s answers'.replaceAll('’', "'")), findsOneWidget);
    });

    testWidgets('a macro with no target reads "No target", not zero days', (tester) async {
      repo.checkIns['c1'] = fakeTrainerCheckIn(
        stats: CheckInWeekStats(
          firstDay: DateTime(2026, 8, 17),
          lastDay: DateTime(2026, 8, 23),
          daysLogged: 6,
          averageCalories: 2000,
          averageCalorieTarget: 2300,
          macroDaysHit: null,
        ),
      );

      await pump(tester);

      expect(find.text('No target'), findsOneWidget);
    });

    testWidgets('no check-in day is a prompt to set one', (tester) async {
      repo.checkIns['c1'] = const TrainerCheckIn();

      await pump(tester);

      expect(find.text('No check-in day set'), findsOneWidget);
      expect(find.text('Set check-in day'), findsOneWidget);
    });

    testWidgets('stepping back reads the week before, and forward is off at the current week',
        (tester) async {
      final previous = DateTime(2026, 8, 16);
      repo.checkIns['c1'] = fakeTrainerCheckIn(previous: previous);
      repo.checkInWeeks[('c1', previous)] = fakeTrainerCheckIn(
        status: CheckInStatus.reviewed,
        weekEnding: previous,
        next: DateTime(2026, 8, 23),
        stats: fakeStats(),
      );
      await pump(tester);

      expect(
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right_rounded)).onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pumpAndSettle();

      expect(repo.checkInReads.last.weekEnding, previous);
      expect(find.text('Reviewed'), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right_rounded)).onPressed,
        isNotNull,
      );
    });

    testWidgets('a failed check-in read costs only its card', (tester) async {
      repo.throwOnCheckIn = true;

      await pump(tester);

      expect(find.text('Could not load this check-in.'), findsOneWidget);
      // The rest of the client's picture is there.
      expect(find.text('Current weight'), findsOneWidget);

      repo.throwOnCheckIn = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly check-in'), findsOneWidget);
      expect(find.text('Mark reviewed'), findsOneWidget);
    });
  });

  group('settings', () {
    testWidgets('picks the day and the macro, saves both, and the card follows', (tester) async {
      repo.checkIns['c1'] = const TrainerCheckIn();
      await pump(tester);

      await tester.tap(find.text('Set check-in day'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Friday').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Carbs'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(repo.savedCheckInSettings.single, (clientId: 'c1', day: 5, macro: CheckInMacro.carbs));
      expect(find.text('Check-in settings'), findsNothing);
    });

    testWidgets('a failed save keeps the sheet open and says why', (tester) async {
      repo.checkIns['c1'] = const TrainerCheckIn();
      await pump(tester);
      repo.checkInWriteFailure = Exception('offline');

      await tester.tap(find.text('Set check-in day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Check-in settings'), findsOneWidget);
      expect(find.text('Could not save the check-in settings. Try again.'), findsOneWidget);
    });
  });

  group('a client\'s own questions', () {
    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Edit check-in settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('start from the standard set, are edited, and are saved with the settings', (tester) async {
      await pump(tester, size: const Size(420, 1600));
      await openSettings(tester);

      expect(find.text('Maya Chen is asked your standard questions, set under Check-ins.'), findsOneWidget);
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      // The built-ins, in the coach's language.
      expect(find.text('How was your energy this week?'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'How was your energy this week?'), 'How was your knee?');
      await tester.tap(find.byTooltip('Remove question').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add question'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Question 3'), 'Did you stretch daily?');
      await tester.tap(find.text('Rating 1–5').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes or no').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = repo.savedClientQuestions.single;
      expect(saved.clientId, 'c1');
      expect(saved.questions!.map((q) => (q.kind, q.builtIn, q.text)), [
        // Reworded: the coach's question now, sent without a built-in key.
        (CheckInQuestionKind.rating, null, 'How was your knee?'),
        (CheckInQuestionKind.text, 'note', null),
        (CheckInQuestionKind.yesNo, null, 'Did you stretch daily?'),
      ]);
      expect(repo.savedCheckInSettings, hasLength(1));
      expect(find.text('Check-in settings'), findsNothing);
    });

    testWidgets('a blank question is called out and nothing is saved', (tester) async {
      await pump(tester, size: const Size(420, 1600));
      await openSettings(tester);
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add question'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Write the question'), findsOneWidget);
      expect(repo.savedClientQuestions, isEmpty);
      expect(repo.savedCheckInSettings, isEmpty);
    });

    testWidgets('going back to Standard sends null, and leaving it alone sends nothing', (tester) async {
      repo.checkIns['c1'] = TrainerCheckIn(
        checkInDay: 7,
        status: CheckInStatus.due,
        weekEnding: DateTime(2026, 8, 23),
        stats: fakeStats(),
        hasCustomQuestions: true,
        questions: const [CheckInQuestion(id: 'k', kind: CheckInQuestionKind.rating, text: 'Knee?')],
      );
      await pump(tester, size: const Size(420, 1600));

      await openSettings(tester);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.savedClientQuestions, isEmpty);

      await openSettings(tester);
      await tester.tap(find.text('Standard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.savedClientQuestions.single.questions, isNull);
    });

    testWidgets('a lapsed licence keeps the sheet open and says the console is read-only', (tester) async {
      await pump(tester, size: const Size(420, 1600));
      await openSettings(tester);
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove question').first);
      await tester.pumpAndSettle();
      repo.checkInWriteFailure = DioException(
        requestOptions: RequestOptions(),
        response: Response(requestOptions: RequestOptions(), statusCode: 402),
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Check-in settings'), findsOneWidget);
      expect(find.textContaining('read-only'), findsWidgets);
      expect(repo.savedCheckInSettings, isEmpty);
    });

    testWidgets('answers to them are shown beside their own wording', (tester) async {
      repo.checkIns['c1'] = fakeTrainerCheckIn(
        submission: CheckInSubmission(
          answers: const [
            CheckInAnswer(
              question: CheckInQuestion(id: 's', kind: CheckInQuestionKind.yesNo, text: 'Did you stretch daily?'),
              yes: true,
            ),
          ],
          submittedAt: DateTime.utc(2026, 8, 23, 19),
        ),
      );
      await pump(tester);

      expect(find.text('Did you stretch daily?'), findsOneWidget);
      expect(find.text('Yes'), findsOneWidget);
    });

    testWidgets('the editor fits at 360 dp in German', (tester) async {
      await pump(tester, size: const Size(360, 3000), locale: const Locale('de'));
      await tester.tap(find.byTooltip('Check-in-Einstellungen bearbeiten'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eigene'));
      await tester.pumpAndSettle();

      expect(find.text('Frage hinzufügen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('reviewing a queue', () {
    const queue = [
      (clientId: 'c0', clientName: 'Noor Haddad'),
      (clientId: 'c1', clientName: 'Maya Chen'),
      (clientId: 'c2', clientName: 'Sam Reyes'),
    ];

    testWidgets('shows the position and goes on to the next client', (tester) async {
      CheckInQueueEntry? next;
      await pump(tester, queue: queue, onOpenNext: (c) => next = c);

      expect(find.text('2 of 3'), findsOneWidget);
      await tester.tap(find.text('Next client'));

      expect(next?.clientId, 'c2');
    });

    testWidgets('the last one has no next', (tester) async {
      await pump(
        tester,
        queue: const [(clientId: 'c0', clientName: 'Noor Haddad'), (clientId: 'c1', clientName: 'Maya Chen')],
        onOpenNext: (_) {},
      );

      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.text('Next client'), findsNothing);
    });

    testWidgets('opened from the roster there is no queue chrome', (tester) async {
      await pump(tester);

      expect(find.textContaining(' of 3'), findsNothing);
      expect(find.text('Next client'), findsNothing);
    });
  });

  testWidgets('German at 360 dp: the card fits and wraps nothing it should not', (tester) async {
    await pump(tester, size: const Size(360, 3000), locale: const Locale('de'));

    expect(find.text('Wöchentlicher Check-in'), findsOneWidget);
    expect(find.text('Als geprüft markieren'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the provider', () {
    test('a refresh keeps the week the coach is looking at', () async {
      final previous = DateTime(2026, 8, 16);
      repo.checkIns['c1'] = fakeTrainerCheckIn(previous: previous);
      repo.checkInWeeks[('c1', previous)] = fakeTrainerCheckIn(
        status: CheckInStatus.reviewed,
        weekEnding: previous,
      );
      final provider = ClientDetailProvider(clientId: 'c1', repository: repo);
      await provider.load();
      await provider.stepCheckInWeek(-1);

      await provider.load(keepShown: true);

      expect(repo.checkInReads.last.weekEnding, previous);
      expect(provider.checkIn!.status, CheckInStatus.reviewed);
      provider.dispose();
    });

    test('a load starts again from the current week', () async {
      final previous = DateTime(2026, 8, 16);
      repo.checkIns['c1'] = fakeTrainerCheckIn(previous: previous);
      final provider = ClientDetailProvider(clientId: 'c1', repository: repo);
      await provider.load();
      await provider.stepCheckInWeek(-1);

      await provider.load();

      expect(repo.checkInReads.last.weekEnding, isNull);
      provider.dispose();
    });

    test('a write that finishes after the screen is gone does not throw', () async {
      final provider = ClientDetailProvider(clientId: 'c1', repository: repo);
      await provider.load();
      final gate = repo.checkInWriteGate = Completer<void>();

      final write = provider.markCheckInReviewed();
      provider.dispose();
      gate.complete();

      await write;
    });
  });
}
