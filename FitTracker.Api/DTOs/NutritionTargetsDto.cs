using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>One day's nutrition targets: calories, and each macro in grams if set.</summary>
public class DayTargetsDto
{
    /// <summary>Daily calorie target (kcal). The same range as a user's own goal
    /// (<see cref="UserSettingsRequestDto.DailyCalorieGoal"/>).</summary>
    [Range(500, 20000)]
    public int Calories { get; set; }

    /// <summary>Protein target in grams; null for none.</summary>
    [Range(0, 2000)]
    public int? ProteinG { get; set; }

    /// <summary>Carbohydrate target in grams; null for none.</summary>
    [Range(0, 2000)]
    public int? CarbsG { get; set; }

    /// <summary>Fat target in grams; null for none.</summary>
    [Range(0, 2000)]
    public int? FatG { get; set; }
}

/// <summary>A trainer's nutrition targets for a client: one set for every day, or
/// one for training days and another for rest days.</summary>
/// <remarks>The trainer's PUT body, the <c>trainerTargets</c> field of the user's
/// settings in the sync feed, and the console's nutrition summary all use this one
/// shape. See docs/trainer-nutrition-targets.md.</remarks>
public class NutritionTargetsDto
{
    /// <summary>The targets on a training day — on every day when
    /// <see cref="RestDay"/> is null.</summary>
    [Required]
    public DayTargetsDto TrainingDay { get; set; } = new();

    /// <summary>The targets on a rest day; null when every day has the same targets.</summary>
    public DayTargetsDto? RestDay { get; set; }

    /// <summary>The targets that apply on a training day or a rest day.</summary>
    public DayTargetsDto For(bool trainingDay) =>
        trainingDay || RestDay is null ? TrainingDay : RestDay;
}
