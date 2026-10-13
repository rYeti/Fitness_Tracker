import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/dao/meal_template_dao.dart';
import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/core/sync/sync_service.dart';
import 'package:ForgeForm/feature/body_measurements/data/body_measurement_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Body measurements through the sync engine: a synced table modelled on the
/// weight record, with the same rules — the device mints the id, the database
/// marks a row dirty by itself, the pull never overwrites a dirty row or a
/// date, and a delete is known only from a tombstone or a 410.
/// `docs/trainer-body-measurements.md`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeApiClient api;
  late SyncService sync;
  late BodyMeasurementRepository repo;

  const path = 'api/BodyMeasurement';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncService.resetForTesting();
    db = AppDatabase.test(NativeDatabase.memory());
    api = FakeApiClient()..stubEmptyPull();
    sync = SyncService(
      db: db,
      apiClient: api,
      mealTemplateDao: MealTemplateDao(db),
    );
    repo = BodyMeasurementRepository(db);
  });

  tearDown(() => db.close());

  final day = DateTime(2026, 3, 2);

  Future<BodyMeasurementRecordData> row(int id) => db.bodyMeasurementDao
      .getById(id)
      .then((r) => r!);

  Map<String, dynamic> serverEntry(
    String id, {
    num? waist,
    num? hips,
    String? note,
  }) => {
    'id': id,
    'date': '2026-03-02T00:00:00Z',
    'waistCm': waist,
    'hipsCm': hips,
    'chestCm': null,
    'upperArmCm': null,
    'thighCm': null,
    'bodyFatPercent': null,
    'note': note,
  };

  void nextAnswer(void Function(Map<String, dynamic>) fill) {
    api.changes
      ..clear()
      ..addAll(FakeApiClient.emptyChanges(cursor: '2026-04-01T00:00:00.000Z'));
    fill(api.changes);
  }

  Future<int> syncedEntry(String serverId, {double waist = 84.5}) =>
      db.untracked(
        () => db.bodyMeasurementDao.add(
          BodyMeasurementRecordCompanion.insert(
            date: day,
            waistCm: Value(waist),
            serverId: Value(serverId),
            syncStatus: Value(SyncStatus.synced.index),
          ),
        ),
      );

  group('the push', () {
    test('creates under the id minted at insert, sending a value the entry '
        'does not hold as null', () async {
      final id = await repo.add(
        MeasurementEntry(
          date: day,
          values: {BodyMeasure.waist: 84.5, BodyMeasure.bodyFat: 21.4},
          note: 'morning',
        ),
      );
      final minted = (await row(id)).serverId;

      await sync.syncAll();

      final sent = api.posts.singleWhere((p) => p.path == path).data as Map;
      expect(sent['id'], minted);
      expect(sent['waistCm'], 84.5);
      expect(sent['bodyFatPercent'], 21.4);
      // Not zero: a zero is a reported measurement.
      expect(sent.containsKey('hipsCm'), isTrue);
      expect(sent['hipsCm'], isNull);
      expect(sent['note'], 'morning');
      expect((await row(id)).syncStatus, SyncStatus.synced.index);
    });

    test('an edit is a whole-row PUT, and a value taken back is sent as '
        'null', () async {
      final id = await syncedEntry('server-m1');
      await db.untracked(
        () => (db.update(db.bodyMeasurementRecord)
          ..where((t) => t.id.equals(id))).write(
          const BodyMeasurementRecordCompanion(hipsCm: Value(99)),
        ),
      );

      await repo.update(
        id,
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.0}),
      );
      expect((await row(id)).syncStatus, SyncStatus.pendingUpdate.index);
      await sync.syncAll();

      final put = api.puts.singleWhere((p) => p.path == '$path/server-m1');
      expect((put.data as Map)['waistCm'], 84.0);
      expect((put.data as Map)['hipsCm'], isNull);
      expect((await row(id)).syncStatus, SyncStatus.synced.index);
    });

    test('a value outside the API\'s range is sent at the nearest end, not '
        'refused: a refused row would be stuck on the phone', () async {
      final id = await db.bodyMeasurementDao.add(
        BodyMeasurementRecordCompanion.insert(
          date: day,
          waistCm: const Value(5),
          upperArmCm: const Value(900),
          bodyFatPercent: const Value(0),
          note: Value('x' * 1500),
        ),
      );

      await sync.syncAll();

      final sent = api.posts.singleWhere((p) => p.path == path).data as Map;
      expect(sent['waistCm'], 20);
      expect(sent['upperArmCm'], 100);
      expect(sent['bodyFatPercent'], 1);
      expect((sent['note'] as String).length, 1000);
      expect((await row(id)).syncStatus, SyncStatus.synced.index);
    });

    test('a delete of a pushed row is a DELETE, and only then goes', () async {
      final id = await syncedEntry('server-m1');

      await repo.delete(id);
      expect((await row(id)).syncStatus, SyncStatus.pendingDelete.index);
      await sync.syncAll();

      expect(api.deletes, ['$path/server-m1']);
      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
      expect(await db.select(db.syncDeletionTable).get(), isEmpty);
    });

    test('an already deleted row (404) is not an error', () async {
      final id = await syncedEntry('server-m1');
      api.deleteStatuses['$path/server-m1'] = 404;

      await repo.delete(id);
      await sync.syncAll();

      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
    });

    test('a row never pushed is removed at once, and the database still '
        'records a DELETE for its id', () async {
      final id = await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.hips: 99}),
      );
      final minted = (await row(id)).serverId;

      await repo.delete(id);

      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
      expect(
        (await db.select(db.syncDeletionTable).get()).map((d) => d.serverId),
        [minted],
      );
      expect((await db.select(db.syncDeletionTable).get()).single.kind,
          'bodyMeasurement');
      await sync.syncAll();
      expect(api.deletes, ['$path/$minted']);
    });

    test('a create whose answer was lost is deleted there too if the row is '
        'deleted before the next push', () async {
      final id = await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.5}),
      );
      final minted = (await row(id)).serverId!;
      // The server stores the POST; its answer never arrives.
      api.postsLosingResponse.add(path);
      await sync.syncAll();
      expect((await row(id)).syncStatus, SyncStatus.pending.index);

      await repo.delete(id);
      await sync.syncAll();

      expect(api.deletes, ['$path/$minted']);
      expect(api.posts.where((p) => p.path == path), hasLength(1));
      expect(await db.select(db.syncDeletionTable).get(), isEmpty);
    });

    test('an id the server refuses (409) is replaced and the row created '
        'under the new one next time', () async {
      final id = await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.5}),
      );
      final refused = (await row(id)).serverId;
      api.postStatuses[path] = 409;

      await sync.syncAll();

      final fresh = (await row(id)).serverId;
      expect(fresh, isNot(refused));
      expect((await row(id)).syncStatus, SyncStatus.pending.index);

      api.postStatuses.clear();
      await sync.syncAll();
      expect((api.posts.last.data as Map)['id'], fresh);
      expect((await row(id)).syncStatus, SyncStatus.synced.index);
    });

    test('a create answered 410 (deleted on another device) deletes the '
        'row and is not sent again', () async {
      final id = await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.5}),
      );
      api.deletedIds.add((await row(id)).serverId!);

      await sync.syncAll();
      await sync.syncAll();

      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
      expect(api.posts.where((p) => p.path == path), hasLength(1));
      expect(await db.select(db.syncDeletionTable).get(), isEmpty);
    });

    test('an edit made while the PUT is in flight is not marked sent',
        () async {
      final id = await syncedEntry('server-m1');
      await repo.update(
        id,
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.0}),
      );
      api.duringPut = (_) async {
        await repo.update(
          id,
          MeasurementEntry(date: day, values: {BodyMeasure.waist: 83.0}),
        );
      };

      await sync.syncAll();

      final after = await row(id);
      expect(after.waistCm, 83.0);
      expect(after.syncStatus, SyncStatus.pendingUpdate.index);
    });

    test('is counted as unsent work until it is sent', () async {
      await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.5}),
      );
      expect(await db.countUnsyncedChanges(includeChat: false), 1);

      await sync.syncAll();

      expect(await db.countUnsyncedChanges(includeChat: false), 0);
    });

    test('is emptied with the rest of the account on sign-out, without '
        'recording a DELETE', () async {
      await repo.add(
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 84.5}),
      );
      await syncedEntry('server-m1');

      await db.clearAllUserData();

      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
      expect(await db.select(db.syncDeletionTable).get(), isEmpty);
    });
  });

  group('the pull', () {
    test('inserts a new entry, nulls included, as synced', () async {
      nextAnswer((c) {
        c['bodyMeasurements'] = [
          serverEntry('server-m1', waist: 84.5, note: 'morning'),
        ];
      });

      await sync.pullAll();

      final r = (await db.select(db.bodyMeasurementRecord).get()).single;
      expect(r.waistCm, 84.5);
      expect(r.hipsCm, isNull);
      expect(r.note, 'morning');
      expect(r.serverId, 'server-m1');
      expect(r.syncStatus, SyncStatus.synced.index);
      // The server's copy is not a local edit: nothing to push back.
      expect(await db.countUnsyncedChanges(includeChat: false), 0);
    });

    test('a new entry lands on the day it was recorded, whatever the '
        'time zone', () async {
      // The push sends wall-clock time with no offset and the server echoes it
      // as UTC: stored as that instant, the day moves back west of Greenwich.
      nextAnswer((c) {
        c['bodyMeasurements'] = [serverEntry('server-m1', waist: 84.5)];
      });

      await sync.pullAll();

      final r = (await db.select(db.bodyMeasurementRecord).get()).single;
      expect(r.date, day);
    });

    test('a clean entry takes the server\'s values, a value the server no '
        'longer holds included, and keeps its date', () async {
      final id = await syncedEntry('server-m1');
      await db.untracked(
        () => (db.update(db.bodyMeasurementRecord)
          ..where((t) => t.id.equals(id))).write(
          const BodyMeasurementRecordCompanion(hipsCm: Value(99)),
        ),
      );
      nextAnswer((c) {
        // Another device took the hips back and changed the waist.
        c['bodyMeasurements'] = [serverEntry('server-m1', waist: 83.0)];
      });

      await sync.pullAll();

      final r = await row(id);
      expect(r.waistCm, 83.0);
      expect(r.hipsCm, isNull);
      expect(r.date, day, reason: 'the date echoed is shifted by the offset');
      expect(r.syncStatus, SyncStatus.synced.index);
    });

    test('a dirty entry is held back for its push, and the cursor still '
        'moves', () async {
      final id = await syncedEntry('server-m1');
      await repo.update(
        id,
        MeasurementEntry(date: day, values: {BodyMeasure.waist: 81.0}),
      );
      nextAnswer((c) {
        c['bodyMeasurements'] = [serverEntry('server-m1', waist: 83.0)];
      });

      await sync.pullAll();

      final r = await row(id);
      expect(r.waistCm, 81.0);
      expect(r.syncStatus, SyncStatus.pendingUpdate.index);
      expect(
        (await db.select(db.syncMeta).getSingle()).changesCursor,
        '2026-04-01T00:00:00.000Z',
      );
      expect(await db.select(db.syncRefetch).get(), isEmpty);
    });

    test('a tombstone deletes the entry, and records no DELETE', () async {
      await syncedEntry('server-m1');
      nextAnswer((c) {
        c['deleted'] = [
          {
            'entityType': 'bodyMeasurement',
            'entityId': 'server-m1',
            'deletedAt': '2026-03-30T00:00:00Z',
          },
        ];
      });

      await sync.pullAll();

      expect(await db.select(db.bodyMeasurementRecord).get(), isEmpty);
      expect(await db.select(db.syncDeletionTable).get(), isEmpty);
    });

    test('an entry whose delete is waiting to be sent is not brought back',
        () async {
      final id = await syncedEntry('server-m1');
      await repo.delete(id);
      nextAnswer((c) {
        c['bodyMeasurements'] = [serverEntry('server-m1', waist: 84.5)];
      });

      await sync.pullAll();

      expect((await row(id)).syncStatus, SyncStatus.pendingDelete.index);
    });

    test('the same entry twice is one row', () async {
      nextAnswer((c) {
        c['bodyMeasurements'] = [
          serverEntry('server-m1', waist: 84.5),
          serverEntry('server-m1', waist: 84.5),
        ];
      });

      await sync.pullAll();

      expect(await db.select(db.bodyMeasurementRecord).get(), hasLength(1));
    });
  });
}
