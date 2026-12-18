namespace FitTracker.Api.DTOs;

/// <summary>Response payload returned when reading user settings.</summary>
public class UserSettingsResponseDto
{
    /// <summary>The unique identifier of this settings record.</summary>
    public Guid Id { get; set; }

    /// <summary>The user's daily calorie target (kcal).</summary>
    public int DailyCalorieGoal { get; set; }

    /// <summary>The UI theme preference ("system", "light" or "dark").</summary>
    public string ThemeMode { get; set; } = string.Empty;

    /// <summary>The user's display name inside the app.</summary>
    public string Name { get; set; } = string.Empty;

    /// <summary>The user's age in years.</summary>
    public int Age { get; set; }

    /// <summary>The user's height in centimetres.</summary>
    public int HeightCm { get; set; }

    /// <summary>The user's biological sex ("male" or "female").</summary>
    public string Sex { get; set; } = string.Empty;

    /// <summary>Activity level index.</summary>
    public int ActivityLevel { get; set; }

    /// <summary>Goal type index.</summary>
    public int GoalType { get; set; }

    /// <summary>The user's starting weight in kg; null when not set.</summary>
    public double? StartingWeight { get; set; }

    /// <summary>The user's target weight in kg; null when not set.</summary>
    public double? GoalWeight { get; set; }

    /// <summary>The nutrition targets the user's trainer set, or null when none are.
    /// While set they replace <see cref="DailyCalorieGoal"/>, which is kept as the user's
    /// own goal for when they are cleared. Server-owned: the PUT has no such field. See
    /// docs/trainer-nutrition-targets.md.</summary>
    public NutritionTargetsDto? TrainerTargets { get; set; }

    /// <summary>The user's own nutrition goals; <c>trainingDay.calories</c> is
    /// <see cref="DailyCalorieGoal"/>. Null only in a body a test or an older server
    /// built. See docs/own-nutrition-goals.md.</summary>
    public NutritionTargetsDto? Goals { get; set; }
}
