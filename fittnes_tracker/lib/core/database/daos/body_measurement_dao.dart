import 'package:drift/drift.dart';
import '../../app_database.dart';

part 'body_measurement_dao.g.dart';

/// Body measurements, newest first, without the ones waiting to be deleted.
@DriftAccessor(tables: [BodyMeasurementRecord])
class BodyMeasurementDao extends DatabaseAccessor<AppDatabase>
    with _$BodyMeasurementDaoMixin {
  BodyMeasurementDao(super.db);

  SimpleSelectStatement<$BodyMeasurementRecordTable, BodyMeasurementRecordData>
  get _visible =>
      select(bodyMeasurementRecord)
        ..where(
          (t) => t.syncStatus.isNotValue(SyncStatus.pendingDelete.index),
        )
        ..orderBy([
          (t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc),
          (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
        ]);

  Future<List<BodyMeasurementRecordData>> getAll() => _visible.get();

  Stream<List<BodyMeasurementRecordData>> watchAll() => _visible.watch();

  Future<BodyMeasurementRecordData?> getById(int id) =>
      (select(bodyMeasurementRecord)
        ..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<BodyMeasurementRecordData?> getByServerId(String serverId) =>
      (select(bodyMeasurementRecord)
            ..where((t) => t.serverId.equals(serverId))
            ..limit(1))
          .getSingleOrNull();

  Future<int> add(Insertable<BodyMeasurementRecordData> record) =>
      into(bodyMeasurementRecord).insert(record);

  Future<int> remove(int id) =>
      (delete(bodyMeasurementRecord)..where((t) => t.id.equals(id))).go();

  /// Marks a record [SyncStatus.pendingDelete], so the push issues the
  /// DELETE before the local row goes.
  Future<void> markPendingDelete(int id) =>
      (update(bodyMeasurementRecord)..where((t) => t.id.equals(id))).write(
        BodyMeasurementRecordCompanion(
          syncStatus: Value(SyncStatus.pendingDelete.index),
        ),
      );

  /// Every record the push has something to do for: pending, pendingUpdate
  /// or pendingDelete.
  Future<List<BodyMeasurementRecordData>> getUnsynced() =>
      (select(bodyMeasurementRecord)..where(
        (t) => t.syncStatus.isNotIn([
          SyncStatus.synced.index,
          SyncStatus.retired.index,
        ]),
      )).get();
}
