namespace FitTracker.Api.Models;

/// <summary>A reusable meal template owned by a user.</summary>
public class MealTemplate : ISyncRoot
{
    /// <summary>The unique identifier of this template.</summary>
    public Guid Id { get; set; }

    /// <summary>When this aggregate last changed on the server, in UTC. Stamped by
    /// <c>SyncChangeInterceptor</c>; never set by hand. See <see cref="ISyncRoot"/>.</summary>
    public DateTime UpdatedAt { get; set; }

    /// <summary>The ID of the user who owns this template.</summary>
    public Guid UserId { get; set; }

    /// <summary>The display name of the template.</summary>
    public string Name { get; set; } = string.Empty;

    /// <summary>Optional description of the template.</summary>
    public string? Description { get; set; }

    /// <summary>Meal category (e.g. Breakfast, Lunch, Dinner, Snack).</summary>
    public string Category { get; set; } = string.Empty;

    /// <summary>Navigation property to the owning user.</summary>
    public User User { get; set; } = null!;

    /// <summary>Total weight of the prepared batch in grams (used for portion scaling).</summary>
    public decimal? TotalWeightGrams { get; set; }

    /// <summary>The trainer who sent the user this template, as a copy of one of their own;
    /// null for a template the user made. No foreign key, like
    /// <see cref="Workout.AssignedByTrainerId"/>. The copy is the user's from then on — they
    /// may edit or delete it — and an edit keeps this marker (UpdateAsync never touches it).
    /// See docs/trainer-nutrition-targets.md.</summary>
    public Guid? SentByTrainerId { get; set; }

    /// <summary>The food items that make up this template.</summary>
    public ICollection<MealTemplateItem> Items { get; set; } = [];
}
