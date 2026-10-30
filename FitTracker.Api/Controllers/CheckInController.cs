using FitTracker.Api.DTOs;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>The client's half of the weekly check-in: what this week looks like, and their
/// answers. The trainer's half is on <see cref="TrainerConsoleController"/>. See
/// docs/trainer-weekly-check-in.md.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class CheckInController(ICheckInService service) : ControllerBase
{
    private readonly ICheckInService _service = service;

    /// <summary>The caller's current check-in, as of <paramref name="today"/> — their own
    /// calendar date, which the server can't know. 404 when they have no Active trainer.</summary>
    [HttpGet("current")]
    public async Task<IActionResult> GetCurrent([FromQuery] DateOnly today)
    {
        var clientId = GetUserId();
        if (clientId == null) return Unauthorized();
        var (outcome, checkIn) = await _service.GetMyCurrentAsync(clientId.Value, today);
        return outcome switch
        {
            CheckInOutcome.Ok => Ok(checkIn),
            CheckInOutcome.ImplausibleToday => BadRequest(new { error = "implausible_today", message = "today must be within a day of the server's date." }),
            _ => NotFound(),
        };
    }

    /// <summary>Submits the caller's answers for an open week.</summary>
    [HttpPost]
    public async Task<IActionResult> Submit([FromBody] SubmitCheckInRequestDto request)
    {
        var clientId = GetUserId();
        if (clientId == null) return Unauthorized();
        var (outcome, checkIn) = await _service.SubmitAsync(clientId.Value, request);
        return outcome switch
        {
            CheckInOutcome.Ok => StatusCode(StatusCodes.Status201Created, checkIn),
            CheckInOutcome.NotScheduled => BadRequest(new { error = "check_ins_off", message = "Your coach hasn't set a check-in day." }),
            CheckInOutcome.WeekNotOpen => BadRequest(new { error = "week_not_open", message = "That week isn't open for a check-in." }),
            CheckInOutcome.AlreadySubmitted => Conflict(new { error = "already_submitted", message = "This week's check-in was already sent." }),
            CheckInOutcome.QuestionsChanged => Conflict(new { error = "questions_changed", message = "Your coach changed this week's questions." }),
            CheckInOutcome.InvalidAnswers => BadRequest(new { error = "invalid_answers", message = "Every rating and yes/no question needs an answer." }),
            _ => NotFound(),
        };
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
