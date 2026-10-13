namespace FitTracker.Api.Models;

/// <summary>One exercise within a <see cref="WorkoutPlanTemplateDay"/>, with the sets prescribed
/// for it.</summary>
public class WorkoutPlanTemplateExercise
{
    public Guid Id { get; set; }

    public Guid DayId { get; set; }

    /// <summary>Zero-based order within the day, stamped from the list order on save.</summary>
    public int Position { get; set; }

    /// <summary>The exercise definition. No foreign key, like
    /// <see cref="WorkoutExercise.ExerciseId"/>: a trainer may delete one of their own
    /// exercises, and the programme must stay readable — the day shows it as missing and an
    /// assign refuses it, rather than the delete being blocked or the day silently losing
    /// the entry.</summary>
    public Guid ExerciseId { get; set; }

    public string? Notes { get; set; }

    public int? SupersetGroupId { get; set; }

    /// <summary>One entry per prescribed set, in order — <c>["8-12", "8-12", "6"]</c> is three
    /// sets. Empty means the exercise is prescribed without a set/rep target.</summary>
    public List<string> TargetReps { get; set; } = [];

    public WorkoutPlanTemplateDay Day { get; set; } = null!;
}
