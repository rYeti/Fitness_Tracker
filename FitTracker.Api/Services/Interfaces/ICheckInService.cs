using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>What a check-in write came to.</summary>
public enum CheckInOutcome
{
    Ok,

    /// <summary>No Active relationship between the two: answered 404.</summary>
    NotFound,

    /// <summary>Check-ins are off for this client.</summary>
    NotScheduled,

    /// <summary>The week isn't on the client's check-in day, or isn't open.</summary>
    WeekNotOpen,

    /// <summary>The client already answered this week.</summary>
    AlreadySubmitted,

    /// <summary>No check-in for that week to review.</summary>
    NoCheckIn,

    /// <summary>A client-supplied date no client could be on today.</summary>
    ImplausibleToday,

    /// <summary>A settings body with an unknown macro or weekday.</summary>
    InvalidSettings,
}

/// <summary>The weekly check-in: the client's half and the trainer's half. See
/// docs/trainer-weekly-check-in.md.</summary>
public interface ICheckInService
{
    /// <summary>The client's current check-in, as of their own <paramref name="today"/>.
    /// Null when they have no Active trainer.</summary>
    Task<(CheckInOutcome Outcome, MyCheckInDto? CheckIn)> GetMyCurrentAsync(Guid clientId, DateOnly today);

    /// <summary>Stores the client's answers to an open week, with the week's figures frozen
    /// beside them.</summary>
    Task<(CheckInOutcome Outcome, MyCheckInDto? CheckIn)> SubmitAsync(Guid clientId, SubmitCheckInRequestDto request);

    /// <summary>One row per Active client: where their current week stands.</summary>
    Task<List<TrainerCheckInRowDto>> GetInboxAsync(Guid trainerId);

    /// <summary>One client's check-in for the week ending on <paramref name="weekEnding"/>,
    /// or the current week when null.</summary>
    Task<(CheckInOutcome Outcome, TrainerCheckInDetailDto? Detail)> GetDetailAsync(Guid trainerId, Guid clientId, DateOnly? weekEnding);

    /// <summary>Replaces the client's check-in day and macro.</summary>
    Task<(CheckInOutcome Outcome, CheckInSettingsDto? Settings)> SetSettingsAsync(Guid trainerId, Guid clientId, CheckInSettingsDto settings);

    /// <summary>Marks a week reviewed.</summary>
    Task<(CheckInOutcome Outcome, TrainerCheckInDetailDto? Detail)> MarkReviewedAsync(Guid trainerId, Guid clientId, DateOnly weekEnding);
}
