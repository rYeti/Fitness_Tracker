namespace FitTracker.Api.Models;

/// <summary>A meal a trainer keeps in the Trainer Console to send to clients, whether or not they
/// track food themselves. A trainer's own diary templates are <see cref="MealTemplate"/> rows and
/// are never listed here.</summary>
/// <remarks>
/// Sending gives the client an independent <see cref="MealTemplate"/> copy
/// (<c>MealTemplateService.SendCopyAsync</c>), so nothing here is referenced by a client's data.
/// The table is deliberately not an <see cref="ISyncRoot"/>, like <see cref="WorkoutPlanTemplate"/>:
/// a library row stored as a <see cref="MealTemplate"/> would sync to the trainer's own phone, show
/// up in their diary and count against their free plan's template limit. See docs/trainer-nutrition-targets.md.
/// </remarks>
public class TrainerMealTemplate
{
    public Guid Id { get; set; }

    /// <summary>The trainer whose library this is. Every read and write filters on it.</summary>
    public Guid TrainerId { get; set; }

    public string Name { get; set; } = string.Empty;

    public string? Description { get; set; }

    /// <summary>Meal category, spelled as <see cref="MealTemplate.Category"/>.</summary>
    public string Category { get; set; } = string.Empty;

    public decimal? TotalWeightGrams { get; set; }

    /// <summary>The items as a JSON array of <c>MealTemplateItemRequestDto</c>: they are only ever
    /// read and replaced whole, never queried, so a table of their own would buy nothing. Each
    /// item's <c>ExtendedNutrientsJson</c> stays the opaque string it is everywhere else
    /// (docs/trainer-console-micronutrients.md).</summary>
    public string ItemsJson { get; set; } = "[]";
}
