import 'package:drift/native.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/models/exercise.dart';

/// A German phone drew every user- and trainer-made exercise with no name:
/// the API keeps a missing German name as `""`, the pull stores it, and the
/// old rule asked only `nameDe != null`. See
/// docs/test-phone-findings-2026-10.md §2.
void main() {
  Exercise exercise({String? nameDe, String? descriptionDe}) => Exercise(
    name: 'Back Squat',
    description: 'Barbell squat to depth',
    nameDe: nameDe,
    descriptionDe: descriptionDe,
    type: ExerciseType.strength,
    targetMuscleGroups: const [MuscleGroup.legs],
  );

  group('localizedName', () {
    test('an empty or blank German name falls back to English', () {
      expect(exercise(nameDe: '').localizedName('de'), 'Back Squat');
      expect(exercise(nameDe: '  ').localizedName('de'), 'Back Squat');
      expect(exercise().localizedName('de'), 'Back Squat');
    });

    test('a real German name is used on a German phone only', () {
      final e = exercise(nameDe: 'Kniebeuge mit Langhantel');
      expect(e.localizedName('de'), 'Kniebeuge mit Langhantel');
      expect(e.localizedName('en'), 'Back Squat');
    });

    test('an empty German description falls back to English', () {
      expect(
        exercise(descriptionDe: '').localizedDescription('de'),
        'Barbell squat to depth',
      );
    });
  });

  group('parseMuscleGroups', () {
    test('reads indices and skips what it cannot read', () {
      expect(parseMuscleGroups('0,4'), [MuscleGroup.chest, MuscleGroup.triceps]);
      expect(parseMuscleGroups(''), isEmpty);
      expect(parseMuscleGroups('Quads, Glutes'), isEmpty);
      expect(parseMuscleGroups('5, 99, x'), [MuscleGroup.legs]);
    });
  });

  group('the stored row', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<ExerciseTableData> insert(String muscleGroups, {String? nameDe}) async {
      final id = await db
          .into(db.exerciseTable)
          .insert(
            ExerciseTableCompanion.insert(
              name: 'Back Squat',
              type: ExerciseType.strength.index,
              targetMuscleGroups: muscleGroups,
              nameDe: Value(nameDe),
              isCustom: const Value(true),
            ),
          );
      return (db.select(db.exerciseTable)
            ..where((e) => e.id.equals(id)))
          .getSingle();
    }

    test('a trainer-made exercise (no muscle groups, nameDe "") still '
        'becomes a model with an English name', () async {
      final row = await insert('', nameDe: '');

      final model = db.exerciseDao.entityToModel(row);

      expect(model.targetMuscleGroups, isEmpty);
      expect(model.localizedName('de'), 'Back Squat');
      expect(row.localizedName('de'), 'Back Squat');
    });

    test('free-text muscle groups no longer throw', () async {
      final row = await insert('Quads, Glutes');

      expect(() => db.exerciseDao.entityToModel(row), returnsNormally);
    });

    // A type the app has no name for (a trainer's console write before the API
    // checked the range, or a newer server) reads as strength rather than
    // throwing a RangeError on every screen that lists the exercise. See
    // docs/security-client-data-hygiene.md.
    test('a type this build has no name for reads as strength', () async {
      final row = await insert('0');
      await (db.update(db.exerciseTable)..where((e) => e.id.equals(row.id)))
          .write(const ExerciseTableCompanion(type: Value(99)));
      final stored = await (db.select(db.exerciseTable)
            ..where((e) => e.id.equals(row.id)))
          .getSingle();

      expect(db.exerciseDao.entityToModel(stored).type, ExerciseType.strength);
      expect(Exercise.fromMap({'name': 'x', 'type': -1}).type,
          ExerciseType.strength);
    });
  });
}
