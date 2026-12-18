using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>Request payload for creating or updating user settings.</summary>
public class UserSettingsRequestDto
{
    /// <summary>The user's daily calorie target (kcal).</summary>
    [Range(500, 20000)]
    public int DailyCalorieGoal { get; set; } = Models.UserSettings.DefaultDailyCalorieGoal;

    /// <summary>The UI theme preference ("system", "light" or "dark"). A shipped build
    /// that knows only light and dark ignores "system" on pull and keeps its own value
    /// (docs/system-theme.md).</summary>
    [Required, RegularExpression("^(system|light|dark)$")]
    public string ThemeMode { get; set; } = "light";

    /// <summary>The user's display name inside the app.</summary>
    [MaxLength(100)]
    public string Name { get; set; } = string.Empty;

    /// <summary>The user's age in years.</summary>
    [Range(13, 120)]
    public int Age { get; set; } = 30;

    /// <summary>The user's height in centimetres.</summary>
    [Range(50, 272)]
    public int HeightCm { get; set; } = 170;

    /// <summary>The user's biological sex ("male" or "female").</summary>
    [Required, RegularExpression("^(male|female)$")]
    public string Sex { get; set; } = "male";

    /// <summary>Activity level index (maps to Flutter's ActivityLevel enum: sedentary=0 .. extremelyActive=4).</summary>
    [Range(0, 4)]
    public int ActivityLevel { get; set; } = 1;

    /// <summary>Goal type index (maps to Flutter's GoalType enum: weightLoss=0, muscleGain=1, maintenance=2).</summary>
    [Range(0, 2)]
    public int GoalType { get; set; } = 1;

    /// <summary>The user's starting weight in kg; null when not set.</summary>
    [Range(1, 1000)]
    public double? StartingWeight { get; set; }

    /// <summary>The user's target weight in kg; null when not set.</summary>
    [Range(1, 1000)]
    public double? GoalWeight { get; set; }

    /// <summary>The user's own nutrition goals, replacing all of them when present, with
    /// <c>trainingDay.calories</c> taking the place of <see cref="DailyCalorieGoal"/>.
    /// Absent — every build before them — leaves the stored macros and rest-day goals
    /// as they are, so an older build's whole-row PUT can't erase them. See
    /// docs/adr/0001-settings-goals-travel-as-one-object.md.</summary>
    public NutritionTargetsDto? Goals { get; set; }
}
