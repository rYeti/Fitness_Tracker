using FitTracker.Api.CheckIns;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>Trainer-facing reads/writes on a client's data (Trainer Console).
/// Every action but the roster's requires an Active TrainerClient relationship — see
/// the console services' interfaces.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class TrainerConsoleController(
    ITrainerRosterService roster,
    ITrainerClientProgressService progress,
    ITrainerClientNutritionService nutrition,
    ITrainerWorkoutBuilderService builder,
    ICheckInService checkIns) : ControllerBase
{
    private readonly ITrainerRosterService _roster = roster;
    private readonly ITrainerClientProgressService _progress = progress;
    private readonly ITrainerClientNutritionService _nutrition = nutrition;
    private readonly ITrainerWorkoutBuilderService _builder = builder;
    private readonly ICheckInService _checkIns = checkIns;

    [HttpGet("dashboard-kpis")]
    public async Task<IActionResult> GetDashboardKpis()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _roster.GetDashboardKpisAsync(trainerId.Value));
    }

    [HttpGet("roster")]
    public async Task<IActionResult> GetRoster()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _roster.GetRosterAsync(trainerId.Value));
    }

    [HttpGet("{clientId}/weight-history")]
    public async Task<IActionResult> GetClientWeightHistory(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _progress.GetClientWeightHistoryAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    /// <summary>The client's body measurements, or <c>locked</c> with no values when the client is
    /// not entitled. A read: no licence filter, so a lapsed trainer can still see what is open.</summary>
    [HttpGet("{clientId}/measurements")]
    public async Task<IActionResult> GetClientMeasurements(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _progress.GetClientMeasurementsAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    /// <summary>The client's progress photos, newest first, with download URLs. A read: no licence
    /// filter, so a lapsed trainer can still see what is open. Takes the photo service itself
    /// rather than through one of the console services; the Active-relationship check is the
    /// photo service's first line either way.</summary>
    [HttpGet("{clientId}/photos")]
    public async Task<IActionResult> GetClientPhotos(Guid clientId, [FromServices] IProgressPhotoService photos)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await photos.ListForTrainerAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [HttpGet("{clientId}/workout-summary")]
    public async Task<IActionResult> GetClientWorkoutSummary(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _progress.GetClientWorkoutSummaryAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [HttpGet("{clientId}/workout-history")]
    public async Task<IActionResult> GetClientWorkoutHistory(Guid clientId, [FromQuery] DateTime? date)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        // An unbound DateTime is 0001-01-01, and the trend window then subtracts days from it.
        if (date is null) return BadRequest(new { error = "date_required", message = "The date query parameter is required (yyyy-MM-dd)." });
        var result = await _progress.GetClientWorkoutHistoryAsync(trainerId.Value, clientId, date.Value);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [HttpGet("{clientId}/session-history")]
    public async Task<IActionResult> GetClientSessionHistory(Guid clientId, [FromQuery] int count = 10)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        if (count is < 1 or > 50) return BadRequest("count must be between 1 and 50.");
        var result = await _progress.GetClientSessionHistoryAsync(trainerId.Value, clientId, count);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [HttpGet("{clientId}/nutrition-summary")]
    public async Task<IActionResult> GetClientNutritionSummary(Guid clientId, [FromQuery] DateTime? date)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        // An unbound DateTime is 0001-01-01, and the trend window then subtracts days from it.
        if (date is null) return BadRequest(new { error = "date_required", message = "The date query parameter is required (yyyy-MM-dd)." });
        var result = await _nutrition.GetClientNutritionSummaryAsync(trainerId.Value, clientId, date.Value);
        if (result == null) return NotFound();
        return Ok(result);
    }

    /// <summary>Replaces the whole set of nutrients pinned to track for this
    /// client on the Nutrition tab. Requires an entitled licence — this is a
    /// write, unlike every read above.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/nutrient-pins")]
    [BatchLimit]
    public async Task<IActionResult> SetClientNutrientPins(Guid clientId, [FromBody] List<string> nutrientKeys)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _nutrition.SetClientNutrientPinsAsync(trainerId.Value, clientId, nutrientKeys);
        return result.Status switch
        {
            SetNutrientPinsStatus.Ok => Ok(result),
            SetNutrientPinsStatus.InvalidNutrientKey => BadRequest("Unrecognised nutrient key."),
            _ => NotFound(),
        };
    }

    /// <summary>Sets the client's nutrition targets — calories and macros, optionally a
    /// separate set for rest days — replacing any already set. While set, they replace the
    /// client's own calorie goal. See docs/trainer-nutrition-targets.md.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/nutrition-targets")]
    public async Task<IActionResult> SetClientNutritionTargets(Guid clientId, [FromBody] NutritionTargetsDto targets)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _nutrition.SetClientNutritionTargetsAsync(trainerId.Value, clientId, targets);
        if (result == null) return NotFound();
        return Ok(result);
    }

    /// <summary>Clears the client's nutrition targets, handing them back their own goal.</summary>
    /// <remarks>The one console write without <see cref="RequireEntitledLicenceFilter"/>, on
    /// purpose. A lapsed licence makes the console read-only so a trainer can't keep running a
    /// business on it — but these targets lock the client's own goal, and the trainee app has
    /// no way for the client to end the relationship themselves. Filtered, a lapsed trainer
    /// could not release a client who did nothing wrong (docs/trainer-licensing.md). Taking
    /// something away from a client is never what the filter exists to stop.</remarks>
    [HttpDelete("{clientId}/nutrition-targets")]
    public async Task<IActionResult> ClearClientNutritionTargets(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var cleared = await _nutrition.ClearClientNutritionTargetsAsync(trainerId.Value, clientId);
        return cleared ? NoContent() : NotFound();
    }

    /// <summary>Sends the client a copy of one of the trainer's own meal templates. 404 when
    /// the trainer isn't the client's active trainer or has no such template — a trainer can
    /// only send their own.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/meal-templates")]
    public async Task<IActionResult> SendMealTemplate(Guid clientId, [FromBody] SendMealTemplateRequestDto request)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _nutrition.SendMealTemplateAsync(trainerId.Value, clientId, request);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/workout-plans")]
    public async Task<IActionResult> CreateClientWorkoutPlan(Guid clientId, [FromBody] WorkoutPlanRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.CreateClientWorkoutPlanAsync(trainerId.Value, clientId, dto);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/workout-plans/{planId}")]
    public async Task<IActionResult> UpdateClientWorkoutPlan(Guid clientId, Guid planId, [FromBody] WorkoutPlanRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.UpdateClientWorkoutPlanAsync(trainerId.Value, clientId, planId, dto);
        if (result == null) return NotFound();
        return Ok(result);
    }

    /// <summary>Makes one of the client's workout plans their active one, clearing every other
    /// plan of theirs.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/workout-plans/{planId}/activate")]
    public async Task<IActionResult> ActivateClientWorkoutPlan(Guid clientId, Guid planId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var status = await _builder.ActivateClientWorkoutPlanAsync(trainerId.Value, clientId, planId);
        return status switch
        {
            TrainerWorkoutStatus.Ok => NoContent(),
            _ => NotFound(),
        };
    }

    /// <summary>Deletes one of the client's workout plans. The plan's days and their logged
    /// history stay with the client — only the plan grouping goes away.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpDelete("{clientId}/workout-plans/{planId}")]
    public async Task<IActionResult> DeleteClientWorkoutPlan(Guid clientId, Guid planId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var status = await _builder.DeleteClientWorkoutPlanAsync(trainerId.Value, clientId, planId);
        return status switch
        {
            TrainerWorkoutStatus.Ok => NoContent(),
            _ => NotFound(),
        };
    }

    [HttpGet("{clientId}/workouts")]
    public async Task<IActionResult> GetClientWorkouts(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.GetClientWorkoutsAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [HttpGet("{clientId}/exercises")]
    public async Task<IActionResult> GetClientExerciseLibrary(Guid clientId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.GetClientExerciseLibraryAsync(trainerId.Value, clientId);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/exercises")]
    public async Task<IActionResult> CreateTrainerExercise(Guid clientId, [FromBody] ExerciseRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.CreateTrainerExerciseAsync(trainerId.Value, clientId, dto);
        if (result == null) return NotFound();
        return Ok(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/workouts")]
    public async Task<IActionResult> CreateClientWorkout(Guid clientId, [FromBody] ClientWorkoutRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.CreateClientWorkoutAsync(trainerId.Value, clientId, dto);
        return ToActionResult(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/workouts/{workoutId}")]
    public async Task<IActionResult> UpdateClientWorkout(Guid clientId, Guid workoutId, [FromBody] ClientWorkoutRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var result = await _builder.UpdateClientWorkoutAsync(trainerId.Value, clientId, workoutId, dto);
        return ToActionResult(result);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpDelete("{clientId}/workouts/{workoutId}")]
    public async Task<IActionResult> DeleteClientWorkout(Guid clientId, Guid workoutId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var status = await _builder.DeleteClientWorkoutAsync(trainerId.Value, clientId, workoutId);
        return status switch
        {
            TrainerWorkoutStatus.Ok => NoContent(),
            TrainerWorkoutStatus.HasLoggedHistory => Conflict("This workout has logged history and can't be deleted."),
            _ => NotFound(),
        };
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/workout-plans/{planId}/schedule")]
    public async Task<IActionResult> SetClientPlanSchedule(Guid clientId, Guid planId, [FromBody] SetPlanScheduleRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return ToActionResult(await _builder.SetClientPlanScheduleAsync(trainerId.Value, clientId, planId, dto));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/workout-plans/{planId}/schedule/extend")]
    public async Task<IActionResult> ExtendClientPlanSchedule(Guid clientId, Guid planId, [FromBody] ExtendPlanScheduleRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return ToActionResult(await _builder.ExtendClientPlanScheduleAsync(trainerId.Value, clientId, planId, dto.ToDurationDays));
    }

    private IActionResult ToActionResult(TrainerPlanResult result) => result.Status switch
    {
        TrainerWorkoutStatus.Ok => Ok(result.Plan),
        TrainerWorkoutStatus.NotTrainerPlan => Conflict(new { error = "not_trainer_plan" }),
        TrainerWorkoutStatus.InvalidSchedule => BadRequest(new { error = "invalid_schedule" }),
        _ => NotFound(),
    };

    /// <summary>Maps a <see cref="TrainerWorkoutResult"/> to the response shape shared by
    /// create and update. <see cref="TrainerWorkoutStatus.NotPermitted"/> and
    /// <see cref="TrainerWorkoutStatus.NotFound"/> both 404, the same way every other
    /// endpoint on this controller already declines to say which one it was.</summary>
    private IActionResult ToActionResult(TrainerWorkoutResult result) => result.Status switch
    {
        TrainerWorkoutStatus.Ok => Ok(result.Workout),
        TrainerWorkoutStatus.UnknownExercise => BadRequest(new { unknownExerciseIds = result.UnknownExerciseIds }),
        TrainerWorkoutStatus.HasLoggedHistory => Conflict("This workout has logged history and can't be replaced."),
        _ => NotFound(),
    };

    /// <summary>The check-in inbox: one row per Active client, with where their current
    /// week stands. See docs/trainer-weekly-check-in.md.</summary>
    [HttpGet("check-ins")]
    public async Task<IActionResult> GetCheckInInbox()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _checkIns.GetInboxAsync(trainerId.Value));
    }

    /// <summary>One client's check-in for the week ending on <paramref name="weekEnding"/>,
    /// or their current week when it's omitted.</summary>
    [HttpGet("{clientId}/check-in")]
    public async Task<IActionResult> GetClientCheckIn(Guid clientId, [FromQuery] DateOnly? weekEnding)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var (outcome, detail) = await _checkIns.GetDetailAsync(trainerId.Value, clientId, weekEnding);
        return outcome switch
        {
            CheckInOutcome.Ok => Ok(detail),
            CheckInOutcome.WeekNotOpen => BadRequest(new { error = "week_not_open", message = "That week hasn't started." }),
            _ => NotFound(),
        };
    }

    /// <summary>Sets the client's check-in day and the macro it counts, replacing both.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/check-in-settings")]
    public async Task<IActionResult> SetClientCheckInSettings(Guid clientId, [FromBody] CheckInSettingsDto settings)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var (outcome, saved) = await _checkIns.SetSettingsAsync(trainerId.Value, clientId, settings);
        return outcome switch
        {
            CheckInOutcome.Ok => Ok(saved),
            CheckInOutcome.InvalidSettings => BadRequest(new { error = "invalid_check_in_settings", message = "day must be 1–7 or null, and macro protein, carbs or fat." }),
            _ => NotFound(),
        };
    }

    /// <summary>The trainer's standard check-in questions: what every client without a set
    /// of their own is asked.</summary>
    [HttpGet("check-in-questions")]
    public async Task<IActionResult> GetCheckInQuestions()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _checkIns.GetStandardQuestionsAsync(trainerId.Value));
    }

    /// <summary>Replaces the trainer's standard check-in questions; null questions go back to
    /// the built-in three.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("check-in-questions")]
    public async Task<IActionResult> SetCheckInQuestions([FromBody] CheckInQuestionsDto body)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var (outcome, saved) = await _checkIns.SetStandardQuestionsAsync(trainerId.Value, body.Questions);
        return outcome == CheckInOutcome.Ok ? Ok(saved) : InvalidQuestions();
    }

    /// <summary>Gives a client their own check-in questions, or with null questions puts them
    /// back on the trainer's standard set. Its own endpoint rather than a field of
    /// check-in-settings, whose body a shipped console sends without it.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{clientId}/check-in-questions")]
    public async Task<IActionResult> SetClientCheckInQuestions(Guid clientId, [FromBody] CheckInQuestionsDto body)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var (outcome, detail) = await _checkIns.SetClientQuestionsAsync(trainerId.Value, clientId, body.Questions);
        return outcome switch
        {
            CheckInOutcome.Ok => Ok(detail),
            CheckInOutcome.InvalidQuestions => InvalidQuestions(),
            _ => NotFound(),
        };
    }

    private BadRequestObjectResult InvalidQuestions() => BadRequest(new
    {
        error = "invalid_check_in_questions",
        message = $"1–{CheckInQuestions.MaxQuestions} questions, each a rating, yes/no or text with 1–{CheckInQuestions.TextMaxLength} characters.",
    });

    /// <summary>Marks a week's check-in reviewed. Repeating it keeps the first time.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{clientId}/check-ins/{weekEnding}/reviewed")]
    public async Task<IActionResult> MarkCheckInReviewed(Guid clientId, DateOnly weekEnding)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var (outcome, detail) = await _checkIns.MarkReviewedAsync(trainerId.Value, clientId, weekEnding);
        return outcome == CheckInOutcome.Ok ? Ok(detail) : NotFound();
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
