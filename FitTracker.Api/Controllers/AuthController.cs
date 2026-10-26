using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace FitTracker.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
/// <summary>Handles authentication and user account endpoints.</summary>
public class AuthController : ControllerBase
{
    private readonly IAuthService _authService;
    private readonly IConfiguration _configuration;
    private readonly ILogger<AuthController> _logger;

    public AuthController(IAuthService authService, IConfiguration configuration, ILogger<AuthController> logger)
    {
        _authService = authService;
        _configuration = configuration;
        _logger = logger;
    }

    /// <summary>Authenticates a user and returns a JWT token.</summary>
    /// <param name="request">The login credentials.</param>
    /// <returns>An <see cref="AuthResponseDto"/> on success, or 401 Unauthorized if credentials are invalid.</returns>
    [EnableRateLimiting("auth")]
    [HttpPost("login")]
    public async Task<IActionResult> Login([FromBody] LoginRequestDto request)
    {
        var result = await _authService.LoginAsync(request.Username, request.Password);
        if (result == null)
        {
            return Unauthorized("Invalid username or password.");
        }

        return Ok(result);
    }


    /// <summary>Registers a new user account.</summary>
    /// <param name="request">The registration details.</param>
    /// <returns>An <see cref="AuthResponseDto"/> on success, or 400 Bad Request if registration fails.</returns>
    [EnableRateLimiting("auth")]
    [HttpPost("register")]
    public async Task<IActionResult> Register([FromBody] RegisterRequestDto request)
    {
        // Absent means Trainee. An unrecognised value is refused rather than
        // defaulted, so a typo can't quietly produce the wrong kind of account.
        var accountType = AccountType.Trainee;
        if (!string.IsNullOrWhiteSpace(request.AccountType) &&
            !Enum.TryParse(request.AccountType, ignoreCase: true, out accountType))
        {
            // `error` is the contract; `message` is diagnostic and deliberately
            // not localized. The API has no localization and receives no
            // Accept-Language, so it cannot know the caller's language — the
            // client maps the code to its own translated wording (AuthFailure).
            // Never show this text to a user.
            return BadRequest(new
            {
                error = "unknown_account_type",
                message = $"Choose one of: {string.Join(", ", Enum.GetNames<AccountType>())}.",
            });
        }

        // Checked here so the client gets a code it can word in its own language, and
        // again in the service so no caller can skip it.
        if (request.HealthConsentVersion != ConsentVersions.Health)
        {
            return BadRequest(new
            {
                error = "health_consent_required",
                message = "Registration needs the current health-data consent.",
            });
        }

        if (!MinimumAge.IsMet(request.DateOfBirth, DateOnly.FromDateTime(DateTime.UtcNow)))
        {
            return BadRequest(new
            {
                error = "too_young",
                message = $"Registration needs an age of at least {MinimumAge.Years}.",
            });
        }

        var result = await _authService.RegisterAsync(request.Username, request.Email, request.Password, request.FirstName, request.LastName, request.DateOfBirth, request.HealthConsentVersion, accountType);
        if (result == null)
        {
            return BadRequest("Registration failed. Please check the provided information.");
        }

        return Ok(result);
    }

    /// <summary>Records the caller's explicit consent to the processing of their health
    /// data, for an account made before registration asked for it.</summary>
    /// <returns>204 No Content, or 400 Bad Request (<c>health_consent_required</c>) if the wording is not the current one.</returns>
    [Authorize]
    [HttpPost("health-consent")]
    public async Task<IActionResult> RecordHealthConsent([FromBody] ConsentRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        if (!await _authService.RecordHealthConsentAsync(userId, request.Version))
            return BadRequest(new
            {
                error = "health_consent_required",
                message = "That is not the current health-data consent.",
            });

        return NoContent();
    }

    /// <summary>Updates the authenticated user's profile information.</summary>
    /// <param name="request">The updated profile fields.</param>
    /// <returns>An updated <see cref="AuthResponseDto"/> with a rotated token pair on success;
    /// 401 with a Bearer challenge if the token's session has ended; 400
    /// (<c>current_password_required</c>) if the email changes without the current password;
    /// 404 Not Found if the user does not exist.</returns>
    [Authorize]
    [HttpPut("profile")]
    public async Task<IActionResult> UpdateProfile([FromBody] UpdateProfileRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        Guid? sessionId = User.TryGetSessionId(out var sid) ? sid : null;
        var result = await _authService.UpdateProfileAsync(userId, sessionId, request.CurrentPassword, request.FirstName, request.LastName, request.Email, request.DateOfBirth, request.ProfileImageUrl);
        return result.Status switch
        {
            UpdateProfileStatus.Updated => Ok(result.Response),
            UpdateProfileStatus.SessionEnded => Challenge(),
            UpdateProfileStatus.PasswordRequired => BadRequest(new
            {
                error = "current_password_required",
                message = "Changing the email needs the current password.",
            }),
            _ => NotFound("User not found."),
        };
    }

    /// <summary>Changes the authenticated user's password.</summary>
    /// <param name="request">The current and new passwords.</param>
    /// <returns>A fresh <see cref="AuthResponseDto"/> for this device on success (every other session is signed out), or 400 Bad Request if the current password is incorrect.</returns>
    [Authorize]
    [HttpPut("change-password")]
    public async Task<IActionResult> ChangePassword([FromBody] ChangePasswordRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        var result = await _authService.ChangePasswordAsync(userId, request.CurrentPassword, request.NewPassword);
        if (result == null) return BadRequest("Current password is incorrect.");

        return Ok(result);
    }

    /// <summary>Permanently deletes the authenticated user's account and all associated data.</summary>
    /// <param name="request">The user's current password for confirmation.</param>
    /// <returns>204 No Content on success, or 400 Bad Request if the password is incorrect.</returns>
    [Authorize]
    [HttpDelete("account")]
    public async Task<IActionResult> DeleteAccount([FromBody] DeleteAccountRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        bool success;
        try
        {
            success = await _authService.DeleteAccountAsync(userId, request.Password);
        }
        catch (Stripe.StripeException ex)
        {
            // Nothing was deleted: the account stays until its subscription is cancelled.
            _logger.LogError(ex, "Could not cancel the Stripe subscription of account {UserId}; nothing was deleted.", userId);
            return StatusCode(StatusCodes.Status503ServiceUnavailable, new
            {
                error = "subscription_not_cancelled",
                message = "The subscription could not be cancelled, so nothing was deleted. Try again later.",
            });
        }
        if (!success) return BadRequest("Password is incorrect.");

        return NoContent();
    }

    /// <summary>Requests a password reset email for the given address.</summary>
    [EnableRateLimiting("auth")]
    [HttpPost("forgot-password")]
    public async Task<IActionResult> ForgotPassword([FromBody] ForgotPasswordRequestDto request)
    {
        // The API's own public address, from configuration. Built from the request's Host
        // header it would be whatever the caller sent (AllowedHosts is "*"), and the link
        // in the email carries a live reset token. The request host is only a fallback so a
        // missing setting degrades the link rather than breaking resets.
        var baseUrl = _configuration["App:PublicBaseUrl"]?.TrimEnd('/');
        if (string.IsNullOrEmpty(baseUrl))
        {
            baseUrl = $"{Request.Scheme}://{Request.Host}";
            _logger.LogWarning("App:PublicBaseUrl is not set; building the password reset link from the request host.");
        }
        var resetBaseUrl = $"{baseUrl}/api/Auth/reset-password-redirect";
        await _authService.ForgotPasswordAsync(request.Email, resetBaseUrl);
        return Ok("If an account with that email exists, a reset link has been sent.");
    }

    /// <summary>
    /// Opens in the Gmail/browser Chrome Custom Tab and immediately redirects to the
    /// forgeform:// deep link so the app can handle the reset token.
    /// </summary>
    [HttpGet("reset-password-redirect")]
    [AllowAnonymous]
    public IActionResult ResetPasswordRedirect([FromQuery] string token)
    {
        var deepLink = $"forgeform://reset-password?token={Uri.EscapeDataString(token)}";
        return Redirect(deepLink);
    }

    /// <summary>Resets the user's password using a valid reset token.</summary>
    [EnableRateLimiting("auth")]
    [HttpPost("reset-password")]
    public async Task<IActionResult> ResetPassword([FromBody] ResetPasswordRequestDto request)
    {
        var success = await _authService.ResetPasswordAsync(request.Token, request.NewPassword);
        if (!success) return BadRequest("The reset link is invalid or has expired.");
        return Ok("Password updated successfully.");
    }

    /// <summary>Exchanges a valid refresh token for a new access token + refresh token pair.</summary>
    /// <param name="request">The refresh token to redeem.</param>
    /// <returns>An <see cref="AuthResponseDto"/> on success, or 401 Unauthorized if the refresh token is invalid, expired, or revoked.</returns>
    [HttpPost("refresh")]
    public async Task<IActionResult> Refresh([FromBody] RefreshRequestDto request)
    {
        var result = await _authService.RefreshAsync(request.RefreshToken);
        if (result == null) return Unauthorized("The refresh token is invalid or has expired.");
        return Ok(result);
    }

    /// <summary>Revokes a refresh token so it can no longer be used to obtain new access tokens.</summary>
    /// <param name="request">The refresh token to revoke.</param>
    /// <returns>204 No Content — always succeeds even if the token was already invalid/revoked.</returns>
    [HttpPost("logout")]
    public async Task<IActionResult> Logout([FromBody] RefreshRequestDto request)
    {
        await _authService.LogoutAsync(request.RefreshToken);
        return NoContent();
    }
}