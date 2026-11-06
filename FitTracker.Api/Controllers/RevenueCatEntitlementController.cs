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
public class RevenueCatEntitlementController(IRevenueCatService service, IConfiguration configuration) : ControllerBase
{
    private readonly IRevenueCatService _service = service;

    /// <summary>The caller's own web purchase link: RevenueCat's hosted checkout, where Pro is
    /// bought in a browser (RevenueCat Billing, paid through Stripe). The link must carry the
    /// same app user id the Android app logs in with, the account's id, or the purchase lands on
    /// another RevenueCat customer; so it is built here from the token, never by the app.
    /// 404 while the web sells nothing (<c>RevenueCat:WebPurchaseLink</c> unset), which is how
    /// the app knows to point to the Android app instead. docs/web-pro-billing.md.</summary>
    [HttpGet("web-purchase-link")]
    public IActionResult WebPurchaseLink()
    {
        if (!User.TryGetUserId(out var userId)) return Unauthorized();

        var template = configuration["RevenueCat:WebPurchaseLink"];
        if (string.IsNullOrWhiteSpace(template)) return NotFound();
        return Ok(new { url = $"{template.TrimEnd('/')}/{Uri.EscapeDataString(userId.ToString())}" });
    }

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
