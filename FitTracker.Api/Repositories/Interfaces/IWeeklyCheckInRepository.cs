using FitTracker.Api.Models;

namespace FitTracker.Api.Repositories.Interfaces;

/// <summary>Reads and writes clients' weekly check-ins. See docs/trainer-weekly-check-in.md.</summary>
public interface IWeeklyCheckInRepository
{
    /// <summary>The check-in a client wrote for a trainer for one week, if any.</summary>
    Task<WeeklyCheckIn?> GetAsync(Guid trainerId, Guid clientId, DateOnly weekEnding);

    /// <summary>Every check-in written to <paramref name="trainerId"/> for a week ending on
    /// or after <paramref name="fromWeekEnding"/> — the console inbox's one read.</summary>
    Task<List<WeeklyCheckIn>> GetSinceAsync(Guid trainerId, DateOnly fromWeekEnding);

    /// <summary>Every check-in to <paramref name="trainerId"/> from a current client that
    /// hasn't been reviewed, newest week first.</summary>
    Task<List<WeeklyCheckIn>> GetAwaitingReviewAsync(Guid trainerId);

    /// <summary>Stores a new check-in. Returns false, storing nothing, when that week already
    /// has one.</summary>
    Task<bool> AddAsync(WeeklyCheckIn checkIn);

    /// <summary>Marks a week reviewed at <paramref name="reviewedAt"/>, keeping the first
    /// review's time. Null when there is no such check-in.</summary>
    /// <remarks>The time is the caller's, from the same clock that stamped
    /// <see cref="WeeklyCheckIn.SubmittedAt"/>, so a review is never earlier than the
    /// submission it reviews.</remarks>
    Task<WeeklyCheckIn?> MarkReviewedAsync(Guid trainerId, Guid clientId, DateOnly weekEnding, DateTime reviewedAt);

    /// <summary>The trainer's standard check-in questions as stored; null when they never
    /// saved any, which asks the built-in three.</summary>
    Task<string?> GetStandardQuestionsJsonAsync(Guid trainerId);

    /// <summary>Replaces the trainer's standard questions; null goes back to the built-in
    /// three.</summary>
    Task SetStandardQuestionsJsonAsync(Guid trainerId, string? questionsJson);
}
