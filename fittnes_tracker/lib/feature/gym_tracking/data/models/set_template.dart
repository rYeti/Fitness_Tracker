class SetTemplates {
  final int setNumber;
  final String targetRange;
  final String targetReps;

  /// In kg; null for no target.
  final double? targetWeight;

  SetTemplates({
    required this.setNumber,
    required this.targetRange,
    required this.targetReps,
    this.targetWeight,
  });

  SetTemplates copyWith({
    int? setNumber,
    String? targetRange,
    String? targetReps,
  }) {
    return SetTemplates(
      setNumber: setNumber ?? this.setNumber,
      targetRange: targetRange ?? this.targetRange,
      targetReps: targetReps ?? this.targetReps,
      targetWeight: targetWeight,
    );
  }
}
