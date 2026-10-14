using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Data access for a trainer's console meal library. Every call is scoped to the trainer.</summary>
public interface ITrainerMealTemplateRepository
{
    Task<List<TrainerMealTemplate>> GetAllAsync(Guid trainerId);

    Task<TrainerMealTemplate?> GetAsync(Guid id, Guid trainerId);

    /// <summary>Who owns the library meal stored under <paramref name="id"/>, or null when there is none.</summary>
    Task<Guid?> GetOwnerAsync(Guid id);

    Task<TrainerMealTemplate> CreateAsync(TrainerMealTemplate template);

    /// <summary>Replaces the header fields and items. Null when the trainer has no such meal.</summary>
    Task<TrainerMealTemplate?> ReplaceAsync(Guid id, Guid trainerId, TrainerMealTemplate incoming);

    Task<bool> DeleteAsync(Guid id, Guid trainerId);
}
