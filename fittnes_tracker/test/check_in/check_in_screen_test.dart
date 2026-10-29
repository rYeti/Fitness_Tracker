import 'package:ForgeForm/core/providers/access_provider.dart';
import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:ForgeForm/feature/check_in/presentation/view/check_in_screen.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_due_card.dart';
import 'package:ForgeForm/feature/check_in/presentation/widgets/check_in_week_figures.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'fakes.dart';

const _reminder = CheckInReminderText(title: 't', body: _body);
String _body(String t) => t;

void main() {
  late FakeCheckInApi api;
  late FakeNotifications notifications;
  late CheckInProvider provider;

  setUp(() {
    api = FakeCheckInApi();
    notifications = FakeNotifications();
    provider = CheckInProvider(
      api: api,
      notifications: notifications,
      pushPending: () async {},
      clock: () => DateTime(2026, 8, 23, 12),
    );
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
    double width = 360,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<CheckInProvider>.value(
        value: provider,
        child: MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: ThemeData(brightness: brightness, useMaterial3: true),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CheckInScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  group('the open week', () {
    testWidgets('shows the weeks figures already filled in', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('3 of 4'), findsOneWidget);
      expect(find.text('2,140 / 2,300'), findsOneWidget);
      expect(find.text('5 of 7 days'), findsOneWidget);
      expect(find.text('Protein on target'), findsOneWidget);
      // A loss reads as a loss: the minus sign, not a hyphen.
      expect(find.text('−0.4 kg'), findsOneWidget);
    });

    testWidgets('a macro with no target says so instead of "0 of 7"', (tester) async {
      api.current = fakeCheckIn(stats: fakeStats(macroDaysHit: null));
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('No target'), findsOneWidget);
      expect(find.textContaining('0 of 7'), findsNothing);
    });

    testWidgets('a week nobody logged shows dashes, not zeros', (tester) async {
      api.current = fakeCheckIn(
        stats: fakeStats(
          planned: 0,
          completed: 0,
          averageCalories: null,
          macroDaysHit: null,
          daysLogged: 0,
          change: null,
        ),
      );
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('—'), findsNWidgets(3));
    });

    testWidgets('sending without both ratings says which is missing and sends nothing',
        (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);

      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pump();

      expect(find.text('Choose 1 to 5'), findsNWidgets(2));
      expect(api.submitted, isEmpty);
    });

    testWidgets('answers, sends, and then shows what was sent', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);

      final fours = find.text('4');
      await tester.ensureVisible(fours.first);
      await tester.tap(fours.first);
      await tester.pump();
      final threes = find.text('3');
      await tester.ensureVisible(threes.last);
      await tester.tap(threes.last);
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Knee felt better');
      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pumpAndSettle();

      expect(answerValues(api.submitted.single), {'energy': 4, 'sleep': 3, 'note': 'Knee felt better'});
      expect(find.text('Your answers'), findsOneWidget);
      expect(find.text('Send check-in'), findsNothing);
    });

    testWidgets('a refused send explains why and keeps the form', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);
      await tester.ensureVisible(find.text('5').first);
      await tester.tap(find.text('5').first);
      await tester.pump();
      await tester.tap(find.text('5').last);
      await tester.pump();
      // Offline.
      api.submitError = CheckInSubmitError.failed;

      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('Could not send'), findsOneWidget);
      expect(find.text('Send check-in'), findsOneWidget);
    });
  });

  group('the other states', () {
    testWidgets('an answered week is read-only', (tester) async {
      api.current = fakeCheckIn(
        status: CheckInStatus.reviewed,
        submission: CheckInSubmission(
          answers: builtInAnswers(sleep: 2, note: 'Tired'),
          submittedAt: DateTime(2026, 8, 23, 19),
        ),
      );
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('4/5'), findsOneWidget);
      expect(find.text('2/5'), findsOneWidget);
      expect(find.text('Tired'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('no check-in day is an explanation, not a form', (tester) async {
      api.current = fakeCheckIn(status: CheckInStatus.notScheduled, day: null);
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('No check-ins yet'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('a failed first load is an error with a retry, not a blank page',
        (tester) async {
      api.fetchError = Exception('offline');
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('Could not load your check-in.'), findsOneWidget);
      api.fetchError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Your week'), findsOneWidget);
    });
  });

  group('questions the coach wrote', () {
    const steps = CheckInQuestion(id: 's1', kind: CheckInQuestionKind.yesNo, text: 'Did you hit 8k steps every day?');
    const stress = CheckInQuestion(id: 's2', kind: CheckInQuestionKind.rating, text: 'How stressed were you?');
    const wins = CheckInQuestion(id: 's3', kind: CheckInQuestionKind.text, text: 'Biggest win this week?');

    setUp(() => api.current = fakeCheckIn(questions: const [steps, stress, wins]));

    testWidgets('are asked in order, and an unanswered yes/no is called out', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);

      expect(find.text('Did you hit 8k steps every day?'), findsOneWidget);
      expect(find.text('How stressed were you?'), findsOneWidget);
      expect(find.text('Biggest win this week?'), findsOneWidget);
      expect(find.text('How was your energy this week?'), findsNothing);

      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pump();

      expect(find.text('Choose yes or no'), findsOneWidget);
      expect(find.text('Choose 1 to 5'), findsOneWidget);
      expect(api.submitted, isEmpty);
    });

    testWidgets('are answered by question id', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);

      await tester.tap(find.text('No'));
      await tester.pump();
      await tester.ensureVisible(find.text('2'));
      await tester.tap(find.text('2'));
      await tester.pump();
      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pumpAndSettle();

      expect(answerValues(api.submitted.single), {'s1': false, 's2': 2, 's3': ''});
      // Read back as sent, each answer beside its own question.
      expect(find.text('Did you hit 8k steps every day?'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
      expect(find.text('2/5'), findsOneWidget);
    });

    testWidgets('changed by the coach mid-way: says so and asks the new ones', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester);
      await tester.tap(find.text('Yes'));
      await tester.ensureVisible(find.text('4'));
      await tester.tap(find.text('4'));
      await tester.pump();
      api.submitError = CheckInSubmitError.questionsChanged;
      api.current = fakeCheckIn(questions: const [
        CheckInQuestion(id: 's9', kind: CheckInQuestionKind.yesNo, text: 'Did you hit 10k steps?'),
      ]);

      await tester.ensureVisible(find.text('Send check-in'));
      await tester.tap(find.text('Send check-in'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Your coach changed the questions'), findsOneWidget);
      expect(find.text('Did you hit 10k steps?'), findsOneWidget);
      expect(find.text('How stressed were you?'), findsNothing);
    });

    testWidgets('fit at 360 dp in German', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester, locale: const Locale('de'));

      expect(find.text('Ja'), findsOneWidget);
      expect(find.text('Nein'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('German at phone width', () {
    testWidgets('the questions, button and figures fit at 360 dp', (tester) async {
      await provider.load(_reminder);
      await pumpScreen(tester, locale: const Locale('de'));

      expect(find.text('Check-in senden'), findsOneWidget);
      expect(find.text('Protein im Ziel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the dashboard card', () {
    Future<void> pumpCard(WidgetTester tester, {required bool trainerClient}) {
      return tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CheckInProvider>.value(value: provider),
            ChangeNotifierProvider<AccessProvider>(
              create: (_) => AccessProvider.withState(isTrainerClient: trainerClient),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: CheckInDueCard()),
          ),
        ),
      );
    }

    testWidgets('loads for someone with a trainer and invites them in', (tester) async {
      await pumpCard(tester, trainerClient: true);
      await tester.pumpAndSettle();

      expect(find.text('Weekly check-in due'), findsOneWidget);
      expect(find.textContaining('Dana Whitfield is waiting'), findsOneWidget);
    });

    testWidgets('is absent, and asks nothing, without a trainer', (tester) async {
      await pumpCard(tester, trainerClient: false);
      await tester.pumpAndSettle();

      expect(find.byType(InkWell), findsNothing);
      expect(api.fetchedToday, isEmpty);
    });

    testWidgets('after sending it only says so', (tester) async {
      api.current = fakeCheckIn(status: CheckInStatus.submitted);
      await pumpCard(tester, trainerClient: true);
      await tester.pumpAndSettle();

      expect(find.text('Check-in sent'), findsOneWidget);
      expect(find.text('Weekly check-in due'), findsNothing);
    });

    testWidgets('opens the check-in', (tester) async {
      await pumpCard(tester, trainerClient: true);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Weekly check-in due'));
      await tester.pumpAndSettle();

      expect(find.byType(CheckInScreen), findsOneWidget);
    });
  });
}
