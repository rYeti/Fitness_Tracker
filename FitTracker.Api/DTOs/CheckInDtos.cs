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

/// <summary>A client's answers, as stored.</summary>
public class CheckInSubmissionDto
{
    public int Energy { get; set; }
    public int Sleep { get; set; }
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

    public CheckInSubmissionDto? Submission { get; set; }
}

/// <summary>The client's answers to a week's three questions.</summary>
public class SubmitCheckInRequestDto
{
    [Required]
    public DateOnly WeekEnding { get; set; }

    [Range(CheckInWeeks.MinRating, CheckInWeeks.MaxRating)]
    public int Energy { get; set; }

    [Range(CheckInWeeks.MinRating, CheckInWeeks.MaxRating)]
    public int Sleep { get; set; }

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
