import 'dart:async';

import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/services/notification_service.dart';
import 'package:ForgeForm/core/sync/push_pending.dart';
import 'package:ForgeForm/feature/check_in/data/check_in_api.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';

/// The wording of a check-in reminder, in the reader's language. Passed in
/// because the provider has no `BuildContext` to localise with.
class CheckInReminderText {
  final String title;
  final String Function(String trainerName) body;

  const CheckInReminderText({required this.title, required this.body});
}

/// The reminder's wording in the reader's language.
CheckInReminderText checkInReminderText(AppLocalizations l10n) =>
    CheckInReminderText(
      title: l10n.checkInReminderTitle,
      body: (trainer) =>
          l10n.checkInReminderBody(trainer.isEmpty ? l10n.coachChat : trainer),
    );

/// The local hour a check-in reminder rings on the check-in day.
const checkInReminderHour = 18;

/// The next check-in days at [checkInReminderHour], strictly after [now],
/// skipping the one whose week is already answered.
///
/// Built from [DateTime]'s local calendar fields, so each instant is right for
/// the offset in force on its own date — a week that crosses a DST change
/// still rings at 18:00. See `NotificationService.scheduleCheckInReminders`.
@visibleForTesting
List<DateTime> checkInReminderTimes({
  required int isoDay,
  required DateTime now,
  DateTime? answeredWeekEnding,
  int count = NotificationService.checkInReminderCount,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final ahead = (isoDay - today.weekday + 7) % 7;
  var day = DateTime(today.year, today.month, today.day + ahead);
  final times = <DateTime>[];
  while (times.length < count) {
    final at = DateTime(day.year, day.month, day.day, checkInReminderHour);
    final answered = answeredWeekEnding != null &&
        day.year == answeredWeekEnding.year &&
        day.month == answeredWeekEnding.month &&
        day.day == answeredWeekEnding.day;
    if (at.isAfter(now) && !answered) times.add(at);
    // By calendar day, not Duration(days: 7): a week with a DST change in it
    // is 167 or 169 hours long.
    day = DateTime(day.year, day.month, day.day + 7);
  }
  return times;
}

/// The trainee's weekly check-in: where this week stands, the reminders, and
/// sending the answers. See docs/trainer-weekly-check-in.md.
class CheckInProvider extends ChangeNotifier {
  CheckInProvider({
    CheckInApi? api,
    NotificationService? notifications,
    Future<void> Function()? pushPending,
    DateTime Function()? clock,
    this.pushTimeout = const Duration(seconds: 8),
  }) : _api = api ?? CheckInApi(),
       _notifications = notifications ?? sl<NotificationService>(),
       _pushPending = pushPending ?? pushPendingChanges,
       _clock = clock ?? DateTime.now;

  final CheckInApi _api;
  final NotificationService _notifications;
  final Future<void> Function() _pushPending;
  final DateTime Function() _clock;

  /// How long a load waits for this phone's pending changes to reach the
  /// server before reading the week anyway.
  final Duration pushTimeout;

  MyCheckIn? _current;
  bool _hasTrainer = false;
  bool _loading = false;
  bool _loadFailed = false;
  bool _submitting = false;
  Future<void>? _inFlight;

  /// The last answer the server gave; null before the first load, or with no
  /// trainer.
  MyCheckIn? get current => _current;

  /// False when the server said the caller has no trainer.
  bool get hasTrainer => _hasTrainer;
  bool get isLoading => _loading;

  /// The last load failed. What was shown before stays shown.
  bool get loadFailed => _loadFailed;
  bool get isSubmitting => _submitting;

  /// Whether the dashboard should offer the check-in: due now, or answered and
  /// worth acknowledging.
  bool get hasSomethingToShow =>
      _current != null &&
      (_current!.status == CheckInStatus.due || _current!.status.isAnswered);

  /// Reads this week's check-in, first pushing this phone's pending changes so
  /// the server counts them, and re-arms the reminders from the answer.
  ///
  /// A load already running is joined, not repeated.
  Future<void> load(CheckInReminderText reminder) =>
      _inFlight ??= _load(reminder).whenComplete(() => _inFlight = null);

  Future<void> _load(CheckInReminderText reminder) async {
    _loading = true;
    _loadFailed = false;
    notifyListeners();
    try {
      // The figures are computed on the server from what it holds; a meal
      // logged a minute ago may still be on the phone. Waited for, but not
      // for ever: offline, the week is read as the server has it.
      await _pushPending().timeout(pushTimeout, onTimeout: () {});
      final current = await _api.fetchCurrent(_clock());
      _current = current;
      _hasTrainer = current != null;
      await _rearm(reminder);
    } catch (_) {
      // Offline or a server error: keep what was shown, and keep whatever
      // reminders are armed. Only an answer from the server changes them.
      _loadFailed = true;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Sends the answers for the week on screen. Returns null on success, or why
  /// it was refused. A second call while one is sending is ignored.
  Future<CheckInSubmitError?> submit({
    required int energy,
    required int sleep,
    String? note,
    required CheckInReminderText reminder,
  }) async {
    final week = _current?.weekEnding;
    // Guarded before the first await, so a double tap sends once
    // (docs/food-details-ui.md).
    if (_submitting || week == null) return null;
    _submitting = true;
    notifyListeners();
    try {
      _current = await _api.submit(
        weekEnding: week,
        energy: energy,
        sleep: sleep,
        note: note,
      );
      await _rearm(reminder);
      return null;
    } on CheckInSubmitError catch (error) {
      // Refused because the week moved on or was already answered: read the
      // server's version so the screen shows what is true now.
      if (error != CheckInSubmitError.failed) {
        unawaited(load(reminder));
      }
      return error;
    } catch (_) {
      return CheckInSubmitError.failed;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  /// Forgets everything and disarms the reminders. Call on sign-out.
  Future<void> reset() async {
    _current = null;
    _hasTrainer = false;
    _loadFailed = false;
    notifyListeners();
    await _notifications.cancelCheckInReminders();
  }

  Future<void> _rearm(CheckInReminderText reminder) async {
    final current = _current;
    final day = current?.checkInDay;
    if (current == null || day == null) {
      await _notifications.cancelCheckInReminders();
      return;
    }
    await _notifications.scheduleCheckInReminders(
      times: checkInReminderTimes(
        isoDay: day,
        now: _clock(),
        answeredWeekEnding:
            current.status.isAnswered ? current.weekEnding : null,
      ),
      title: reminder.title,
      body: reminder.body(current.trainerName),
    );
  }
}
