import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:ForgeForm/feature/progress_photos/domain/progress_photo.dart';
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
  ClientMeasurements? _measurements;
  bool _measurementsFailed = false;
  ProgressPhotoList? _photos;
  bool _photosFailed = false;
  ConsoleError? _error;
  final _reads = PaneReads();

  ClientWorkoutSummary? get workoutSummary => _workoutSummary;
  List<ClientWeightEntry> get weightHistory => _weightHistory;
  ClientNutritionSummary? get nutrition => _nutrition;

  /// The client's body measurements, or null if they have not loaded.
  /// [ClientMeasurements.locked] when the client is not entitled — the
  /// server then sent no values.
  ClientMeasurements? get measurements => _measurements;

  /// Whether the last read of the measurements failed and there is nothing
  /// older to show. Only this card has an error state of its own: one failing
  /// endpoint costs its card, not the client's whole picture.
  bool get measurementsFailed => _measurementsFailed && _measurements == null;

  /// The client's progress photos, or null if they have not loaded. Not a
  /// synced area: nothing tells the console a photo was added, so it is read
  /// again with everything else on focus and reconnect.
  ProgressPhotoList? get photos => _photos;

  /// Like [measurementsFailed]: only the photos card shows this.
  bool get photosFailed => _photosFailed && _photos == null;
  bool get isLoading => _reads.isLoading;
  ConsoleError? get error => _error;

  /// Whether any section of the last refresh failed, so what it shows is
  /// older than it could be.
  bool get refreshFailed => _reads.refreshFailed;

  /// Whether any of the three core sections (training, weight, nutrition) came
  /// back. Lets the screen show what did load instead of blanking on a single
  /// failed endpoint. Measurements and photos are not counted: they have a failed
  /// state and a retry of their own, and counting them would show a failed load
  /// of the client's training as empty cards and dashes.
  bool get hasAnyData =>
      _workoutSummary != null ||
      _weightHistory.isNotEmpty ||
      _nutrition != null;

  /// Fetches the five sources this screen composes, in parallel and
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
  ///
  /// [includePhotos] false leaves the photos as they are. Each read of them
  /// mints new signed URLs, `Image.network` caches by URL, and so every read
  /// downloads the whole strip again: only focus, a reconnect, a retry and the
  /// first load ask for it, never a change to one of the client's data areas.
  Future<void> load({bool keepShown = false, bool includePhotos = true}) async {
    final read = _reads.start(keepShown: keepShown);
    if (read.isLoad) {
      _error = null;
      notifyListeners();
    }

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
      _loadSection(
        read,
        'measurements',
        () => _repository.getClientMeasurements(clientId),
        (measurements) => _measurements = measurements,
        onSettled: (failed) => _measurementsFailed = failed,
      ),
      if (includePhotos)
        _loadSection(
          read,
          'progress photos',
          () => _repository.getClientPhotos(clientId),
          (photos) => _photos = photos,
          onSettled: (failed) => _photosFailed = failed,
        ),
    ]);

    // A later read has overtaken this one; its answers are the ones to show.
    final anyFailed = failed.contains(true);
    if (!read.settle(failed: anyFailed)) return;
    // A refresh is also how a screen that failed earlier recovers.
    if (!anyFailed) _error = null;
    notifyListeners();
  }

  /// Runs one section's fetch, recording a failure without letting it take the others
  /// down, and returns whether it failed. [what] only ever reaches the log — the trainer
  /// sees the screen's error state, or on a refresh the "couldn't refresh" notice.
  Future<bool> _loadSection<T>(
    PaneRead read,
    String what,
    Future<T> Function() fetch,
    void Function(T value) apply, {
    void Function(bool failed)? onSettled,
  }) async {
    try {
      final value = await fetch();
      if (read.isCurrent) {
        apply(value);
        onSettled?.call(false);
      }
      return false;
    } catch (e, stackTrace) {
      if (read.isCurrent) onSettled?.call(true);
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
