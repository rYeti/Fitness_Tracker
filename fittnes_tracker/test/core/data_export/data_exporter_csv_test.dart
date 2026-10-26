import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/data_export/data_exporter.dart';
import 'package:csv/csv.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// A CSV export holds text other people wrote: an exercise a trainer created,
/// a food name from Open Food Facts. A spreadsheet reads a cell that starts
/// with `=`, `+`, `-` or `@` as a formula, so each export neutralises such a
/// cell with a leading `'` and leaves numbers as numbers. See
/// docs/security-client-data-hygiene.md.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.test(NativeDatabase.memory()));
  tearDown(() => db.close());

  const formula = '=HYPERLINK("http://example.invalid","x")';

  List<List<dynamic>> parse(String csv) => const CsvToListConverter(
    eol: '\r\n',
    shouldParseNumbers: false,
  ).convert(csv);

  Future<void> logMeal(String food, String category) async {
    final foodId = await db
        .into(db.foodItem)
        .insert(
          FoodItemCompanion.insert(
            name: food,
            calories: 120,
            protein: 4,
            carbs: 20,
            fat: 2,
          ),
        );
    await db
        .into(db.mealTable)
        .insert(
          MealTableCompanion.insert(
            date: DateTime.utc(2026, 10, 1),
            category: category,
            foodItemId: foodId,
          ),
        );
  }

  test('a workout export neutralises a formula in an exercise name and a '
      'note, and leaves a negative number a number', () async {
    final exerciseId = await db
        .into(db.exerciseTable)
        .insert(
          ExerciseTableCompanion.insert(
            name: formula,
            type: 0,
            targetMuscleGroups: '0',
          ),
        );
    final workoutId = await db
        .into(db.workoutTable)
        .insert(WorkoutTableCompanion.insert(name: 'Push Day', difficulty: 0));
    final weId = await db
        .into(db.workoutExerciseTable)
        .insert(
          WorkoutExerciseTableCompanion.insert(
            workoutId: workoutId,
            exerciseId: exerciseId,
            orderPosition: 0,
          ),
        );
    final swId = await db
        .into(db.scheduledWorkoutTable)
        .insert(
          ScheduledWorkoutTableCompanion.insert(
            workoutId: workoutId,
            scheduledDate: DateTime.utc(2026, 10, 1),
          ),
        );
    final sweId = await db
        .into(db.scheduledWorkoutExerciseTable)
        .insert(
          ScheduledWorkoutExerciseTableCompanion.insert(
            scheduledWorkoutId: swId,
            workoutExerciseId: weId,
          ),
        );
    await db
        .into(db.workoutSetTable)
        .insert(
          WorkoutSetTableCompanion.insert(
            scheduledWorkoutExerciseId: sweId,
            setNumber: 1,
            reps: const Value(8),
            weight: const Value(-2.5),
            notes: const Value('+1 rep next time'),
            isCompleted: const Value(true),
          ),
        );

    final rows = parse(await DataExporter(db).exportWorkoutsCsv());

    expect(rows[1][1], "'$formula");
    expect(rows[1][9], "'+1 rep next time");
    expect(rows[1][3], '-2.5');
  });

  test('a nutrition export neutralises a formula in a food name and a meal '
      'category', () async {
    await logMeal('@SUM(1+1)', '-breakfast');

    final rows = parse(await DataExporter(db).exportNutritionCsv());

    expect(rows[1][1], "'-breakfast");
    expect(rows[1][2], "'@SUM(1+1)");
    expect(rows[1][4], '120');
  });

  test('a cell starting with a tab or a carriage return is neutralised, an '
      'ordinary one is not', () async {
    await logMeal('\t=1+1', 'Breakfast');
    await logMeal('\r=1+1', 'Breakfast');

    final rows = parse(await DataExporter(db).exportNutritionCsv());

    expect(rows[1][1], 'Breakfast');
    expect([rows[1][2], rows[2][2]], containsAll(["'\t=1+1", "'\r=1+1"]));
  });
}
