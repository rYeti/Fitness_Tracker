using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>One row of the trainer's programme library list.</summary>
public class ProgrammeSummaryDto
{
    public Guid Id { get; set; }

    public string Name { get; set; } = "";

    public string Description { get; set; } = "";

    public int DayCount { get; set; }

    public DateTime UpdatedAt { get; set; }
}

/// <summary>A whole programme as the library editor shows it.</summary>
/// <remarks>
/// A day is a <see cref="ClientWorkoutDto"/> — the same shape the Workout Builder already
/// parses — with <c>PlanIds</c> always empty (a library day belongs to no client's plan) and
/// each exercise's <c>Id</c> being its row in the library, which nothing reads back.
/// </remarks>
public class ProgrammeDto
{
    public Guid Id { get; set; }

    public string Name { get; set; } = "";

    public string Description { get; set; } = "";

    public DateTime UpdatedAt { get; set; }

    public List<ClientWorkoutDto> Days { get; set; } = [];
}

/// <summary>A whole programme as the trainer wants it to be. Anything absent from
/// <see cref="Days"/> is taken out of the programme, the same document-replace the Workout
/// Builder's day save uses.</summary>
public class ProgrammeRequestDto
{
    /// <summary>The id the console minted for a new programme; only read on create, where it
    /// goes through <c>ClientIds</c> so a retried create lands on the same row.</summary>
    public Guid? Id { get; set; }

    [Required, MaxLength(200)]
    public string Name { get; set; } = "";

    [MaxLength(2000)]
    public string? Description { get; set; }

    [MaxLength(14)]
    public List<ProgrammeDayRequestDto> Days { get; set; } = [];
}

/// <summary>One day of a <see cref="ProgrammeRequestDto"/>: the fields of
/// <see cref="ClientWorkoutRequestDto"/> without a plan, plus the id of the stored day to keep.</summary>
public class ProgrammeDayRequestDto
{
    /// <summary>The stored day this is, or null for a new one. An id that isn't a day of
    /// this programme is treated as new — it is never adopted, so a request can't claim a row
    /// another programme holds.</summary>
    public Guid? Id { get; set; }

    [Required, MaxLength(200)]
    public string Name { get; set; } = "";

    [MaxLength(2000)]
    public string? Description { get; set; }

    [Range(0, 2)]
    public int Difficulty { get; set; } = 1;

    [Range(1, 1440)]
    public int EstimatedDurationMinutes { get; set; } = 60;

    [MaxLength(60)]
    public List<ClientWorkoutExerciseRequestDto> Exercises { get; set; } = [];
}

/// <summary>Assign a library programme to a client.</summary>
public class AssignProgrammeRequestDto
{
    [Required]
    public Guid ClientId { get; set; }

    /// <summary>The id the console minted for the client's copy of the plan. A retry after a
    /// lost answer names the same one and gets the copy that already exists, unchanged; see
    /// <c>TrainerProgrammeService.AssignAsync</c>.</summary>
    public Guid? PlanId { get; set; }

    /// <summary>Whether the copy becomes the client's current plan. On unless the console
    /// says otherwise; a request that doesn't mention it (null binds to the default) gets
    /// the default.</summary>
    public bool MakeActive { get; set; } = true;

    /// <summary>The copy's Cycle, or null for Free choice (what every assign was before).</summary>
    public AssignScheduleDto? Schedule { get; set; }
}

/// <summary>A Cycle for a programme's copy, laid in the same save as the copy itself.</summary>
public class AssignScheduleDto
{
    /// <summary>The day the Cycle starts on, sent as its UTC midnight.</summary>
    public DateTime StartDate { get; set; }

    [Range(1, 52)]
    public int Weeks { get; set; }

    /// <summary>One of the programme's day ids per day of the Cycle, null for a rest day.
    /// Ids, not positions: a programme edited while the sheet is open can't shift them.</summary>
    [Required, MinLength(1), MaxLength(365)]
    public List<Guid?> Slots { get; set; } = [];
}
