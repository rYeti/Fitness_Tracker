import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/feature/body_measurements/data/body_measurement_repository.dart';
import 'package:ForgeForm/feature/body_measurements/presentation/providers/body_measurement_provider.dart';

/// The trainee's measurements read the database as a stream, so a pull that
/// brings an entry from another device reaches the screen with nobody asking.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<BodyMeasurementProvider> settled() async {
    final provider = BodyMeasurementProvider(db);
    addTearDown(provider.dispose);
    expect(provider.isLoading, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return provider;
  }

  MeasurementEntry entry(
    DateTime date,
    Map<BodyMeasure, double> values, {
    String? note,
  }) => MeasurementEntry(date: date, values: values, note: note);

  test('an empty load is not an error and is not loading', () async {
    final provider = await settled();

    expect(provider.isLoading, isFalse);
    expect(provider.hasError, isFalse);
    expect(provider.records, isEmpty);
  });

  test('lists newest first', () async {
    final provider = await settled();
    await provider.add(entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 86}));
    await provider.add(entry(DateTime(2026, 4, 1), {BodyMeasure.waist: 84}));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.records.map((r) => r.waistCm), [84, 86]);
  });

  test('an entry written by the sync engine appears without a reload',
      () async {
    final provider = await settled();

    await db.untracked(
      () => db.bodyMeasurementDao.add(
        BodyMeasurementRecordCompanion.insert(
          date: DateTime(2026, 3, 1),
          waistCm: const Value(86),
          syncStatus: Value(SyncStatus.synced.index),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.records, hasLength(1));
  });

  test('a row waiting to be deleted is not listed', () async {
    final provider = await settled();
    await provider.add(entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 86}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final id = provider.records.single.id;
    await db.customStatement(
      'UPDATE body_measurement_record SET sync_status = 1 WHERE id = $id',
    );

    await provider.delete(id);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.records, isEmpty);
    expect(
      (await db.bodyMeasurementDao.getById(id))!.syncStatus,
      SyncStatus.pendingDelete.index,
    );
  });

  group('latest and change', () {
    test('count only the entries that recorded the measure', () async {
      final provider = await settled();
      await provider.add(
        entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 90, BodyMeasure.hips: 100}),
      );
      await provider.add(entry(DateTime(2026, 3, 8), {BodyMeasure.hips: 99}));
      await provider.add(entry(DateTime(2026, 3, 15), {BodyMeasure.waist: 87.5}));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(provider.latest(BodyMeasure.waist), 87.5);
      expect(provider.change(BodyMeasure.waist), -2.5);
      expect(provider.latest(BodyMeasure.hips), 99);
      expect(provider.change(BodyMeasure.hips), -1);
      // Never measured: absent, not zero.
      expect(provider.latest(BodyMeasure.chest), isNull);
      expect(provider.change(BodyMeasure.chest), isNull);
    });

    test('a single reading is not a trend', () async {
      final provider = await settled();
      await provider.add(entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 90}));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(provider.latest(BodyMeasure.waist), 90);
      expect(provider.change(BodyMeasure.waist), isNull);
    });
  });

  test('editing clears a value the form no longer holds', () async {
    final provider = await settled();
    await provider.add(
      entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 90, BodyMeasure.hips: 100}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final id = provider.records.single.id;

    await provider.update(id, entry(DateTime(2026, 3, 1), {BodyMeasure.waist: 89}));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.records.single.waistCm, 89);
    expect(provider.records.single.hipsCm, isNull);
  });

  test('the selected measure is kept and notifies', () async {
    final provider = await settled();
    var notified = 0;
    provider.addListener(() => notified++);

    provider.select(BodyMeasure.hips);
    provider.select(BodyMeasure.hips);

    expect(provider.selected, BodyMeasure.hips);
    expect(notified, 1);
  });

  test('a read that fails is an error, distinguishable from empty, and '
      'retry reads again', () async {
    final repository = _Flaky(db);
    final provider = BodyMeasurementProvider(db, repository: repository);
    addTearDown(provider.dispose);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.isLoading, isFalse);
    expect(provider.hasError, isTrue);
    expect(provider.records, isEmpty);

    repository.failing = false;
    provider.retry();
    expect(provider.isLoading, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(provider.hasError, isFalse);
    expect(provider.isLoading, isFalse);
  });
}

class _Flaky extends BodyMeasurementRepository {
  _Flaky(super.db);

  bool failing = true;

  @override
  Stream<List<BodyMeasurementRecordData>> watchAll() =>
      failing ? Stream.error(Exception('boom')) : super.watchAll();
}
