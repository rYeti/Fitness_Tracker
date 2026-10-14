using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>The trainer's console meal library: build a meal once, send a copy to any client.
/// Everything except <c>send</c> acts on the trainer's own library and names no client; <c>send</c>
/// requires an Active relationship with the client it names (docs/trainer-nutrition-targets.md §8).</summary>
/// <remarks>Its own controller, as for programmes: the literal <c>meal-templates</c> segment
/// outranks <see cref="TrainerConsoleController"/>'s <c>{clientId}</c>. Every write carries
/// <see cref="RequireEntitledLicenceFilter"/>; the read doesn't.</remarks>
[ApiController]
[Route("api/TrainerConsole/meal-templates")]
[Authorize]
public class TrainerMealTemplateController(ITrainerMealTemplateService service) : ControllerBase
{
    /// <summary>Most items one meal may hold; a bound on what a single request can store.</summary>
    private const int MaxItems = 100;

    [HttpGet]
    public async Task<IActionResult> GetAll()
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return Ok(await service.GetAllAsync(trainerId.Value));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost]
    public async Task<IActionResult> Create([FromBody] MealTemplateRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        if (dto.Items.Count > MaxItems) return BadRequest();
        return Ok(await service.CreateAsync(trainerId.Value, dto));
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPut("{id:guid}")]
    public async Task<IActionResult> Update(Guid id, [FromBody] MealTemplateRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        if (dto.Items.Count > MaxItems) return BadRequest();
        var updated = await service.UpdateAsync(trainerId.Value, id, dto);
        return updated == null ? NotFound() : Ok(updated);
    }

    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpDelete("{id:guid}")]
    public async Task<IActionResult> Delete(Guid id)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        return await service.DeleteAsync(trainerId.Value, id) ? NoContent() : NotFound();
    }

    /// <summary>Gives a client a copy as one of their own meal templates. 404 when the caller isn't
    /// the client's Active trainer or the meal isn't theirs. A retry that names the same copy id
    /// returns the copy that is there; 409/410 come from the id filters.</summary>
    [ServiceFilter(typeof(RequireEntitledLicenceFilter))]
    [HttpPost("{id:guid}/send")]
    public async Task<IActionResult> Send(Guid id, [FromBody] SendLibraryMealTemplateRequestDto dto)
    {
        var trainerId = GetUserId();
        if (trainerId == null) return Unauthorized();
        var copy = await service.SendAsync(trainerId.Value, id, dto);
        return copy == null ? NotFound() : Ok(copy);
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
