namespace FitTracker.Api.DTOs;

/// <summary>A meal in the trainer's console library. Items are in the request shape on purpose:
/// the console edits and saves the whole document, so what it reads is what it writes back.</summary>
public class TrainerMealTemplateDto
{
    public Guid Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string Category { get; set; } = string.Empty;
    public decimal? TotalWeightGrams { get; set; }
    public List<MealTemplateItemRequestDto> Items { get; set; } = [];
}

/// <summary>Body of <c>POST api/TrainerConsole/meal-templates/{id}/send</c>.</summary>
public class SendLibraryMealTemplateRequestDto
{
    public Guid ClientId { get; set; }

    /// <summary>The id the client's copy is stored under; same retry rule as
    /// <see cref="SendMealTemplateRequestDto.Id"/>.</summary>
    public Guid? Id { get; set; }
}
