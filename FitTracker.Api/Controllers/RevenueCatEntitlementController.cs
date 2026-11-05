using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace FitTracker.Api.Controllers;

/// <summary>
/// Lets a signed-in user ask for their own store entitlement to be re-read from
/// RevenueCat. Not on <see cref="RevenueCatWebhookController"/>: that class is
/// <c>[AllowAnonymous]</c>, which would override an <c>[Authorize]</c> on an action.
/// </summary>
[ApiController]
[Route("api/revenuecat")]
[Authorize]
public class RevenueCatEntitlementController(IRevenueCatService service) : ControllerBase
{
    private readonly IRevenueCatService _service = service;

    /// <summary>204 once RevenueCat has answered, whatever it said; the status endpoint
    /// reports the result. 503 means it couldn't be asked, which is not a "no".</summary>
    [HttpPost("refresh")]
    [EnableRateLimiting("store-refresh")]
    public async Task<IActionResult> Refresh()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();

        return await _service.RefreshFromStoreAsync(userId)
            ? NoContent()
            : StatusCode(StatusCodes.Status503ServiceUnavailable, new { error = "store_unavailable" });
    }
}
