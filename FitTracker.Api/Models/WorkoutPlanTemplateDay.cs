namespace FitTracker.Api.Models;

/// <summary>One day of a <see cref="WorkoutPlanTemplate"/>. Becomes a <see cref="Workout"/> on
/// the client when the programme is assigned.</summary>
public class WorkoutPlanTemplateDay
{
    public Guid Id { get; set; }

    public Guid TemplateId { get; set; }

    /// <summary>Zero-based order within the programme, stamped from the list order on save.</summary>
    public int Position { get; set; }

    public string Name { get; set; } = "";

    public string? Description { get; set; }

    /// <summary>0 = beginner, 1 = intermediate, 2 = advanced.</summary>
    public int Difficulty { get; set; }

    public int EstimatedDurationMinutes { get; set; } = 30;

    public WorkoutPlanTemplate Template { get; set; } = null!;

    public ICollection<WorkoutPlanTemplateExercise> Exercises { get; set; } = new List<WorkoutPlanTemplateExercise>();
}
