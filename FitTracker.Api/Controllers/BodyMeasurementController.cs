using FitTracker.Api.DTOs;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>A user's own body measurements. Deliberately without any premium check: the
/// feature is premium on the device and in the console's read, but a write the API refused
/// would be a dirty row that never leaves the phone and holds back every pull of the table
/// (docs/mobile-data-usage.md). See docs/trainer-body-measurements.md.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class BodyMeasurementController(IBodyMeasurementService service) : ControllerBase
{
    private readonly IBodyMeasurementService _service = service;

    /// <summary>Records an entry. A repeat of the request's id updates the row it made.</summary>
    [HttpPost]
    public async Task<IActionResult> Create([FromBody] BodyMeasurementRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Ok(await _service.LogAsync(request, userId));
    }

    /// <summary>The caller's entries, newest first.</summary>
    [HttpGet]
    public async Task<IActionResult> GetAll()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return Ok(await _service.GetAsync(userId));
    }

    /// <summary>Replaces an entry of the caller's.</summary>
    [HttpPut("{id:guid}")]
    public async Task<IActionResult> Update([FromRoute] Guid id, [FromBody] BodyMeasurementRequestDto request)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        var result = await _service.UpdateAsync(id, userId, request);
        return result == null ? NotFound() : Ok(result);
    }

    /// <summary>Deletes an entry of the caller's.</summary>
    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> Delete([FromRoute] Guid id)
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();
        return await _service.DeleteAsync(id, userId) ? NoContent() : NotFound();
    }
}
