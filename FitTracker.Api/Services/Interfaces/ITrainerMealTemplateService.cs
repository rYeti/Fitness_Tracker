using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>A trainer's console meal library: build a meal once, send a copy to any client
/// (docs/trainer-nutrition-targets.md §8).</summary>
public interface ITrainerMealTemplateService
{
    Task<List<TrainerMealTemplateDto>> GetAllAsync(Guid trainerId);

    /// <summary>Creates a meal under the id in <paramref name="dto"/> (a repeat of that id applies
    /// the fields to the meal already there), or under one the server mints when it carries none.</summary>
    Task<TrainerMealTemplateDto> CreateAsync(Guid trainerId, MealTemplateRequestDto dto);

    /// <summary>Replaces a meal as a whole. Null when the trainer has no such meal.</summary>
    Task<TrainerMealTemplateDto?> UpdateAsync(Guid trainerId, Guid id, MealTemplateRequestDto dto);

    Task<bool> DeleteAsync(Guid trainerId, Guid id);

    /// <summary>Gives <paramref name="clientId"/> a copy as one of their own meal templates. Null
    /// when the caller isn't the client's Active trainer or has no such meal.</summary>
    Task<MealTemplateResponseDto?> SendAsync(Guid trainerId, Guid id, SendLibraryMealTemplateRequestDto dto);
}
