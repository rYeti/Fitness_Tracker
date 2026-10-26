/// Defines the type of exercise
enum ExerciseType {
  strength, // Strength training (weights)
  cardio, // Cardiovascular exercise
  flexibility, // Stretching, yoga, etc.
  calisthenics, // Bodyweight exercises
}

/// Defines the primary muscle group targeted by the exercise
enum MuscleGroup {
  chest,
  back,
  shoulders,
  biceps,
  triceps,
  legs,
  abs,
  fullBody,
}

/// The text to show for an exercise in [languageCode]: the German column
/// when it says something, the English one otherwise.
///
/// "Says something" is the whole point. The API stores a missing German name
/// as `""`, not null, and the pull used to write that `""` straight into the
/// device's column. Asking `nameDe != null` therefore answered "yes, there is
/// a German name" for every exercise a user or a trainer had made, and a
/// German phone drew those exercises with no name at all. The sync now stores
/// a blank one as null (schema 47 cleared the old ones), but a row can still
/// hold one from anywhere else, so empty and blank stay missing data here,
/// exactly as null is.
///
/// Both [Exercise] and the `ExerciseTableData` extension in `exercise_dao.dart`
/// go through this one function, so the two can't drift apart again.
String? localizedExerciseText(
  String languageCode, {
  required String? en,
  required String? de,
}) =>
    languageCode == 'de' && de != null && de.trim().isNotEmpty ? de : en;

/// Reads the `target_muscle_groups` column — comma-separated [MuscleGroup]
/// indices, e.g. `"0,4"` — keeping every part it understands and skipping the
/// rest.
///
/// The column arrives from the server as free text: the trainer console
/// creates exercises with `''`, and the review seed used to send names
/// (`'Quads, Glutes'`). An `int.parse` here threw on both, and because every
/// workout is built through this, one bad exercise took its whole workout —
/// and the exercise list — down with it. A muscle group is a label; losing
/// one is better than losing the screen.
List<MuscleGroup> parseMuscleGroups(String raw) => [
  for (final part in raw.split(','))
    if (int.tryParse(part.trim()) case final index?
        when index >= 0 && index < MuscleGroup.values.length)
      MuscleGroup.values[index],
];

/// Reads an [ExerciseType] ordinal, as stored in `exercise_table.type` or sent
/// by the API, reading one this build has no name for as strength.
///
/// `ExerciseType.values[i]` throws a RangeError for any other value, and a
/// trainer's exercise lands on the client's phone: before the API checked the
/// range, one written through the console with an unknown type took down every
/// screen that listed it. The pull clamps where the value enters the database
/// (as it does a set's type and side); this read covers a row stored before
/// that. See docs/security-client-data-hygiene.md.
ExerciseType exerciseTypeOf(Object? ordinal) =>
    ordinal is int && ordinal >= 0 && ordinal < ExerciseType.values.length
        ? ExerciseType.values[ordinal]
        : ExerciseType.strength;

/// Represents a single exercise that can be included in workouts
class Exercise {
  final int? id;
  final String name;
  final String? description;
  final String? nameDe;
  final String? descriptionDe;
  final ExerciseType type;
  final List<MuscleGroup> targetMuscleGroups;
  final String? imageUrl;
  final bool isCustom; // Whether this is a custom user exercise or a predefined one

  Exercise({
    this.id,
    required this.name,
    this.description,
    this.nameDe,
    this.descriptionDe,
    required this.type,
    required this.targetMuscleGroups,
    this.imageUrl,
    this.isCustom = false,
  });

  /// Returns the exercise name in the given language, falling back to English.
  String localizedName(String languageCode) =>
      localizedExerciseText(languageCode, en: name, de: nameDe)!;

  /// Returns the exercise description in the given language, falling back to English.
  String? localizedDescription(String languageCode) =>
      localizedExerciseText(languageCode, en: description, de: descriptionDe);

  // Convert to Map for database operations
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'description': description ?? '',
      'type': type.index,
      'targetMuscleGroups': targetMuscleGroups.map((mg) => mg.index).toList(),
      'imageUrl': imageUrl,
      'isCustom': isCustom ? 1 : 0,
    };
  }

  // Create from Map (e.g., from database)
  factory Exercise.fromMap(Map<String, dynamic> map) {
    final raw = map['targetMuscleGroups'];
    final muscleGroups =
        raw is String
            ? parseMuscleGroups(raw)
            : [
              for (final index in List<int>.from(raw ?? const []))
                if (index >= 0 && index < MuscleGroup.values.length)
                  MuscleGroup.values[index],
            ];

    return Exercise(
      id: map['id'],
      name: map['name'],
      description: map['description'],
      type: exerciseTypeOf(map['type']),
      targetMuscleGroups: muscleGroups,
      imageUrl: map['imageUrl'],
      isCustom: map['isCustom'] == 1,
    );
  }

  // Clone the exercise with ability to override specific properties
  Exercise copyWith({
    int? id,
    String? name,
    String? description,
    String? nameDe,
    String? descriptionDe,
    ExerciseType? type,
    List<MuscleGroup>? targetMuscleGroups,
    String? imageUrl,
    bool? isCustom,
  }) {
    return Exercise(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      nameDe: nameDe ?? this.nameDe,
      descriptionDe: descriptionDe ?? this.descriptionDe,
      type: type ?? this.type,
      targetMuscleGroups: targetMuscleGroups ?? this.targetMuscleGroups,
      imageUrl: imageUrl ?? this.imageUrl,
      isCustom: isCustom ?? this.isCustom,
    );
  }
}
