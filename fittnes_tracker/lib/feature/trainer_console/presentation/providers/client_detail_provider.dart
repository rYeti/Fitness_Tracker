import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:logger/logger.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/pane_reads.dart';

class ClientDetailProvider extends ChangeNotifier {
  final TrainerConsoleRepository _repository;
  final Logger _logger = Logger();
  final String clientId;

  ClientDetailProvider({
    required this.clientId,
    TrainerConsoleRepository? repository,
  }) : _repository = repository ?? TrainerConsoleRepository();

  ClientWorkoutSummary? _workoutSummary;
  List<ClientWeightEntry> _weightHistory = [];
  ClientNutritionSummary? _nutrition;
  ConsoleError? _error;
  final _reads = PaneReads();

  /// The check-in card's own reads: it reads one week at a time and is stepped
  /// through them, which none of the other three sections do, and a failed
  /// check-in read must cost only its card.
  final _checkInReads = PaneReads();
  TrainerCheckIn? _checkIn;
  ConsoleError? _checkInError;

  /// The week the card shows; null is the current one.
  DateTime? _weekEnding;
  bool _savingCheckIn = false;
  ConsoleError? _checkInWriteError;
  bool _disposed = false;

  ClientWorkoutSummary? get workoutSummary => _workoutSummary;
  List<ClientWeightEntry> get weightHistory => _weightHistory;
  ClientNutritionSummary? get nutrition => _nutrition;
  bool get isLoading => _reads.isLoading;
  ConsoleError? get error => _error;

  TrainerCheckIn? get checkIn => _checkIn;
  bool get checkInLoading => _checkInReads.isLoading;

  /// Why the card couldn't be read: shown in its place, retried by itself.
  ConsoleError? get checkInError => _checkInError;

  /// A write (review, settings) is in flight.
  bool get savingCheckIn => _savingCheckIn;

  /// Why the last write failed, until the next one starts.
  ConsoleError? get checkInWriteError => _checkInWriteError;

  /// Whether any section of the last refresh failed, so what it shows is
  /// older than it could be.
  bool get refreshFailed => _reads.refreshFailed || _checkInReads.refreshFailed;

  /// Whether any of the three sections came back. Lets the screen show what did load
  /// instead of blanking on a single failed endpoint.
  bool get hasAnyData =>
      _workoutSummary != null || _weightHistory.isNotEmpty || _nutrition != null;

  /// Fetches the three sources this screen composes, in parallel and
  /// independently of each other.
  ///
  /// Each settles on its own: one endpoint failing costs its own section and nothing
  /// else. A single `Future.wait` with one try/catch used to mean any one of the three
  /// blanked the whole screen — a nutrition outage hid the client's training — and left
  /// the log as the only record of which had failed.
  ///
  /// [keepShown] is a refresh — the console heard that this client's data
  /// changed. It raises no loading state, and a section whose read fails keeps
  /// what it showed and sets [refreshFailed] (`docs/sync-architecture.md`,
  /// part four).
  Future<void> load({bool keepShown = false}) async {
    final read = _reads.start(keepShown: keepShown);
    if (read.isLoad) {
      _error = null;
      notifyListeners();
    }

    // Its own reads, so stepping the card's week never reloads the other three
    // sections; started here so a client's whole picture still arrives together.
    final checkInLoad = loadCheckIn(keepShown: keepShown, keepWeek: keepShown);

    final failed = await Future.wait([
      _loadSection(
        read,
        'workout summary',
        () => _repository.getClientWorkoutSummary(clientId),
        (summary) => _workoutSummary = summary,
      ),
      _loadSection(
        read,
        'weight history',
        () => _repository.getClientWeightHistory(clientId),
        (history) => _weightHistory = history,
      ),
      _loadSection(
        read,
        'nutrition summary',
        () => _repository.getClientNutritionSummary(clientId, DateTime.now()),
        (nutrition) => _nutrition = nutrition,
      ),
    ]);

    await checkInLoad;
    // A later read has overtaken this one; its answers are the ones to show.
    final anyFailed = failed.contains(true);
    if (!read.settle(failed: anyFailed)) return;
    // A refresh is also how a screen that failed earlier recovers.
    if (!anyFailed) _error = null;
    notifyListeners();
  }

  /// Reads the check-in card: the week on screen, or the current one.
  ///
  /// [keepWeek] is for a refresh, which re-reads the week the trainer is
  /// looking at rather than jumping them back to this one.
  Future<void> loadCheckIn({bool keepShown = false, bool keepWeek = false}) async {
    if (!keepWeek) _weekEnding = null;
    final read = _checkInReads.start(keepShown: keepShown);
    if (read.isLoad) {
      _checkInError = null;
      _notify();
    }
    try {
      final checkIn = await _repository.getClientCheckIn(
        clientId,
        weekEnding: _weekEnding,
      );
      if (!read.settle()) return;
      _checkIn = checkIn;
      _checkInError = null;
    } catch (e, stackTrace) {
      _logger.e(
        'Client detail check-in failed for client $clientId',
        error: e,
        stackTrace: stackTrace,
      );
      if (!read.settle(failed: true)) return;
      if (read.isLoad) _checkInError = ConsoleError.loadCheckIn;
    }
    _notify();
  }

  /// Steps the card to the week before ([direction] −1) or after (+1), where
  /// the server says there is one.
  Future<void> stepCheckInWeek(int direction) {
    final to = direction < 0
        ? _checkIn?.previousWeekEnding
        : _checkIn?.nextWeekEnding;
    if (to == null) return Future.value();
    _weekEnding = to;
    return loadCheckIn(keepWeek: true);
  }

  /// Marks the week on screen reviewed. The card changes only to what the
  /// server answers: a failed write leaves it as the server last confirmed it.
  Future<bool> markCheckInReviewed() async {
    final week = _checkIn?.weekEnding;
    if (week == null || _savingCheckIn) return false;
    return _writeCheckIn(() async {
      final updated = await _repository.markCheckInReviewed(clientId, week);
      // Only if the trainer is still on that week.
      if (_checkIn?.weekEnding == week) _checkIn = updated;
    }, ConsoleError.markCheckInReviewed);
  }

  /// Saves the check-in day (ISO weekday, null for off) and the macro it counts,
  /// then reads the current week again: a new day moves which week is current.
  Future<bool> saveCheckInSettings({
    required int? day,
    required CheckInMacro macro,
  }) async {
    if (_savingCheckIn) return false;
    final saved = await _writeCheckIn(
      () => _repository.setClientCheckInSettings(clientId, day: day, macro: macro),
      ConsoleError.saveCheckInSettings,
    );
    if (saved) await loadCheckIn(keepShown: true);
    return saved;
  }

  Future<bool> _writeCheckIn(
    Future<void> Function() body,
    ConsoleError failure,
  ) async {
    _savingCheckIn = true;
    _checkInWriteError = null;
    _notify();
    ConsoleError? failed;
    await _checkInReads.write(() async {
      try {
        await body();
      } catch (e, stackTrace) {
        _logger.e(
          'Check-in write failed for client $clientId',
          error: e,
          stackTrace: stackTrace,
        );
        // A lapsed licence makes the console read-only; retrying won't help.
        failed = e is DioException && e.response?.statusCode == 402
            ? ConsoleError.licenceLapsed
            : failure;
      }
    });
    _savingCheckIn = false;
    _checkInWriteError = failed;
    _notify();
    return failed == null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Runs one section's fetch, recording a failure without letting it take the others
  /// down, and returns whether it failed. [what] only ever reaches the log — the trainer
  /// sees the screen's error state, or on a refresh the "couldn't refresh" notice.
  Future<bool> _loadSection<T>(
    PaneRead read,
    String what,
    Future<T> Function() fetch,
    void Function(T value) apply,
  ) async {
    try {
      final value = await fetch();
      if (read.isCurrent) apply(value);
      return false;
    } catch (e, stackTrace) {
      _logger.e(
        'Client detail $what failed for client $clientId',
        error: e,
        stackTrace: stackTrace,
      );
      if (read.isCurrent && read.isLoad) _error = ConsoleError.loadClientDetail;
      return true;
    }
  }

  /// Net weight change across the logged history, or null with fewer than two
  /// entries (a single reading isn't a trend).
  double? get weightDelta {
    if (_weightHistory.length < 2) return null;
    return _weightHistory.last.weight - _weightHistory.first.weight;
  }

  /// Completed / planned across every attendance week the summary returned.
  double? get overallAdherence {
    final weeks = _workoutSummary?.attendance ?? const [];
    final planned = weeks.fold<int>(0, (sum, w) => sum + w.plannedSessions);
    if (planned == 0) return null;
    final completed = weeks.fold<int>(0, (sum, w) => sum + w.completedSessions);
    return completed / planned * 100;
  }
}
