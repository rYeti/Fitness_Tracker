part of 'sync_service.dart';

/// Body measurements: pushed like weight records, one row per day.
///
/// The push sends every field of a row (a whole-row PUT) and a value taken
/// back is sent as null, so once a row is sent the server holds exactly this
/// device's copy and there is nothing to read back afterwards — which is why
/// a measurement held back by the pull needs no `sync_refetch` entry, as for
/// weight. `docs/trainer-body-measurements.md`.
extension MeasurementSync on SyncService {
  Future<void> syncBodyMeasurements() async {
    final unsynced = await _db.bodyMeasurementDao.getUnsynced();
    if (unsynced.isEmpty) return;

    for (final record in unsynced) {
      try {
        switch (SyncStatus.fromDb(record.syncStatus)) {
          case SyncStatus.pending:
            await _syncNewMeasurement(record);
          case SyncStatus.pendingUpdate:
            await _syncUpdateMeasurement(record);
          case SyncStatus.pendingDelete:
            await _syncDeleteMeasurement(record);
          case SyncStatus.synced || SyncStatus.retired:
            break;
        }
      } catch (e) {
        _logger.w('Body measurement sync failed for local ${record.id}: $e');
      }
    }
  }

  Future<void> _syncNewMeasurement(BodyMeasurementRecordData record) async {
    final response = await _create(
      'api/BodyMeasurement',
      {'id': record.serverId, ...BodyMeasurementLimits.requestBody(record)},
      _db.bodyMeasurementRecord,
      [record.id],
    );
    if (response == null) return;
    final serverId = response.data['id'] as String;
    await _markSent(
      _db.bodyMeasurementRecord,
      record.id,
      serverId,
      record.localRev,
    );
    _logger.i('Synced new body measurement ${record.id} → server $serverId');
  }

  Future<void> _syncUpdateMeasurement(BodyMeasurementRecordData record) async {
    if (record.serverId == null) {
      await _syncNewMeasurement(record);
      return;
    }
    await _apiClient.put(
      'api/BodyMeasurement/${record.serverId}',
      data: BodyMeasurementLimits.requestBody(record),
    );
    await _markSent(
      _db.bodyMeasurementRecord,
      record.id,
      record.serverId!,
      record.localRev,
    );
    _logger.i(
      'Updated body measurement ${record.id} on server ${record.serverId}',
    );
  }

  Future<void> _syncDeleteMeasurement(BodyMeasurementRecordData record) async {
    if (record.serverId != null) {
      try {
        await _apiClient.delete('api/BodyMeasurement/${record.serverId}');
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        // Already gone: nothing left to send.
        if (code != 404 && code != 410) rethrow;
      }
    }
    await _db.untracked(() => _db.bodyMeasurementDao.remove(record.id));
  }

  /// Body measurements from a changes answer: a new one is inserted, a clean
  /// one takes the server's values, and a dirty one is held back for the push.
  Future<void> _pullBodyMeasurements(List<Map<String, dynamic>> list) async {
    await _applyEach('measurements', list, (m) async {
      final serverId = m['id'] as String;
      // Every field, null included: a value the server no longer holds is a
      // value that was taken back, and "absent" would leave it standing here.
      final fields = BodyMeasurementRecordCompanion(
        waistCm: Value(_cm(m['waistCm'])),
        hipsCm: Value(_cm(m['hipsCm'])),
        chestCm: Value(_cm(m['chestCm'])),
        upperArmCm: Value(_cm(m['upperArmCm'])),
        thighCm: Value(_cm(m['thighCm'])),
        bodyFatPercent: Value(_cm(m['bodyFatPercent'])),
        note: Value(m['note'] as String?),
      );
      final existing = await _db.bodyMeasurementDao.getByServerId(serverId);
      if (existing == null) {
        await _db.bodyMeasurementDao.add(
          fields.copyWith(
            date: Value(_wallClock(DateTime.parse(m['date'] as String))),
            syncStatus: Value(SyncStatus.synced.index),
            serverId: Value(serverId),
          ),
        );
        return;
      }
      if (SyncStatus.fromDb(existing.syncStatus).isDirty) {
        _holdBack('measurements', serverId);
        return;
      }
      // Not the date, for the reason a weight's is not: the push sends the
      // device's wall-clock time with no offset and the server stamps it UTC
      // as it stands, so the date it echoes is this device's date moved by
      // its time-zone offset.
      await (_db.update(_db.bodyMeasurementRecord)
        ..where((t) => t.id.equals(existing.id))).write(fields);
    });
    _logger.i('Pulled ${list.length} body measurements');
  }

  /// The server echoes the device's wall-clock time as a UTC instant; read as one, the day
  /// moves back west of Greenwich. Same clock face, in this device's zone.
  static DateTime _wallClock(DateTime echoed) => DateTime(
    echoed.year,
    echoed.month,
    echoed.day,
    echoed.hour,
    echoed.minute,
    echoed.second,
    echoed.millisecond,
  );

  static double? _cm(Object? value) => (value as num?)?.toDouble();
}
