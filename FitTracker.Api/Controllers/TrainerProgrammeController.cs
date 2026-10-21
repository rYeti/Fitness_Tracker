using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>The trainer's programme library: build a programme once, assign a copy of it to
/// any number of clients. Everything except <c>assign</c> acts on the trainer's own library
/// and names no client; <c>assign</c> requires an Active relationship with the client it
/// names (docs/trainer-programme-library.md).</summary>
/// <remarks>Its own controller rather than more actions on <see cref="TrainerConsoleController"/>:
/// the literal <c>programmes</c> segment outranks that controller's <c>{clientId}</c>, and the
/// <c>:guid</c> constraints keep <c>programmes/exercises</c> from ever binding as an id. Every
/// write carries <see cref="RequireEntitledLicenceFilter"/>; the reads don't.</remarks>
[ApiController]
[Route("api/TrainerConsole/programmes")]
[Authorize]
public class TrainerProgrammeController(ITrainerProgrammeService service) : ControllerBase
{
    private readonly ITrainerProgrammeService _service = service;

    [HttpGet]
    public async Task<IActionResult> GetProgrammes()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _service.GetProgrammesAsync(trainerId.Value));
    }

    [HttpGet("{programmeId:guid}")]
    public async Task<IActionResult> GetProgramme(Guid programmeId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var programme = await _service.GetProgrammeAsync(trainerId.Value, programmeId);
        return programme == null ? NotFound() : Ok(programme);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost]
    public async Task<IActionResult> CreateProgramme([FromBody] ProgrammeRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return ToActionResult(await _service.CreateProgrammeAsync(trainerId.Value, dto));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{programmeId:guid}")]
    public async Task<IActionResult> UpdateProgramme(Guid programmeId, [FromBody] ProgrammeRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return ToActionResult(await _service.UpdateProgrammeAsync(trainerId.Value, programmeId, dto));
    }

    /// <remarks>Behind the licence filter, unlike clearing a client's nutrition targets:
    /// deleting a library programme gives no client anything back, so a lapsed licence's
    /// read-only console may refuse it.</remarks>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpDelete("{programmeId:guid}")]
    public async Task<IActionResult> DeleteProgramme(Guid programmeId)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return await _service.DeleteProgrammeAsync(trainerId.Value, programmeId) ? NoContent() : NotFound();
    }

    /// <summary>The exercises a programme can use: the system catalogue and the trainer's own.</summary>
    [HttpGet("exercises")]
    public async Task<IActionResult> GetLibraryExercises()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _service.GetLibraryExercisesAsync(trainerId.Value));
    }

    /// <summary>Creates an exercise owned by the trainer, to use in their programmes. It
    /// reaches a client's library only when a programme using it is assigned to them.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("exercises")]
    public async Task<IActionResult> CreateLibraryExercise([FromBody] ExerciseRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await _service.CreateLibraryExerciseAsync(trainerId.Value, dto));
    }

    /// <summary>Gives a client an independent copy of the programme as a new plan. 404 when
    /// the caller isn't the client's Active trainer or the programme isn't theirs; 400 with
    /// <c>unknownExerciseIds</c> when a day names an exercise that no longer exists, in which
    /// case nothing is created. A retry that names the same <c>planId</c> returns the plan
    /// that is already there; 409 (an id that is someone else's) and 410 (a plan the client deleted)
    /// come from the id filters.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{programmeId:guid}/assign")]
    public async Task<IActionResult> Assign(Guid programmeId, [FromBody] AssignProgrammeRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return ToActionResult(await _service.AssignAsync(trainerId.Value, programmeId, dto));
    }

    private IActionResult ToActionResult<T>(ProgrammeResult<T> result) => result.Status switch
    {
        TrainerWorkoutStatus.Ok => Ok(result.Value),
        TrainerWorkoutStatus.UnknownExercise => BadRequest(new { unknownExerciseIds = result.UnknownExerciseIds }),
        TrainerWorkoutStatus.InvalidSchedule => BadRequest(new { error = "invalid_schedule" }),
        _ => NotFound(),
    };

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
