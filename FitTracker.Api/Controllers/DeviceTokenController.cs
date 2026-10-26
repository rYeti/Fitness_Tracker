using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>
/// Where a device says "notify me here" and, on sign-out, "stop".
/// </summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class DeviceTokenController(IDeviceTokenRepository deviceTokens, IAuthService auth) : ControllerBase
{
    private readonly IDeviceTokenRepository _deviceTokens = deviceTokens;
    private readonly IAuthService _auth = auth;

    public record RegisterDeviceTokenRequest(string Token, DevicePlatform Platform);

    /// <summary>
    /// Registers this device against the calling user, moving it off any previous
    /// owner.
    /// </summary>
    /// <remarks>
    /// Idempotent, and called on every launch as well as on every token refresh —
    /// FCM reissues tokens on its own schedule, so treating registration as a
    /// one-time event silently stops delivering to a device weeks later.
    /// <para>
    /// Only from a live session. A reset or a password change removes every token of the
    /// account; an access token that outlived it (up to an hour) must not put one back, or
    /// that phone keeps receiving the account's messages for good. The refusal is a Bearer
    /// challenge, so a foreground app refreshes and retries, and a token minted before the
    /// <c>sid</c> claim existed is refreshed into one that has it. docs/security-revocation-reach.md.
    /// </para>
    /// </remarks>
    [HttpPost]
    public async Task<IActionResult> Register([FromBody] RegisterDeviceTokenRequest request)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();

        if (!await _auth.IsSessionLiveAsync(userId.Value, User.TryGetSessionId(out var sid) ? sid : null))
            return Challenge();

        if (string.IsNullOrWhiteSpace(request.Token))
            return BadRequest("A device token is required.");

        await _deviceTokens.UpsertAsync(userId.Value, request.Token.Trim(), request.Platform);
        return NoContent();
    }

    /// <summary>Unregisters a device, on sign-out.</summary>
    /// <remarks>
    /// Deliberately not scoped to the caller. The client sends this while signing
    /// out, and the point is that the token stops belonging to *anyone* — a token
    /// left behind keeps delivering the previous user's messages to a phone
    /// somebody else is now holding. Knowing the token is proof enough of
    /// possession of the device, and the worst an attacker with one can do is
    /// stop their own notifications.
    /// </remarks>
    [HttpDelete("{token}")]
    public async Task<IActionResult> Unregister(string token)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();

        await _deviceTokens.DeleteAsync(token);
        return NoContent();
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
