namespace FitTracker.Api.DTOs;

/// <summary>Response payload for a meal template.</summary>
public class MealTemplateResponseDto
{
    public Guid Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string Category { get; set; } = string.Empty;
    public decimal? TotalWeightGrams { get; set; }
    public List<MealTemplateItemResponseDto> Items { get; set; } = [];

    /// <summary>True when the user's trainer sent this template (a copy of one of the
    /// trainer's own). The trainer's id is not sent, as with
    /// <see cref="WorkoutResponseDto.AssignedByTrainer"/>.</summary>
    public bool SentByTrainer { get; set; }
}
