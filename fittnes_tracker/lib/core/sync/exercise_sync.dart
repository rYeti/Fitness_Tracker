part of 'sync_service.dart';

/// Custom exercises, and linking the built-in ones to the server's ids.
extension ExerciseSync on SyncService {
  Future<void> syncCustomExercises() async {
    final unsynced = await _db.exerciseDao.getUnsyncedCustomExercises();
    if (unsynced.isEmpty) return;

    for (final exercise in unsynced) {
      try {
        switch (SyncStatus.fromDb(exercise.syncStatus)) {
          case SyncStatus.pending:
            await _syncNewExercise(exercise);
          case SyncStatus.pendingUpdate:
            await _syncUpdateExercise(exercise);
          case SyncStatus.pendingDelete:
            await _syncDeleteExercise(exercise);
          case SyncStatus.synced || SyncStatus.retired:
            break;
        }
      } catch (e) {
        _logger.w('Exercise sync failed for local ${exercise.id}: $e');
      }
    }
  }

  Future<void> _syncNewExercise(ExerciseTableData e) async {
    final response = await _create(
      'api/Exercise/UserExercise',
      {'id': e.serverId, ..._exerciseBody(e)},
      _db.exerciseTable,
      [e.id],
    );
    if (response == null) return;
    final serverId = response.data['id'] as String;
    await _markSent(_db.exerciseTable, e.id, serverId, e.localRev);
    _logger.i('Synced new exercise ${e.id} → server $serverId');
  }

  Map<String, dynamic> _exerciseBody(ExerciseTableData e) => {
    'name': e.name,
    'description': e.description ?? '',
    'type': e.type,
    'targetMuscleGroups': e.targetMuscleGroups,
    'imageUrl': e.imageUrl ?? '',
    'isCustom': true,
    // Null for "no German name", never "". The API stores none as "" in a
    // non-null column, and used to refuse a null with 400, so this sent "";
    // a device that then stored the "" it got back had to treat blank as
    // missing everywhere. docs/trainee-screens-audit-2026-10.md, "After the review".
    'nameDe': _textOrNull(e.nameDe),
    'descriptionDe': _textOrNull(e.descriptionDe),
  };

  /// [value], or null when it is null or blank: how a German name or
  /// description the server holds as "" is stored on the device.
  static String? _textOrNull(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  Future<void> _syncUpdateExercise(ExerciseTableData e) async {
    if (e.serverId == null) {
      await _syncNewExercise(e);
      return;
    }
    await _apiClient.put(
      'api/Exercise/UserExercise/${e.serverId}',
      data: _exerciseBody(e),
    );
    await _markSent(_db.exerciseTable, e.id, e.serverId!, e.localRev);
    _logger.i('Updated exercise ${e.id} on server ${e.serverId}');
  }

  Future<void> _syncDeleteExercise(ExerciseTableData e) async {
    // Sent even if this exercise never reached the server: a pending delete no
    // longer says whether it did (every row has an id), and a 404 is the
    // answer that it didn't.
    if (e.serverId != null) {
      try {
        await _apiClient.delete('api/Exercise/UserExercise/${e.serverId}');
      } on DioException catch (err) {
        if (err.response?.statusCode != 404) rethrow;
      }
    }
    await _db.untracked(() => _db.exerciseDao.deleteExercise(e.id));
    if (e.serverId == null) return;
    _logger.i('Deleted exercise ${e.id} from server ${e.serverId}');
  }

  /// Fetches all system (non-custom) exercises from the server and stores their
  /// server Guid as `serverId` on the matching local exercise. This is
  /// required before pulling workouts, since workout exercises reference
  /// exercises by their server Guid — and before pushing one, which waits for
  /// its exercise to be linked (`_exerciseServerId`).
  ///
  /// A local built-in matches a server one by its name, exactly, ignoring
  /// case: the English name, else the server's German name. Nothing looser.
  /// The seed and the server's catalogue come from one list, so the names
  /// agree; a "last resort" that took the only unlinked exercise a substring
  /// search turned up could link "Squat" to "Front Squat", and every workout
  /// using it would then have gone up as the wrong lift.
  Future<void> _syncSystemExerciseIds() async {
    final response = await _apiClient.get('api/Exercise/AllExercises');
    final list = (response.data as List).cast<Map<String, dynamic>>();
    // When it was last asked for, whatever it matched: a built-in it never
    // matches would otherwise have it asked for on every pull
    // ([SyncService._needsCatalogue]).
    await _db
        .into(_db.syncMeta)
        .insertOnConflictUpdate(
          SyncMetaCompanion(
            id: const Value(1),
            catalogueFetchedAt: Value(DateTime.now()),
          ),
        );
    // Unlinked built-ins by lower-cased name, each claimed at most once.
    final unlinked = <String, List<ExerciseTableData>>{};
    for (final l in await _db.exerciseDao.getAllExercises()) {
      if (l.serverId != null || l.isCustom) continue;
      unlinked.putIfAbsent(l.name.toLowerCase(), () => []).add(l);
    }
    ExerciseTableData? claim(String? name) {
      if (name == null || name.isEmpty) return null;
      final candidates = unlinked[name.toLowerCase()];
      if (candidates == null || candidates.isEmpty) return null;
      return candidates.removeAt(0);
    }

    for (final e in list) {
      if (e['isCustom'] == true) continue;
      final serverId = e['id'] as String;
      final name = e['name'] as String;

      // Already in local DB with serverId — nothing to do.
      if (await _db.exerciseDao.getExerciseByServerId(serverId) != null) {
        continue;
      }

      final nameDe = _textOrNull(e['nameDe']);
      var match = claim(name);
      if (match == null) {
        match = claim(nameDe);
        if (match != null) {
          _logger.i(
            '_syncSystemExerciseIds: matched "${match.name}" to server "$name" '
            'via nameDe',
          );
        }
      }

      if (match != null) {
        await _db.exerciseDao.markExerciseSynced(match.id, serverId);
      } else {
        // No local match (e.g. fresh install, seed hasn't run yet) — create
        // from server data so workout exercise links can be resolved immediately.
        await _db.exerciseDao.saveExercise(
          ExerciseTableCompanion(
            name: Value(name),
            description: Value(e['description'] as String?),
            nameDe: Value(_textOrNull(e['nameDe'])),
            descriptionDe: Value(_textOrNull(e['descriptionDe'])),
            type: Value(exerciseTypeOf(e['type']).index),
            targetMuscleGroups: Value(e['targetMuscleGroups'] as String? ?? ''),
            imageUrl: Value(e['imageUrl'] as String?),
            isCustom: const Value(false),
            serverId: Value(serverId),
            syncStatus: const Value(1),
          ),
        );
      }
    }
  }

  /// Custom exercises from a changes answer: a new one is inserted, a clean
  /// one takes the server's fields, and a dirty one is held back for the push
  /// ([SyncService._holdBack]).
  Future<void> _pullCustomExercises(List<Map<String, dynamic>> list) =>
      _applyEach('custom exercises', list, (e) async {
        final serverId = e['id'] as String;
        final fields = ExerciseTableCompanion(
          name: Value(e['name'] as String),
          description: Value(e['description'] as String?),
          nameDe: Value(_textOrNull(e['nameDe'])),
          descriptionDe: Value(_textOrNull(e['descriptionDe'])),
          type: Value(exerciseTypeOf(e['type']).index),
          targetMuscleGroups: Value(e['targetMuscleGroups'] as String? ?? ''),
          imageUrl: Value(e['imageUrl'] as String?),
        );
        final existing = await _db.exerciseDao.getExerciseByServerId(serverId);
        if (existing == null) {
          await _db.exerciseDao.saveExercise(
            fields.copyWith(
              isCustom: const Value(true),
              serverId: Value(serverId),
              syncStatus: const Value(1),
            ),
          );
          _logger.i('Pulled exercise $serverId');
          return;
        }
        if (SyncStatus.fromDb(existing.syncStatus).isDirty) {
          _holdBack('custom exercises', serverId);
          return;
        }
        await (_db.update(_db.exerciseTable)
          ..where((t) => t.id.equals(existing.id))).write(fields);
      });

  /// A custom exercise deleted elsewhere (see [SyncService._goneElsewhere]).
  ///
  /// Deleted here unless a workout on this device still uses it. Then it
  /// stays as it is: the entries that name it would otherwise name nothing —
  /// foreign keys aren't enforced here — and on the server a workout exercise
  /// holds an exercise id only as an opaque reference, so nothing needs the
  /// exercise to exist there. Only an edit this device hasn't sent needs
  /// somewhere to land, so an exercise holding one takes a fresh id and is
  /// created again. One the user deleted here too simply goes.
  Future<void> _exerciseGone(String serverId) async {
    final e = await _db.exerciseDao.getExerciseByServerId(serverId);
    if (e == null || !e.isCustom) return;
    final status = SyncStatus.fromDb(e.syncStatus);
    final inUse =
        await (_db.select(_db.workoutExerciseTable)
              ..where((we) => we.exerciseId.equals(e.id))
              ..limit(1))
            .getSingleOrNull();
    if (inUse == null || status == SyncStatus.pendingDelete) {
      await _db.exerciseDao.deleteExercise(e.id);
    } else if (status.isDirty) {
      await _giveFreshId(_db.exerciseTable, e.id);
    }
  }
}
