using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// A session is completed, skipped or neither, never both; completed wins, because a
/// logged session is history. The flags are two booleans, so only the write keeps them
/// apart: an older app can still send both.
/// </summary>
public class ScheduledWorkoutStateTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly User _me;

    public ScheduledWorkoutStateTests() => _me = _fx.AddUser("Robin", "Hale");

    public void Dispose() => _fx.Dispose();

    private ScheduledWorkoutService Sessions => new(new ScheduledWorkoutRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));

    [Fact]
    public async Task ASessionSentAsBothCompletedAndSkippedIsStoredCompleted()
    {
        var workout = _fx.AddWorkout(_me.Id);
        var both = new ScheduledWorkoutRequestDto
        {
            Id = Guid.NewGuid(),
            WorkoutId = workout.Id,
            ScheduledDate = new DateTime(2026, 3, 2, 0, 0, 0, DateTimeKind.Utc),
            IsCompleted = true,
            IsSkipped = true,
        };

        var created = await Sessions.CreateScheduledWorkoutAsync(both, _me.Id);
        var skipped = _fx.AddSession(workout.Id, new DateTime(2026, 3, 3, 0, 0, 0, DateTimeKind.Utc), skipped: true);
        var updated = await Sessions.UpdateScheduledWorkoutAsync(skipped.Id, _me.Id,
            new ScheduledWorkoutRequestDto { WorkoutId = workout.Id, ScheduledDate = skipped.ScheduledDate, IsCompleted = true, IsSkipped = true });

        Assert.True(created!.IsCompleted);
        Assert.False(created.IsSkipped);
        Assert.True(updated!.IsCompleted);
        Assert.False(updated.IsSkipped);
    }
}
