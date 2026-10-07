using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

public interface IWorkoutPlanTemplateRepository
{
    /// <summary>The built-in templates — rows with no trainer. A trainer's library is never
    /// part of this list: it is returned to every signed-in user.</summary>
    Task<List<WorkoutPlanTemplate>> GetAllAsync();

    /// <summary>A trainer's own programmes, by name, without their days.</summary>
    Task<List<WorkoutPlanTemplate>> GetTrainerProgrammesAsync(Guid trainerId);

    /// <summary>One of the trainer's programmes with its days and their exercises in order,
    /// or null when there is none with that id belonging to them.</summary>
    Task<WorkoutPlanTemplate?> GetTrainerProgrammeAsync(Guid id, Guid trainerId);

    /// <summary>Who owns the programme stored under <paramref name="id"/>: its trainer, or
    /// null when there is no such row (a built-in template has no trainer either, but is never
    /// asked about — a create id is only ever resolved against a trainer's own library).
    /// Lets a create tell a repeat of its own id from someone else's (see <c>ClientIds</c>).</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    /// <summary>Stores a new programme with its days and exercises.</summary>
    Task<WorkoutPlanTemplate> CreateAsync(WorkoutPlanTemplate template);

    /// <summary>Makes the trainer's programme hold exactly the given content. A day whose
    /// <c>Id</c> is one of this programme's keeps its row; any other day is added; a day left
    /// out is removed. Each day's exercises are replaced as a whole, and positions come from
    /// list order. Returns the stored programme, or null when it isn't the trainer's.</summary>
    Task<WorkoutPlanTemplate?> ReplaceAsync(Guid id, Guid trainerId, string name, string description, IReadOnlyList<WorkoutPlanTemplateDay> days);

    /// <summary>Deletes the trainer's programme. Plans already assigned from it are the
    /// clients' own copies and are not touched.</summary>
    Task<bool> DeleteAsync(Guid id, Guid trainerId);
}
