namespace FitTracker.Api.Models;

/// <summary>A trainer's standard check-in questions: what every client without a set of their
/// own is asked. No row asks the built-in three. See docs/trainer-weekly-check-in.md §14.</summary>
public class TrainerCheckInForm
{
    public Guid TrainerId { get; set; }
    public User Trainer { get; set; } = null!;

    /// <summary>A list of <c>CheckInQuestionDto</c>, read and replaced whole.</summary>
    public string QuestionsJson { get; set; } = "[]";
}
