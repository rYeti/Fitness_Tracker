using FitTracker.Api.DTOs;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>Profile pictures: the caller's own, and the ones they may see. Free for everyone. The
/// bytes never pass through here: the app PUTs to, and GETs from, the store's presigned URLs. See
/// docs/profile-pictures.md.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class AvatarController(IAvatarService service) : ControllerBase
{
    private readonly IAvatarService _service = service;

    /// <summary>The caller's picture and those of their Active trainer or clients.</summary>
    [HttpGet]
    public async Task<IActionResult> GetAll()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Ok(await _service.ListAsync(userId));
    }

    /// <summary>A presigned PUT URL for a picture id the app minted.</summary>
    [HttpPost("upload")]
    public IActionResult MintUpload([FromBody] AvatarRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        if (request.AvatarId == Guid.Empty) return BadRequest(new { error = "avatar_id_required" });
        return _service.MintUpload(userId, request.AvatarId) is { } urls ? Ok(urls) : Map(AvatarOutcome.Disabled)!;
    }

    /// <summary>Makes an uploaded picture the caller's current one.</summary>
    [HttpPut]
    public async Task<IActionResult> Set([FromBody] AvatarRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        if (request.AvatarId == Guid.Empty) return BadRequest(new { error = "avatar_id_required" });
        return Map(await _service.SetAsync(userId, request.AvatarId)) ?? NoContent();
    }

    /// <summary>Removes the caller's picture.</summary>
    [HttpDelete]
    public async Task<IActionResult> Remove()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Map(await _service.RemoveAsync(userId)) ?? NoContent();
    }

    private IActionResult? Map(AvatarOutcome outcome) => outcome switch
    {
        AvatarOutcome.Ok => null,
        // 503, not 500: nothing is broken, this deployment has no store.
        AvatarOutcome.Disabled => StatusCode(503, new { error = "attachments_disabled" }),
        AvatarOutcome.NotUploaded => BadRequest(new { error = "avatar_not_uploaded" }),
        AvatarOutcome.TooLarge => BadRequest(new { error = "attachment_too_large" }),
        _ => StatusCode(500),
    };
}
