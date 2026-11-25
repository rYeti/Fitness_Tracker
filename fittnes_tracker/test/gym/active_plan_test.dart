// `show Value`: drift's own `isNull` collides with flutter_test's matcher.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';

/// One plan is active at a time, and the one the user chose
/// (`WorkoutPlanDao.setActivePlan`). See
/// docs/codebase-architecture-review-2026-10.md §15.4.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> plan(String name, {bool active = false, int syncStatus = 0}) =>
      db
          .into(db.workoutPlanTable)
          .insert(
            WorkoutPlanTableCompanion.insert(
              name: name,
              startDate: DateTime(2026, 11, 2),
              cyclePatternJson: '[]',
              isActive: Value(active),
              syncStatus: Value(syncStatus),
            ),
          );

  Future<List<int>> activeIds() async =>
      (await db.workoutPlanDao.getActivePlans()).map((p) => p.id).toList();

  test('choosing a plan leaves it the only active one', () async {
    final old = await plan('Upper/Lower', active: true);
    // Two active at once is what the old unguarded writes could leave behind.
    await plan('Push/Pull/Legs', active: true);
    final chosen = await plan('Full Body 3x');

    await db.workoutPlanDao.setActivePlan(chosen);
    expect(await activeIds(), [chosen]);

    await db.workoutPlanDao.setActivePlan(old);
    expect(await activeIds(), [old]);
  });

  test('choosing the active plan again changes nothing to push', () async {
    final active = await plan('Upper/Lower', active: true, syncStatus: 1);
    final other = await plan('Full Body 3x', syncStatus: 1);

    await db.workoutPlanDao.setActivePlan(active);

    final rows = await db.select(db.workoutPlanTable).get();
    expect({for (final p in rows) p.id: p.syncStatus}, {active: 1, other: 1});
    expect(await activeIds(), [active]);
  });
}
