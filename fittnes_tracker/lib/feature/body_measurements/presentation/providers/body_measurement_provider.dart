import 'dart:async';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/measurements/body_measurement_limits.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/feature/body_measurements/data/body_measurement_repository.dart';
import 'package:flutter/foundation.dart';

/// The trainee's body measurements, newest first.
///
/// Reads the database as a stream, so an entry saved here, one a pull brings
/// from another device and one deleted elsewhere all reach the screen without
/// anyone calling `reload()` — the weight screen needs that call after every
/// pull, and a provider that must be told is a provider somebody forgets.
class BodyMeasurementProvider extends ChangeNotifier {
  /// [repository] is the seam for a test that needs the read to fail.
  BodyMeasurementProvider(AppDatabase db, {BodyMeasurementRepository? repository})
    : _repository = repository ?? BodyMeasurementRepository(db) {
    _subscribe();
  }

  final BodyMeasurementRepository _repository;
  StreamSubscription<List<BodyMeasurementRecordData>>? _subscription;

  List<BodyMeasurementRecordData> _records = [];
  bool _isLoading = true;

  /// Non-null when the last read failed. Checked before "empty": a failed
  /// read must not tell the user they have never measured anything.
  Object? _loadError;
  BodyMeasure _selected = BodyMeasure.waist;

  List<BodyMeasurementRecordData> get records => _records;
  bool get isLoading => _isLoading;
  bool get hasError => _loadError != null;

  /// The measure the chart draws.
  BodyMeasure get selected => _selected;

  void select(BodyMeasure measure) {
    if (measure == _selected) return;
    _selected = measure;
    notifyListeners();
  }

  void _subscribe() {
    _subscription?.cancel();
    _isLoading = true;
    _loadError = null;
    _subscription = _repository.watchAll().listen(
      (rows) {
        _records = rows;
        _isLoading = false;
        _loadError = null;
        notifyListeners();
      },
      onError: (Object e) {
        AppLogger.i('Error loading body measurements: $e');
        _loadError = e;
        _isLoading = false;
        notifyListeners();
      },
    );
  }

  /// Wired to the error state's retry action.
  void retry() {
    _subscribe();
    notifyListeners();
  }

  Future<void> add(MeasurementEntry entry) => _repository.add(entry);

  Future<void> update(int id, MeasurementEntry entry) =>
      _repository.update(id, entry);

  Future<void> delete(int id) => _repository.delete(id);

  /// The entries that recorded [measure], oldest first — what the chart draws
  /// and the change is measured across.
  List<BodyMeasurementRecordData> readings(BodyMeasure measure) =>
      _records.where((r) => measure.of(r) != null).toList().reversed.toList();

  /// The newest reading of [measure], or null if it was never recorded.
  double? latest(BodyMeasure measure) {
    final all = readings(measure);
    return all.isEmpty ? null : measure.of(all.last);
  }

  /// How [measure] changed from its first reading to its newest, or null
  /// with fewer than two readings (a single reading is not a trend).
  double? change(BodyMeasure measure) {
    final all = readings(measure);
    if (all.length < 2) return null;
    return measure.of(all.last)! - measure.of(all.first)!;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
