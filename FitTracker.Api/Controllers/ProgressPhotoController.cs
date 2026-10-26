using FitTracker.Api.DTOs;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>A user's own progress photos. Free for everyone, so no entitlement check anywhere;
/// the console reads the same list through <c>TrainerConsoleController</c>. The bytes never pass
/// through here: the app PUTs to, and GETs from, the store's presigned URLs. See
/// docs/trainer-progress-photos.md.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class ProgressPhotoController(IProgressPhotoService service) : ControllerBase
{
    private readonly IProgressPhotoService _service = service;

    /// <summary>Presigned PUT URLs for a photo id the app minted.</summary>
    [HttpPost("upload")]
    public async Task<IActionResult> MintUpload([FromBody] ProgressPhotoUploadRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        if (request.PhotoId == Guid.Empty) return BadRequest(new { error = "photo_id_required" });
        var result = await _service.MintUploadAsync(userId, request.PhotoId);
        return Map(result.Outcome) ?? Ok(result.Value);
    }

    /// <summary>Records a photo whose two objects have been uploaded. A repeat of the id answers with the same row.</summary>
    [HttpPost]
    public async Task<IActionResult> Create([FromBody] ProgressPhotoCreateRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        var result = await _service.CreateAsync(userId, request);
        return Map(result.Outcome) ?? Ok(result.Value);
    }

    /// <summary>The caller's photos, newest first.</summary>
    [HttpGet]
    public async Task<IActionResult> GetAll()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Ok(await _service.ListAsync(userId));
    }

    /// <summary>Deletes a photo of the caller's, both objects first.</summary>
    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> Delete(Guid id)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Map(await _service.DeleteAsync(userId, id)) ?? NoContent();
    }

    private IActionResult? Map(ProgressPhotoOutcome outcome) => outcome switch
    {
        ProgressPhotoOutcome.Ok => null,
        // 503, not 500: nothing is broken, this deployment has no store.
        ProgressPhotoOutcome.Disabled => StatusCode(503, new { error = "attachments_disabled" }),
        ProgressPhotoOutcome.IdBelongsElsewhere => Conflict(new { error = "photo_id_in_use" }),
        ProgressPhotoOutcome.AlreadyRecorded => Conflict(new { error = "photo_already_recorded" }),
        ProgressPhotoOutcome.NotUploaded => BadRequest(new { error = "photo_not_uploaded" }),
        ProgressPhotoOutcome.TooLarge => BadRequest(new { error = "attachment_too_large" }),
        ProgressPhotoOutcome.InvalidTakenAt => BadRequest(new { error = "invalid_taken_at" }),
        ProgressPhotoOutcome.NotFound => NotFound(),
        _ => StatusCode(500),
    };
}
