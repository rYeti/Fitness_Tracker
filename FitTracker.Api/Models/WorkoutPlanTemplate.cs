namespace FitTracker.Api.Models;

/// <summary>A reusable workout programme: a named set of days, each with its exercises and
/// target reps. Either built-in system data (<see cref="TrainerId"/> null) or a trainer's own
/// library entry they assign to clients (docs/trainer-programme-library.md).</summary>
/// <remarks>
/// Assigning a trainer's programme gives the client an independent copy — a new
/// <see cref="WorkoutPlan"/> with its own workouts — so nothing here is ever referenced by a
/// client's data, and editing or deleting the programme leaves every client's plan alone.
/// The table is not an <see cref="ISyncRoot"/>: it never reaches a device, which is why it
/// has no <c>UpdatedAt</c> stamp from the interceptor and no <see cref="DataAreas"/> row.
/// </remarks>
public class WorkoutPlanTemplate
{
    public Guid Id { get; set; }

    /// <summary>The trainer whose library this programme belongs to, or null for a built-in
    /// template. Every read for a trainer filters on it; the built-in list filters on null,
    /// so one trainer's library is never listed to anyone else.</summary>
    public Guid? TrainerId { get; set; }

    /// <summary>Display name, e.g. "Push / Pull / Legs".</summary>
    public string Name { get; set; } = string.Empty;

    /// <summary>Short meta line, e.g. "4 days · Hypertrophy". For a trainer's programme,
    /// whatever the trainer wrote.</summary>
    public string Description { get; set; } = string.Empty;

    /// <summary>Material Symbols icon name, e.g. "fitness_center". Empty for a trainer's
    /// programme.</summary>
    public string Icon { get; set; } = string.Empty;

    /// <summary>Days per week, e.g. 4. For a trainer's programme this is the number of
    /// <see cref="Days"/>, kept in step on every save.</summary>
    public int DaysPerWeek { get; set; }

    public DateTime CreatedAt { get; set; }

    public DateTime UpdatedAt { get; set; }

    /// <summary>The programme's days, in <see cref="WorkoutPlanTemplateDay.Position"/> order.</summary>
    public ICollection<WorkoutPlanTemplateDay> Days { get; set; } = new List<WorkoutPlanTemplateDay>();
}
