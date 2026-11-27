using System.ComponentModel.DataAnnotations;
using FitTracker.Api.CheckIns;

namespace FitTracker.Api.DTOs;

/// <summary>One check-in week's figures, computed from the client's own logs. Frozen into
/// <see cref="Models.WeeklyCheckIn.StatsJson"/> when the client submits.</summary>
public class CheckInWeekStatsDto
{
    public DateOnly FirstDay { get; set; }
    public DateOnly LastDay { get; set; }

    /// <summary>Sessions in the client's current programme scheduled this week.</summary>
    public int SessionsPlanned { get; set; }
    public int SessionsCompleted { get; set; }

    /// <summary>Days with at least one meal logged. The averages below are over these days
    /// only: a day nobody logged is missing data, not a day the client ate nothing.</summary>
    public int DaysLogged { get; set; }

    /// <summary>Average calories over the logged days; null when no day was logged.</summary>
    public int? AverageCalories { get; set; }

    /// <summary>The average of each day's calorie target, over the whole week.</summary>
    public int AverageCalorieTarget { get; set; }

    /// <summary>The macro the trainer chose when these figures were computed.</summary>
    public string Macro { get; set; } = CheckInMacros.Protein;

    /// <summary>Logged days on target for <see cref="Macro"/>; null when the client has no
    /// target for it, which is "nothing to measure against", never zero days.</summary>
    public int? MacroDaysHit { get; set; }

    /// <summary>The average of each day's target for <see cref="Macro"/>, in grams; null
    /// when there is none.</summary>
    public int? AverageMacroTarget { get; set; }

    /// <summary>Weigh-ins logged this week.</summary>
    public int WeighIns { get; set; }

    /// <summary>The week's last weigh-in, in kg.</summary>
    public double? LatestWeightKg { get; set; }

    public double? WeekAverageWeightKg { get; set; }
    public double? PreviousWeekAverageWeightKg { get; set; }

    /// <summary>This week's average weight minus last week's — averages, so one heavy
    /// morning doesn't read as a trend. Null unless both weeks have a weigh-in.</summary>
    public double? WeightChangeKg { get; set; }
}

/// <summary>One question a check-in asks. See <see cref="CheckInQuestions"/>.</summary>
public class CheckInQuestionDto
{
    /// <summary>Minted by the server; a question keeps it only while its wording does. A
    /// built-in's id is its key.</summary>
    [MaxLength(64)]
    public string? Id { get; set; }

    /// <summary><c>rating</c> (1–5), <c>yesNo</c> or <c>text</c>.</summary>
    [Required]
    public string Kind { get; set; } = CheckInQuestions.Rating;

    /// <summary><c>energy</c>, <c>sleep</c> or <c>note</c> for a built-in question, which
    /// the app words in the reader's language; null for one the trainer wrote.</summary>
    public string? BuiltIn { get; set; }

    /// <summary>The trainer's wording; null for a built-in.</summary>
    [MaxLength(CheckInQuestions.TextMaxLength)]
    public string? Text { get; set; }
}

/// <summary>A set of check-in questions, replaced whole. Null on a client means "ask them the
/// trainer's standard set", and on the standard set "ask the built-in three".</summary>
public class CheckInQuestionsDto
{
    [MaxLength(CheckInQuestions.MaxQuestions)]
    public List<CheckInQuestionDto>? Questions { get; set; }
}

/// <summary>An answer to one question, frozen with the question as it was asked.</summary>
public class CheckInAnswerDto
{
    public CheckInQuestionDto Question { get; set; } = new();
    public int? Rating { get; set; }
    public bool? Yes { get; set; }
    public string? Text { get; set; }
}

/// <summary>The client's answer to one question, by its id.</summary>
public class CheckInAnswerInputDto
{
    [Required, MaxLength(64)]
    public string QuestionId { get; set; } = string.Empty;

    [Range(CheckInWeeks.MinRating, CheckInWeeks.MaxRating)]
    public int? Rating { get; set; }

    public bool? Yes { get; set; }

    [MaxLength(CheckInWeeks.NoteMaxLength)]
    public string? Text { get; set; }
}

/// <summary>A client's answers, as stored.</summary>
public class CheckInSubmissionDto
{
    /// <summary>Every answer, in the order the questions were asked.</summary>
    public List<CheckInAnswerDto> Answers { get; set; } = [];

    /// <summary>The answers to the built-in questions, for builds from before
    /// <see cref="Answers"/>; null when the check-in didn't ask them.</summary>
    public int? Energy { get; set; }
    public int? Sleep { get; set; }
    public string? Note { get; set; }
    public DateTime SubmittedAt { get; set; }
    public DateTime? ReviewedAt { get; set; }
}

/// <summary>What the client's app shows: the week that is open, or the one they answered.</summary>
public class MyCheckInDto
{
    public string TrainerName { get; set; } = string.Empty;

    /// <summary>ISO weekday, 1 = Monday … 7 = Sunday; null when check-ins are off.</summary>
    public int? CheckInDay { get; set; }

    /// <summary>One of <see cref="CheckInStatuses"/>, never <c>missed</c>.</summary>
    public string Status { get; set; } = CheckInStatuses.NotScheduled;

    /// <summary>The week this answer is about; null when check-ins are off.</summary>
    public DateOnly? WeekEnding { get; set; }

    /// <summary>The next check-in day after this week; null when check-ins are off.</summary>
    public DateOnly? NextCheckIn { get; set; }

    /// <summary>Live while the week is due; the frozen figures once answered.</summary>
    public CheckInWeekStatsDto? Stats { get; set; }

    /// <summary>What the client is asked this week; null when check-ins are off.</summary>
    public List<CheckInQuestionDto>? Questions { get; set; }

    public CheckInSubmissionDto? Submission { get; set; }
}

/// <summary>The client's answers to a week's questions.</summary>
/// <remarks>An app from before custom questions sends <see cref="Energy"/>,
/// <see cref="Sleep"/> and <see cref="Note"/> and no <see cref="Answers"/>; those are
/// stored as answers to the built-in three, which is what that app asked.</remarks>
public class SubmitCheckInRequestDto
{
    [Required]
    public DateOnly WeekEnding { get; set; }

    /// <summary>One answer per question the client was shown, by id.</summary>
    [MaxLength(CheckInQuestions.MaxQuestions)]
    public List<CheckInAnswerInputDto>? Answers { get; set; }

    [Range(CheckInWeeks.MinRating, CheckInWeeks.MaxRating)]
    public int? Energy { get; set; }

    [Range(CheckInWeeks.MinRating, CheckInWeeks.MaxRating)]
    public int? Sleep { get; set; }

    [MaxLength(CheckInWeeks.NoteMaxLength)]
    public string? Note { get; set; }
}

/// <summary>One row of the console's check-in inbox: a client and where their current
/// week stands.</summary>
public class TrainerCheckInRowDto
{
    public Guid ClientId { get; set; }
    public string ClientName { get; set; } = string.Empty;
    public int? CheckInDay { get; set; }
    public string Status { get; set; } = CheckInStatuses.NotScheduled;
    public DateOnly? WeekEnding { get; set; }
    public DateTime? SubmittedAt { get; set; }
}

/// <summary>One client's check-in for one week, as the console's Client Detail shows it.</summary>
public class TrainerCheckInDetailDto
{
    public int? CheckInDay { get; set; }
    public string Macro { get; set; } = CheckInMacros.Protein;
    public string Status { get; set; } = CheckInStatuses.NotScheduled;
    public DateOnly? WeekEnding { get; set; }

    /// <summary>The week before, when the relationship existed on its check-in day.</summary>
    public DateOnly? PreviousWeekEnding { get; set; }

    /// <summary>The week after, when it has already opened.</summary>
    public DateOnly? NextWeekEnding { get; set; }

    /// <summary>The frozen figures for an answered week; live ones otherwise.</summary>
    public CheckInWeekStatsDto? Stats { get; set; }

    /// <summary>What the client is asked now. An answered week's own questions are frozen
    /// in <see cref="CheckInSubmissionDto.Answers"/>.</summary>
    public List<CheckInQuestionDto> Questions { get; set; } = [];

    /// <summary>Whether the client has their own set rather than the trainer's standard
    /// one.</summary>
    public bool HasCustomQuestions { get; set; }

    public CheckInSubmissionDto? Submission { get; set; }
}

/// <summary>The trainer's check-in settings for one client. Replaced whole.</summary>
public class CheckInSettingsDto
{
    /// <summary>ISO weekday, 1 = Monday … 7 = Sunday; null turns check-ins off.</summary>
    [Range(1, 7)]
    public int? Day { get; set; }

    /// <summary>One of <see cref="CheckInMacros"/>.</summary>
    [Required]
    public string Macro { get; set; } = CheckInMacros.Protein;
}
