import 'package:drift/drift.dart';

import 'sync_tables.dart';

/// One day's body measurements: tape measures in centimetres and a body-fat
/// percentage (`docs/trainer-body-measurements.md`).
///
/// Every value is nullable. A person who measures their waist on Monday and
/// their hips on Thursday has two entries with one value each, not two with a
/// zero in them: a zero is a reported measurement, and it draws a chart that
/// falls to the floor.
class BodyMeasurementRecord extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()();
  RealColumn get waistCm => real().nullable()();
  RealColumn get hipsCm => real().nullable()();
  RealColumn get chestCm => real().nullable()();
  RealColumn get upperArmCm => real().nullable()();
  RealColumn get thighCm => real().nullable()();
  RealColumn get bodyFatPercent => real().nullable()();
  TextColumn get note => text().nullable()();

  /// Maps to [SyncStatus] by index. Defaults to [SyncStatus.pending].
  IntColumn get syncStatus => integer().withDefault(const Constant(0))();

  /// Bumped by the database on every local change — see [SyncStatus] and
  /// `lib/core/sync/sync_triggers.dart`.
  IntColumn get localRev => integer().withDefault(const Constant(0))();

  /// The row's global id, minted on insert ([newSyncId]) or taken from the
  /// server on pull. Whether the server has it yet is [syncStatus]'s to say.
  TextColumn get serverId => text().nullable().clientDefault(newSyncId)();
}
