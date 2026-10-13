using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>
/// A trainer's demonstration videos. Every action decides for itself who may ask — see
/// <see cref="IExerciseMediaService"/> — and every write opts into
/// <see cref="RequireEntitledLicenceFilter"/> deliberately, as the rest of the console does.
/// Anything a caller may not see is answered 404, never 403. See docs/exercise-demo-videos.md.
/// </summary>
[ApiController]
[Route("api/exercise-media")]
[Authorize]
public class ExerciseMediaController(IExerciseMediaService media) : ControllerBase
{
    private readonly IExerciseMediaService _media = media;

    [HttpGet("capabilities")]
    public IActionResult Capabilities() => Ok(_media.GetCapabilities());

    /// <summary>The caller's own confirmed videos. Open to a lapsed trainer.</summary>
    [HttpGet("mine")]
    public async Task<IActionResult> Mine()
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        return Ok(await _media.GetMineAsync(userId.Value));
    }

    /// <summary>The videos of the caller's own Active trainer, filed under the caller's exercise ids.</summary>
    [HttpGet("for-me")]
    public async Task<IActionResult> ForMe()
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        return Ok(await _media.GetForClientAsync(userId.Value));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost]
    public async Task<IActionResult> Mint([FromBody] MintExerciseMediaRequestDto request)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        var result = await _media.MintAsync(userId.Value, request);
        return Respond(result, value => Ok(value));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{id:guid}/confirm")]
    public async Task<IActionResult> Confirm(Guid id)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        var result = await _media.ConfirmAsync(userId.Value, id);
        return Respond(result, value => Ok(value));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{id:guid}/cues")]
    public async Task<IActionResult> SetCues(Guid id, [FromBody] SetExerciseMediaCuesRequestDto request)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        var result = await _media.SetCuesAsync(userId.Value, id, request.Cues);
        return Respond(result, value => Ok(value));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> Delete(Guid id)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        var result = await _media.DeleteAsync(userId.Value, id);
        return Respond(result, _ => NoContent());
    }

    /// <summary>A short-lived URL to play a video: the owner's, or a client's of the owner's.</summary>
    [HttpGet("{id:guid}/url")]
    public async Task<IActionResult> Url(Guid id)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();
        var result = await _media.GetUrlAsync(userId.Value, id);
        return Respond(result, value => Ok(value));
    }

    private IActionResult Respond<T>(ExerciseMediaResult<T> result, Func<T, IActionResult> ok) =>
        result.Outcome switch
        {
            ExerciseMediaOutcome.Ok => ok(result.Value!),
            // 503 rather than 500: nothing is broken, the feature is not configured here.
            ExerciseMediaOutcome.Disabled => StatusCode(503, new { error = "exercise_media_disabled" }),
            // 403, not 401: the session is fine, it is the account that may not.
            ExerciseMediaOutcome.NotATrainer => StatusCode(403, new { error = "not_a_trainer" }),
            ExerciseMediaOutcome.PaidPlanRequired => StatusCode(403, new { error = "paid_plan_required" }),
            ExerciseMediaOutcome.Lapsed => StatusCode(402, new { error = "licence_lapsed" }),
            ExerciseMediaOutcome.NotFound => NotFound(new { error = "not_found" }),
            ExerciseMediaOutcome.UnsupportedType => BadRequest(new { error = "unsupported_type" }),
            ExerciseMediaOutcome.TooLarge => BadRequest(new { error = "too_large" }),
            ExerciseMediaOutcome.TooLong => BadRequest(new { error = "too_long" }),
            ExerciseMediaOutcome.InvalidCues => BadRequest(new { error = "invalid_cues" }),
            ExerciseMediaOutcome.InvalidRequest => BadRequest(new { error = "invalid_request" }),
            ExerciseMediaOutcome.IdInUse => Conflict(new { error = "id_in_use" }),
            ExerciseMediaOutcome.AlreadyConfirmed => Conflict(new { error = "already_confirmed" }),
            ExerciseMediaOutcome.UploadMissing => Conflict(new { error = "upload_missing" }),
            ExerciseMediaOutcome.Conflict => Conflict(new { error = "conflict" }),
            ExerciseMediaOutcome.UploadRejected => StatusCode(422, new { error = "upload_rejected" }),
            _ => StatusCode(500),
        };

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
