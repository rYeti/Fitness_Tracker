part of 'sync_service.dart';

/// User settings and weight records.
extension BodySync on SyncService {
  /// Sends the settings when they changed since the server last took them.
  ///
  /// The endpoint is an upsert, so there is no create: a row this device made
  /// (`pending`) and one it edited (`pendingUpdate`) both go the same way.
  /// Marked synced only if nothing changed while the PUT was in flight
  /// ([SyncService._markSettingsSent]).
  Future<void> syncUserSettings() async {
    final settings = await _db.userSettingsDao.getSettings();
    if (settings == null) return;
    if (SyncStatus.fromDb(settings.syncStatus) == SyncStatus.synced) return;

    try {
      // Inside the API's ranges, or a value it refuses would hold the row,
      // and every setting with it, on the phone for good.
      await _apiClient.put(
        'api/UserSettings',
        data: UserSettingsLimits.requestBody(settings),
      );
      await _markSettingsSent(settings.id, settings.localRev);
      _logger.i('Synced user settings');
    } catch (e) {
      _logger.w('User settings sync failed: $e');
    }
  }

  /// [SyncService._markSent] for the settings row, which has no server id:
  /// synced only if `local_rev` is still the one that was sent.
  Future<void> _markSettingsSent(int localId, int sentRev) => _db.customUpdate(
    'UPDATE user_settings SET sync_status = 1 '
    'WHERE id = ? AND local_rev = ?',
    variables: [Variable.withInt(localId), Variable.withInt(sentRev)],
    updates: {_db.userSettings},
  );

  Future<void> syncWeightLogs() async {
    final unsynced = await _db.weightRecordDao.getUnsyncedRecords();
    if (unsynced.isEmpty) return;

    for (final record in unsynced) {
      try {
        switch (SyncStatus.fromDb(record.syncStatus)) {
          case SyncStatus.pending:
            await _syncNewWeight(record);
          case SyncStatus.pendingUpdate:
            await _syncUpdateWeight(record);
          case SyncStatus.pendingDelete:
            await _syncDeleteWeight(record);
          case SyncStatus.synced || SyncStatus.retired:
            break;
        }
      } catch (e) {
        _logger.w('Weight sync failed for local ${record.id}: $e');
      }
    }
  }

  Future<void> _syncNewWeight(WeightRecordData record) async {
    final response = await _create(
      'api/WeightTracking/TrackWeight',
      {
        'id': record.serverId,
        'date': record.date.toIso8601String(),
        'weight': record.weight,
        'note': record.note,
      },
      _db.weightRecord,
      [record.id],
    );
    if (response == null) return;
    final serverId = response.data['id'] as String;
    await _markSent(_db.weightRecord, record.id, serverId, record.localRev);
    _logger.i('Synced new weight record ${record.id} → server $serverId');
  }

  Future<void> _syncUpdateWeight(WeightRecordData record) async {
    if (record.serverId == null) {
      await _syncNewWeight(record);
      return;
    }
    await _apiClient.put(
      'api/WeightTracking/TrackWeight/${record.serverId}',
      data: {
        'date': record.date.toIso8601String(),
        'weight': record.weight,
        'note': record.note,
      },
    );
    await _markSent(
      _db.weightRecord,
      record.id,
      record.serverId!,
      record.localRev,
    );
    _logger.i(
      'Updated weight record ${record.id} on server ${record.serverId}',
    );
  }

  Future<void> _syncDeleteWeight(WeightRecordData record) async {
    if (record.serverId != null) {
      try {
        await _apiClient.delete(
          'api/WeightTracking/TrackWeight/${record.serverId}',
        );
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) rethrow;
      }
    }
    await _db.untracked(
      () => _db.weightRecordDao.deleteWeightRecord(record.id),
    );
    if (record.serverId == null) return;
    _logger.i(
      'Deleted weight record ${record.id} from server ${record.serverId}',
    );
  }

  /// Settings from a changes answer — null when they haven't changed — are
  /// taken whole, theme included, unless this device holds an edit it hasn't
  /// sent, which the push sends next and the server then takes.
  ///
  /// The trainer's targets (`trainerTargets`) are the exception: they are
  /// taken even then. The server owns them — the device never sends them, so
  /// there is no edit here for them to overwrite — and the cursor moves past
  /// this answer either way, so skipping them with the rest would leave a
  /// theme switch waiting to be sent holding back the trainer's change until
  /// the settings next changed on the server. Only an answer that names them
  /// writes them: one without the key (an older server) says nothing about
  /// them. See docs/trainer-nutrition-targets.md.
  ///
  /// Written [AppDatabase.untracked] and marked synced, so the write is not a
  /// local change: it neither dirties the row nor, through the scheduler,
  /// sends the server's own values straight back to it. The targets' column
  /// isn't a pushed one, so writing it alone never dirties the row either.
  ///
  /// Until schema 46 the row had no sync status and this only filled in a
  /// device that had none — without the theme. The scheduler, woken by that
  /// write, then PUT the row back with the default `light`, and a first
  /// sign-in on a new device reset the account's theme everywhere.
  Future<void> _pullUserSettings(Map<String, dynamic>? data) async {
    if (data == null) return;
    final targets = data.containsKey('trainerTargets')
        ? Value(NutritionTargets.fromJson(data['trainerTargets'])?.encode())
        : const Value<String?>.absent();
    await _db.untracked(() async {
      final existing = await _db.userSettingsDao.getSettings();
      if (existing != null &&
          SyncStatus.fromDb(existing.syncStatus) != SyncStatus.synced) {
        // An edit this device still has to send: the user's own fields stay
        // as they are, the trainer's targets don't wait for it. The server's
        // copy is read again once the edit is sent, because a push that
        // changes nothing isn't stamped and would never bring it back.
        _holdBack('settings', '');
        if (targets.present) {
          await (_db.update(_db.userSettings)
            ..where((t) => t.id.equals(existing.id))).write(
            UserSettingsCompanion(trainerTargetsJson: targets),
          );
        }
        return;
      }
      final theme = data['themeMode'] as String?;
      final fields = UserSettingsCompanion(
        dailyCalorieGoal: Value.absentIfNull(data['dailyCalorieGoal'] as int?),
        // The server stores what it was sent; a value this build doesn't
        // know is left out rather than stored as one it does.
        themeMode: Value.absentIfNull(
          UserSettingsLimits.themeModeOf(theme).name == theme ? theme : null,
        ),
        name: Value.absentIfNull(data['name'] as String?),
        age: Value.absentIfNull(data['age'] as int?),
        heightCm: Value.absentIfNull(data['heightCm'] as int?),
        sex: Value.absentIfNull(data['sex'] as String?),
        activityLevel: Value.absentIfNull(data['activityLevel'] as int?),
        goalType: Value.absentIfNull(data['goalType'] as int?),
        // Null is an answer here, "no goal set", not a missing field.
        startingWeight: data.containsKey('startingWeight')
            ? Value((data['startingWeight'] as num?)?.toDouble())
            : const Value.absent(),
        goalWeight: data.containsKey('goalWeight')
            ? Value((data['goalWeight'] as num?)?.toDouble())
            : const Value.absent(),
        trainerTargetsJson: targets,
        ownGoalsJson: data.containsKey('goals')
            ? Value(NutritionTargets.fromJson(data['goals'])?.encode())
            : const Value.absent(),
        syncStatus: Value(SyncStatus.synced.index),
      );
      if (existing == null) {
        await _db.into(_db.userSettings).insert(fields);
      } else {
        await (_db.update(_db.userSettings)
          ..where((t) => t.id.equals(existing.id))).write(fields);
      }
    });
    _logger.i('Pulled user settings from server');
  }

  /// Weight records from a changes answer: a new one is inserted, a clean one
  /// takes the server's values, and a dirty one is held back for the push.
  Future<void> _pullWeightLogs(List<Map<String, dynamic>> list) async {
    await _applyEach('weights', list, (w) async {
      final serverId = w['id'] as String;
      final fields = WeightRecordCompanion(
        weight: Value((w['weight'] as num).toDouble()),
        note: Value(w['note'] as String?),
      );
      final existing = await _db.weightRecordDao.getByServerId(serverId);
      if (existing == null) {
        await _db.weightRecordDao.addWeightRecord(
          fields.copyWith(
            date: Value(DateTime.parse(w['date'] as String)),
            syncStatus: Value(SyncStatus.synced.index),
            serverId: Value(serverId),
          ),
        );
        return;
      }
      if (SyncStatus.fromDb(existing.syncStatus).isDirty) {
        _holdBack('weights', serverId);
        return;
      }
      // Not the date. The push sends a record's local wall-clock time with
      // no offset, and the server stamps it UTC as it stands, so the date it
      // echoes back is this device's date moved by its time-zone offset:
      // written over a record logged here, west of Greenwich, it would move
      // the weigh-in to the day before.
      await (_db.update(_db.weightRecord)
        ..where((t) => t.id.equals(existing.id))).write(fields);
    });
    _logger.i('Pulled ${list.length} weight records');
  }
}
