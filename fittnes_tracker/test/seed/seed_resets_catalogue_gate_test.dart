import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/seed_exercises.dart';
import 'package:ForgeForm/core/seed_exercises_data.dart';

/// The pull asks for the built-in catalogue at most once a day for a workout
/// that waits on a built-in not linked yet (`sync_meta.catalogue_fetched_at`,
/// docs/mobile-data-usage.md §6). An app update that seeds new built-ins makes
/// exactly that case for a reason the last fetch couldn't have known about:
/// a workout using one would wait up to a day to sync. Seeding new ones lifts
/// the day's limit.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> catalogueFetchedJustNow() => db
      .into(db.syncMeta)
      .insertOnConflictUpdate(
        SyncMetaCompanion(
          id: const Value(1),
          changesCursor: const Value('2026-09-30T10:00:00Z'),
          catalogueFetchedAt: Value(DateTime.now()),
        ),
      );

  test('a seed that adds built-ins lets the next pull ask at once', () async {
    SharedPreferences.setMockInitialValues({});
    await catalogueFetchedJustNow();

    await seedExercisesIfEmpty(db);

    final meta = await db.select(db.syncMeta).getSingle();
    expect(meta.catalogueFetchedAt, isNull);
    expect(meta.changesCursor, '2026-09-30T10:00:00Z', reason: 'untouched');
  });

  test('a launch with nothing to seed leaves the limit alone', () async {
    SharedPreferences.setMockInitialValues({
      'exercise_seed_version': kExerciseSeedVersion,
    });
    await catalogueFetchedJustNow();

    await seedExercisesIfEmpty(db);

    final meta = await db.select(db.syncMeta).getSingle();
    expect(meta.catalogueFetchedAt, isNotNull);
  });
}
