import 'dart:async';

import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/check_in/presentation/check_in_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sync/fakes.dart' show FakeApiClient;
import 'fakes.dart';

/// The weekly check-in on the trainee's side: what it asks the server, when it
/// rings, and what a failed or doubled send does.
void main() {
  // Sunday 23 August 2026, midday: a Sunday client's check-in day.
  final sunday = DateTime(2026, 8, 23, 12);
  const reminder = CheckInReminderText(
    title: 'Weekly check-in',
    body: _body,
  );

  late FakeCheckInApi api;
  late FakeNotifications notifications;
  late List<String> order;
  late CheckInProvider provider;

  setUp(() {
    api = FakeCheckInApi();
    notifications = FakeNotifications();
    order = [];
    provider = CheckInProvider(
      api: api,
      notifications: notifications,
      pushPending: () async => order.add('push'),
      clock: () => sunday,
    );
  });

  group('reminder times', () {
    test('ring at 18:00 on the check-in day, weekly, strictly in the future', () {
      final times = checkInReminderTimes(isoDay: 7, now: sunday);

      expect(times, [
        DateTime(2026, 8, 23, 18),
        DateTime(2026, 8, 30, 18),
        DateTime(2026, 9, 6, 18),
        DateTime(2026, 9, 13, 18),
      ]);
    });

    test('after 18:00 on the day itself, the first ring is next week', () {
      final times = checkInReminderTimes(
        isoDay: 7,
        now: DateTime(2026, 8, 23, 19),
      );

      expect(times.first, DateTime(2026, 8, 30, 18));
    });

    test('a week already answered is skipped, the rest still ring', () {
      final times = checkInReminderTimes(
        isoDay: 7,
        now: sunday,
        answeredWeekEnding: DateTime(2026, 8, 23),
      );

      expect(times.first, DateTime(2026, 8, 30, 18));
      expect(times, hasLength(4));
    });

    test('every ring is on the check-in weekday at 18:00 across a DST change', () {
      // Europe's clocks go back on 25 October 2026. A Duration(days: 7) step
      // would land an hour off; calendar arithmetic does not.
      final times = checkInReminderTimes(
        isoDay: 3,
        now: DateTime(2026, 10, 14, 9),
        count: 6,
      );

      expect(times.map((t) => t.weekday).toSet(), {3});
      expect(times.map((t) => t.hour).toSet(), {18});
    });
  });

  group('load', () {
    test('pushes this phone first, then asks as of the phones own date', () async {
      api.fetchError = null;
      await provider.load(reminder);

      expect(order, ['push']);
      expect(api.fetchedToday, [sunday]);
      expect(provider.current!.status, CheckInStatus.due);
      expect(provider.hasSomethingToShow, isTrue);
    });

    test('arms the reminders, naming the trainer', () async {
      await provider.load(reminder);

      expect(notifications.armed.first, DateTime(2026, 8, 23, 18));
      expect(notifications.armedBody, 'Dana Whitfield is waiting');
    });

    test('an answered week is not reminded about', () async {
      api.current = fakeCheckIn(status: CheckInStatus.submitted);

      await provider.load(reminder);

      expect(notifications.armed.first, DateTime(2026, 8, 30, 18));
    });

    test('check-ins off disarms every reminder', () async {
      api.current = fakeCheckIn(status: CheckInStatus.notScheduled, day: null);

      await provider.load(reminder);

      expect(notifications.armed, isEmpty);
      expect(notifications.cancels, 1);
      expect(provider.hasSomethingToShow, isFalse);
    });

    test('no trainer is not an error', () async {
      api.current = null;

      await provider.load(reminder);

      expect(provider.hasTrainer, isFalse);
      expect(provider.loadFailed, isFalse);
    });

    test('a failed load keeps what was shown and what is armed', () async {
      await provider.load(reminder);
      final armed = notifications.armed;
      api.fetchError = Exception('offline');

      await provider.load(reminder);

      expect(provider.loadFailed, isTrue);
      expect(provider.current!.status, CheckInStatus.due);
      expect(notifications.armed, armed);
    });

    test('a slow push does not hold the read hostage', () async {
      final slow = CheckInProvider(
        api: api,
        notifications: notifications,
        pushPending: () => Completer<void>().future,
        clock: () => sunday,
        pushTimeout: const Duration(milliseconds: 10),
      );

      await slow.load(reminder);

      expect(slow.current, isNotNull);
    });

    test('a load already running is joined, not repeated', () async {
      final first = provider.load(reminder);
      final second = provider.load(reminder);
      await Future.wait([first, second]);

      expect(api.fetchedToday, hasLength(1));
    });
  });

  group('submit', () {
    test('sends the answers, then reads as answered with no reminder this week', () async {
      await provider.load(reminder);

      final error = await provider.submit(
        answers: builtInAnswers(note: 'Knee better'),
        reminder: reminder,
      );

      expect(error, isNull);
      expect(answerValues(api.submitted.single), {'energy': 4, 'sleep': 3, 'note': 'Knee better'});
      expect(provider.current!.status, CheckInStatus.submitted);
      expect(notifications.armed.first, DateTime(2026, 8, 30, 18));
    });

    test('a double tap sends once', () async {
      await provider.load(reminder);
      final gate = Completer<void>();
      api.submitGate = gate.future;

      final first = provider.submit(answers: builtInAnswers(), reminder: reminder);
      final second = provider.submit(answers: builtInAnswers(), reminder: reminder);
      gate.complete();
      await Future.wait([first, second]);

      expect(api.submitted, hasLength(1));
    });

    test('a week that moved on is read again so the screen shows what is true', () async {
      await provider.load(reminder);
      api.submitError = CheckInSubmitError.weekClosed;
      api.current = fakeCheckIn(status: CheckInStatus.submitted);

      final error = await provider.submit(answers: builtInAnswers(), reminder: reminder);
      await Future<void>.delayed(Duration.zero);

      expect(error, CheckInSubmitError.weekClosed);
      expect(provider.current!.status, CheckInStatus.submitted);
    });

    test('a network failure is reported and nothing else changes', () async {
      await provider.load(reminder);
      api.submitError = CheckInSubmitError.failed;

      final error = await provider.submit(answers: builtInAnswers(), reminder: reminder);

      expect(error, CheckInSubmitError.failed);
      expect(provider.current!.status, CheckInStatus.due);
      expect(provider.isSubmitting, isFalse);
    });
  });

  test('reset forgets the account and disarms the reminders', () async {
    await provider.load(reminder);

    await provider.reset();

    expect(provider.current, isNull);
    expect(notifications.armed, isEmpty);
  });

  group('models', () {
    test('a day is read as that calendar day and never shifted', () {
      expect(parseCheckInDay('2026-08-23'), DateTime(2026, 8, 23));
      expect(parseCheckInDay('2026-08-23T00:00:00'), DateTime(2026, 8, 23));
      expect(parseCheckInDay('nonsense'), isNull);
      expect(checkInDayParam(DateTime(2026, 8, 3)), '2026-08-03');
    });

    test('an unknown status reads as not scheduled instead of throwing', () {
      expect(CheckInStatus.parse('somethingNew'), CheckInStatus.notScheduled);
      expect(CheckInStatus.parse('reviewed'), CheckInStatus.reviewed);
    });

    test('a 409 is "questions changed" only when the server says so', () async {
      final client = FakeApiClient()
        ..postStatuses['api/CheckIn'] = 409
        ..postErrorBodies['api/CheckIn'] = {'error': 'questions_changed'};
      final api = CheckInApi(client: client);
      Future<Object?> refusal() => api
          .submit(weekEnding: DateTime(2026, 8, 23), answers: builtInAnswers())
          .then<Object?>((_) => null, onError: (Object e) => e);

      expect(await refusal(), CheckInSubmitError.questionsChanged);
      client.postErrorBodies['api/CheckIn'] = {'error': 'already_submitted'};
      expect(await refusal(), CheckInSubmitError.alreadySubmitted);
      expect(client.posts.last.data['answers'], [
        {'questionId': 'energy', 'rating': 4, 'yes': null, 'text': null},
        {'questionId': 'sleep', 'rating': 3, 'yes': null, 'text': null},
        {'questionId': 'note', 'rating': null, 'yes': null, 'text': null},
      ]);
    });

    test('a macro with no target stays null instead of becoming zero days', () {
      final stats = CheckInWeekStats.fromJson({
        'firstDay': '2026-08-17',
        'lastDay': '2026-08-23',
        'macro': 'carbs',
        'macroDaysHit': null,
      });

      expect(stats.macro, CheckInMacro.carbs);
      expect(stats.macroDaysHit, isNull);
      expect(stats.averageCalories, isNull);
    });
  });
}

String _body(String trainer) => '$trainer is waiting';
