import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:ForgeForm/feature/check_in/domain/check_in_models.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/core/utils/pane_reads.dart';

/// The check-in inbox: one row per client, where their week stands.
///
/// Owned by the console shell rather than by the Check-ins section, for the
/// reason chat's unread count is: its number is the section's nav badge and the
/// Dashboard's "to review" strip, and both have to be right whichever section
/// the trainer opened the console on. It is one request, one row per client,
/// refreshed whenever the console hears a client's data changed
/// (docs/trainer-console-loading.md).
class CheckInsProvider extends ChangeNotifier {
  final TrainerConsoleRepository _repository;
  final Logger _logger = Logger();
  final _reads = PaneReads();

  CheckInsProvider({TrainerConsoleRepository? repository})
    : _repository = repository ?? TrainerConsoleRepository();

  List<CheckInInboxRow> _rows = const [];
  ConsoleError? _error;
  bool _loaded = false;
  bool _disposed = false;

  List<CheckInInboxRow> get rows => _rows;
  bool get isLoading => _reads.isLoading;
  ConsoleError? get error => _error;

  /// Whether the inbox has been read at least once.
  bool get hasLoaded => _loaded;

  /// Whether the last refresh failed, so the rows shown are older than they
  /// could be.
  bool get refreshFailed => _reads.refreshFailed && _error == null;

  /// How many clients have answered and are waiting for the trainer.
  int get toReview =>
      _rows.where((r) => r.status == CheckInStatus.submitted).length;

  /// The clients still waiting, in inbox order: where "Next client" goes.
  List<CheckInInboxRow> get queue =>
      _rows.where((r) => r.status == CheckInStatus.submitted).toList();

  Future<void> load({bool keepShown = false}) async {
    final read = _reads.start(keepShown: keepShown);
    if (read.isLoad) {
      _error = null;
      _notify();
    }
    try {
      final rows = await _repository.getCheckInInbox();
      if (!read.settle()) return;
      _rows = rows;
      _loaded = true;
      _error = null;
    } catch (e, stackTrace) {
      _logger.e('Check-in inbox failed', error: e, stackTrace: stackTrace);
      if (!read.settle(failed: true)) return;
      if (read.isLoad) _error = ConsoleError.loadCheckIns;
    }
    _notify();
  }

  /// The trainer's standard check-in questions. Read by the questions sheet
  /// each time it opens; throws on failure.
  Future<List<CheckInQuestion>> loadStandardQuestions() =>
      _repository.getCheckInQuestions();

  /// Saves the trainer's standard questions. Returns the set as stored, or
  /// why it wasn't.
  Future<(List<CheckInQuestion>?, ConsoleError?)> saveStandardQuestions(
    List<CheckInQuestion> questions,
  ) async {
    try {
      return (await _repository.setCheckInQuestions(questions), null);
    } catch (e, stackTrace) {
      _logger.e('Saving check-in questions failed', error: e, stackTrace: stackTrace);
      // A lapsed licence makes the console read-only; retrying won't help.
      return (
        null,
        e is DioException && e.response?.statusCode == 402
            ? ConsoleError.licenceLapsed
            : ConsoleError.saveCheckInQuestions,
      );
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
