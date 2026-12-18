namespace FitTracker.Api.DTOs;

/// <summary>Payload for recording which exercise one exercise of a session was swapped for.</summary>
/// <remarks>Its own endpoint rather than a field on the notes payload: a shipped app sends
/// <c>{ notes }</c> alone, and there "absent" and "back to the planned exercise" would both
/// read as null (docs/active-workout-swap.md §8).</remarks>
public class ScheduledExerciseOverrideRequestDto
{
    /// <summary>The exercise done in place of the planned one; null for the planned one.</summary>
    public Guid? OverrideExerciseId { get; set; }
}
