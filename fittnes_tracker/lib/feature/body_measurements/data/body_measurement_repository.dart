import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:drift/drift.dart';

/// What the entry form hands over: a day, the values it holds and a note.
/// A measure the entry does not hold is absent from [values], never zero.
class MeasurementEntry {
  const MeasurementEntry({required this.date, required this.values, this.note});

  final DateTime date;
  final Map<BodyMeasure, double> values;
  final String? note;

  BodyMeasurementRecordCompanion toCompanion() =>
      BodyMeasurementRecordCompanion(
        date: Value(date),
        // Every column, null included: an edit that clears a value must
        // write the clear, and `Value.absent()` would leave it standing.
        waistCm: Value(values[BodyMeasure.waist]),
        hipsCm: Value(values[BodyMeasure.hips]),
        chestCm: Value(values[BodyMeasure.chest]),
        upperArmCm: Value(values[BodyMeasure.upperArm]),
        thighCm: Value(values[BodyMeasure.thigh]),
        bodyFatPercent: Value(values[BodyMeasure.bodyFat]),
        note: Value(note),
      );
}

class BodyMeasurementRepository {
  BodyMeasurementRepository(this.db);

  final AppDatabase db;

  Stream<List<BodyMeasurementRecordData>> watchAll() =>
      db.bodyMeasurementDao.watchAll();

  Future<List<BodyMeasurementRecordData>> getAll() =>
      db.bodyMeasurementDao.getAll();

  Future<int> add(MeasurementEntry entry) =>
      db.bodyMeasurementDao.add(entry.toCompanion());

  /// Only what the form holds. The database marks a synced record
  /// pendingUpdate by itself (`lib/core/sync/sync_triggers.dart`).
  Future<bool> update(int id, MeasurementEntry entry) async {
    final updated = await (db.update(db.bodyMeasurementRecord)
      ..where((t) => t.id.equals(id))).write(entry.toCompanion());
    return updated > 0;
  }

  Future<void> delete(int id) async {
    final existing = await db.bodyMeasurementDao.getById(id);
    if (existing == null) return;

    // Every record has a server id from the moment it is made, so it is the
    // status that says whether the server has it.
    if (SyncStatus.fromDb(existing.syncStatus).isOnServer) {
      // Marked, not removed: the push sends the DELETE first.
      await db.bodyMeasurementDao.markPendingDelete(id);
    } else {
      // Not confirmed on the server — removed now. The database still records
      // a DELETE for its id: a create whose answer was lost may have stored
      // it there all the same.
      await db.bodyMeasurementDao.remove(id);
    }
  }
}
