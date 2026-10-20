using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for trainer-facing reads/writes on a client's data.
/// Every method must be gated on <see cref="ITrainerClientService.IsActiveTrainerOfAsync"/>
/// before touching the client's data — see CLAUDE.md.</summary>
public interface ITrainerClientNutritionService
{
    Task<ClientNutritionSummaryDto?> GetClientNutritionSummaryAsync(Guid trainerId, Guid clientId, DateTime date);

    /// <summary>Replaces the whole set of nutrients this trainer has pinned to
    /// track for this client. Rejects an unrecognised nutrient key and a
    /// trainer who isn't this client's active trainer — see
    /// <see cref="SetNutrientPinsStatus"/>.</summary>
    Task<SetNutrientPinsResult> SetClientNutrientPinsAsync(
        Guid trainerId, Guid clientId, List<string> nutrientKeys);

    /// <summary>Sets the client's nutrition targets, replacing any already set. Null when the
    /// trainer isn't this client's active trainer. See docs/trainer-nutrition-targets.md.</summary>
    Task<NutritionTargetsDto?> SetClientNutritionTargetsAsync(Guid trainerId, Guid clientId, NutritionTargetsDto targets);

    /// <summary>Clears the client's nutrition targets, handing them back their own goal. False
    /// when the trainer isn't this client's active trainer.</summary>
    Task<bool> ClearClientNutritionTargetsAsync(Guid trainerId, Guid clientId);

    /// <summary>Copies one of the trainer's own meal templates to the client. Null when the
    /// trainer isn't this client's active trainer or has no such template.</summary>
    Task<MealTemplateResponseDto?> SendMealTemplateAsync(Guid trainerId, Guid clientId, SendMealTemplateRequestDto request);
}
