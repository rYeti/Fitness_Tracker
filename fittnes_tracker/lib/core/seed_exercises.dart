import 'package:drift/drift.dart';
import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/seed_exercises_data.dart';
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/core/models/exercise.dart';
import 'package:shared_preferences/shared_preferences.dart';

const exerciseSeedVersionPrefsKey = 'exercise_seed_version';

/// Populates the exercise table from the bundled seed data, and repairs rows
/// that predate a translation/description pass.
///
/// Gated on [kExerciseSeedVersion]: once a version has been applied this
/// returns after a single prefs read, without querying the database or even
/// materialising [kSeedExercises]. Previously every launch paid two full
/// 873-row table scans plus a per-row write loop, on the awaited startup path.
///
/// Still awaited in `main()`: with the gate the steady-state cost is
/// negligible, and it guarantees the table is populated before SyncService
/// starts matching server exercises against local ones by name.
Future<void> seedExercisesIfEmpty(AppDatabase db) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getInt(exerciseSeedVersionPrefsKey) ?? 0) >=
        kExerciseSeedVersion) {
      return;
    }

    // Cheap existence check — hydrating every row just to ask "any?" was the
    // first of the two scans.
    final count =
        await (db.selectOnly(db.exerciseTable)
              ..addColumns([db.exerciseTable.id.count()]))
            .map((row) => row.read(db.exerciseTable.id.count()) ?? 0)
            .getSingle();

    if (count == 0) {
      await _insertAll(db);
    } else {
      final existing = await db.exerciseDao.getAllExercises();
      await _refreshTranslations(db, existing);
      await _insertMissing(db, existing.map((e) => e.name).toSet());
    }

    await prefs.setInt(exerciseSeedVersionPrefsKey, kExerciseSeedVersion);
    AppLogger.i('Exercise seed applied (v$kExerciseSeedVersion)');
  } catch (e, st) {
    AppLogger.e('Exercise seed failed', e, st);
  }
}

Future<void> _insertAll(AppDatabase db) => _insert(db, kSeedExercises);

/// Inserts any seed exercise that is not yet present in the local DB.
Future<void> _insertMissing(AppDatabase db, Set<String> existingNames) {
  final missing =
      kSeedExercises.where((e) => !existingNames.contains(e.name)).toList();
  if (missing.isEmpty) return Future.value();
  return _insert(db, missing);
}

/// One batch rather than a write per exercise — 873 individual inserts each
/// took their own implicit transaction.
///
/// Built-in exercises are the server's rows, not this device's: each one's id
/// is the server's, stamped when `SyncService` matches it by name. So they are
/// inserted without one, where every other row gets a fresh id of its own.
///
/// New built-ins have no id until the pull fetches the catalogue, which it
/// does for "a workout waits on an unlinked built-in" at most once a day
/// (`sync_meta.catalogue_fetched_at`). The last fetch never saw these, so the
/// limit is lifted: a workout using one shouldn't wait a day to sync.
Future<void> _insert(AppDatabase db, List<Exercise> exercises) async {
  await db.customStatement(
    'UPDATE sync_meta SET catalogue_fetched_at = NULL',
  );
  await db.batch((batch) {
    batch.insertAll(
      db.exerciseTable,
      [
        for (final e in exercises)
          db.exerciseDao.modelToEntity(e).copyWith(serverId: const Value(null)),
      ],
      mode: InsertMode.insertOrReplace,
    );
  });
}

/// Brings every pre-existing built-in exercise's text and picture key up to
/// the bundled seed, matched by English name. Custom exercises are never
/// touched. Seed v3 added the keys (docs/built-in-exercise-images.md §4).
///
/// This used to fill in only what was *missing* (a null `nameDe`,
/// `descriptionDe` or `description`), which was right while the only thing a
/// new seed could add was a translation nobody had. It stopped being right
/// the moment a seed *corrected* one: seed v1's German came from a word-swap
/// script ("Lie Rücken on a Flachbank Bank…"), and every install that had
/// already run v1 held non-null German, so a fill-in-the-blanks pass would
/// have shipped the proper translation to new installs only. Bumping
/// [kExerciseSeedVersion] is the signal that the bundled text changed; this
/// runs only then, and writes a row only where its text differs.
/// docs/test-phone-findings-2026-10.md §1.
///
/// Built-in rows have no sync trigger (`sync_triggers.dart` pushes
/// `exercise_table` only `WHEN is_custom = 1`), so these updates don't dirty
/// anything and push nothing.
///
/// Takes the rows the caller already fetched — re-querying them here was the
/// second full table scan.
Future<void> _refreshTranslations(
  AppDatabase db,
  List<ExerciseTableData> all,
) async {
  final seedByName = {for (final ex in kSeedExercises) ex.name: ex};

  final stale = [
    for (final row in all)
      if (!row.isCustom)
        if (seedByName[row.name] case final seed?
            when row.nameDe != seed.nameDe ||
                row.descriptionDe != seed.descriptionDe ||
                row.description != seed.description ||
                row.imageUrl != seed.imageUrl)
          (id: row.id, seed: seed),
  ];
  if (stale.isEmpty) return;

  await db.batch((batch) {
    for (final (:id, :seed) in stale) {
      batch.update(
        db.exerciseTable,
        ExerciseTableCompanion(
          nameDe: Value(seed.nameDe),
          descriptionDe: Value(seed.descriptionDe),
          description: Value(seed.description),
          imageUrl: Value(seed.imageUrl),
        ),
        where: (e) => e.id.equals(id),
      );
    }
  });
}
