namespace FitTracker.Api.Models;

/// <summary>Stores app-wide settings and fitness profile for a single user (one row per user).</summary>
public class UserSettings : ISyncRoot
{
    /// <summary>The unique identifier of this settings record.</summary>
    public Guid Id { get; set; }

    /// <summary>When this aggregate last changed on the server, in UTC. Stamped by
    /// <c>SyncChangeInterceptor</c>; never set by hand. See <see cref="ISyncRoot"/>.</summary>
    public DateTime UpdatedAt { get; set; }

    /// <summary>The ID of the user these settings belong to.</summary>
    public Guid UserId { get; set; }

    /// <summary>The daily calorie target assumed for a user who has never saved
    /// settings. Named rather than repeated because it has to agree with the
    /// Flutter client's own default (<c>food_tables.dart</c>): when the two
    /// disagreed, a client saw "1733 / 2000 kcal" while their trainer saw
    /// "Target 0 kcal" for the same day.</summary>
    public const int DefaultDailyCalorieGoal = 2000;

    /// <summary>The user's daily calorie target (kcal).</summary>
    public int DailyCalorieGoal { get; set; } = DefaultDailyCalorieGoal;

    /// <summary>The UI theme preference ("light" or "dark"). Defaults to "light".</summary>
    public string ThemeMode { get; set; } = "light";

    /// <summary>The user's display name inside the app.</summary>
    public string Name { get; set; } = string.Empty;

    /// <summary>The user's age in years.</summary>
    public int Age { get; set; } = 30;

    /// <summary>The user's height in centimetres.</summary>
    public int HeightCm { get; set; } = 170;

    /// <summary>The user's biological sex ("male" or "female").</summary>
    public string Sex { get; set; } = "male";

    /// <summary>Activity level index (maps to Flutter's ActivityLevel enum).</summary>
    public int ActivityLevel { get; set; } = 1;

    /// <summary>Goal type index (maps to Flutter's GoalType enum).</summary>
    public int GoalType { get; set; } = 1;

    /// <summary>The user's starting weight in kg; null until they set one. Never a
    /// default: 80 kg here was shown to users as their own starting weight
    /// (docs/weight-goal-defaults.md).</summary>
    public double? StartingWeight { get; set; }

    /// <summary>The user's target weight in kg; null until they set one.</summary>
    public double? GoalWeight { get; set; }

    // ── Targets set by the user's trainer ────────────────────────────────────
    //
    // Server-owned: the user's own PUT (UserSettingsRepository.UpsertAsync)
    // never copies them, and the app never sends them. They sit beside
    // DailyCalorieGoal rather than overwriting it, because that PUT is a
    // whole-row last-writer-wins upsert — a trainer's value written into the
    // user's own field would be put back by the client's next theme change.
    // Kept here, the user's goal survives underneath and is what they get back
    // when the trainer clears these or the relationship ends. Read and written
    // only through NutritionTargets. See docs/trainer-nutrition-targets.md.

    /// <summary>The trainer who set the targets below; null when none are set.
    /// No foreign key, like <see cref="Workout.AssignedByTrainerId"/>: deleting
    /// the trainer's account clears the targets (UserRepository.DeleteUserAsync)
    /// rather than leaving the database to null this one column.</summary>
    public Guid? TrainerTargetsSetById { get; set; }

    /// <summary>The trainer's daily calorie target (kcal) — on every day, or on
    /// training days when a rest-day target is set too.</summary>
    public int? TrainerCalorieTarget { get; set; }

    /// <summary>Protein target in grams; null when the trainer set none.</summary>
    public int? TrainerProteinTargetG { get; set; }

    /// <summary>Carbohydrate target in grams; null when the trainer set none.</summary>
    public int? TrainerCarbsTargetG { get; set; }

    /// <summary>Fat target in grams; null when the trainer set none.</summary>
    public int? TrainerFatTargetG { get; set; }

    /// <summary>The rest-day calorie target. Null means the targets above apply
    /// to every day, and then the rest-day macros are null too.</summary>
    public int? TrainerRestCalorieTarget { get; set; }

    /// <summary>Rest-day protein target in grams.</summary>
    public int? TrainerRestProteinTargetG { get; set; }

    /// <summary>Rest-day carbohydrate target in grams.</summary>
    public int? TrainerRestCarbsTargetG { get; set; }

    /// <summary>Rest-day fat target in grams.</summary>
    public int? TrainerRestFatTargetG { get; set; }

    /// <summary>Navigation property to the owning user.</summary>
    public User User { get; set; } = null!;
}
