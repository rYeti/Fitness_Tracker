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
    /// <param name="attempts">The per-username login budget.</param>
    /// <returns>An <see cref="AuthResponseDto"/> on success, 401 Unauthorized if credentials are invalid,
    /// or 429 once this username has used its attempts.</returns>
    [EnableRateLimiting("auth")]
    [HttpPost("login")]
    public async Task<IActionResult> Login(
        [FromBody] LoginRequestDto request, [FromServices] LoginAttemptLimiter attempts)
    {
        // Per account, on top of the per-IP policy: many addresses still get ten guesses.
        if (!attempts.TryAcquire(request.Username))
        {
            return StatusCode(StatusCodes.Status429TooManyRequests);
        }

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

        var result = await _authService.RegisterAsync(request.Username, request.Email, request.Password, request.FirstName, request.LastName, request.DateOfBirth, request.HealthConsentVersion, accountType, VerifyEmailUrl());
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
    /// <param name="request">The updated profile fields. <c>Email</c> must be the current address.</param>
    /// <returns>An updated <see cref="AuthResponseDto"/> on success, 400 <c>email_change_needs_confirmation</c>
    /// for a different address (that goes through <c>email-change</c>), 400 <c>too_young</c> for a date of birth
    /// changed to one under the minimum age, or 404 Not Found if the user does not exist.</returns>
    [Authorize]
    [HttpPut("profile")]
    public async Task<IActionResult> UpdateProfile([FromBody] UpdateProfileRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        AuthResponseDto? result;
        try
        {
            result = await _authService.UpdateProfileAsync(userId, request.FirstName, request.LastName, request.Email, request.DateOfBirth, request.ProfileImageUrl);
        }
        catch (EmailChangeNeedsConfirmationException)
        {
            return BadRequest(new
            {
                error = "email_change_needs_confirmation",
                message = "Change the email address through api/Auth/email-change.",
            });
        }
        catch (TooYoungException)
        {
            return BadRequest(new
            {
                error = "too_young",
                message = $"An account needs an age of at least {MinimumAge.Years}.",
            });
        }
        if (result == null) return NotFound("User not found.");

        return Ok(result);
    }

    /// <summary>Starts a change of the caller's email address (FF-SEC-005): the current
    /// password is checked, the new address is sent a confirmation link and the old one a notice.</summary>
    /// <returns>202 Accepted once the link is sent; 400 <c>wrong_password</c> or <c>same_email</c>;
    /// 409 <c>email_taken</c>; 503 <c>email_not_sent</c> if the link could not be mailed.</returns>
    [Authorize]
    [HttpPost("email-change")]
    public async Task<IActionResult> RequestEmailChange([FromBody] EmailChangeRequestDto request)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        var confirmUrl = $"{PublicBaseUrl()}/api/Auth/confirm-email";
        return await _authService.RequestEmailChangeAsync(userId, request.CurrentPassword, request.NewEmail, confirmUrl) switch
        {
            EmailChangeRequestResult.Sent => Accepted(new { pendingEmail = request.NewEmail.Trim() }),
            EmailChangeRequestResult.UserNotFound => NotFound("User not found."),
            EmailChangeRequestResult.WrongPassword => BadRequest(new { error = "wrong_password", message = "The current password is incorrect." }),
            EmailChangeRequestResult.SameEmail => BadRequest(new { error = "same_email", message = "That is already the account's address." }),
            EmailChangeRequestResult.EmailTaken => Conflict(new { error = "email_taken", message = "Another account uses that address." }),
            _ => StatusCode(StatusCodes.Status503ServiceUnavailable, new { error = "email_not_sent", message = "The confirmation email could not be sent. Try again later." }),
        };
    }

    /// <summary>The page the confirmation link opens: a button that posts the token back. Not
    /// applied on GET, because mail scanners open links, and an address typed by mistake
    /// belongs to someone else whose scanner would confirm it for them.</summary>
    [AllowAnonymous]
    [HttpGet("confirm-email")]
    public IActionResult ConfirmEmailPage([FromQuery] string? token)
    {
        var de = GermanReader();
        var form = $"""
            <form method="post" action="confirm-email">
            <input type="hidden" name="token" value="{System.Net.WebUtility.HtmlEncode(token ?? "")}">
            <button type="submit">{(de ? "Adresse bestätigen" : "Confirm address")}</button>
            </form>
            """;
        return Page(de, de ? "Neue E-Mail-Adresse bestätigen" : "Confirm your new email address", StatusCodes.Status200OK,
            $"<p>{(de ? "Mit dieser Adresse meldest du dich danach bei ForgeForm an und erhältst Passwort-Links." : "ForgeForm will use this address for your account and for password links.")}</p>{form}");
    }

    /// <summary>Applies the change the posted token was minted for, and signs out every session.</summary>
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    [HttpPost("confirm-email")]
    [Consumes("application/x-www-form-urlencoded")]
    // A browser posts here: its bodiless 415/429 stays bodiless rather than turning into JSON.
    [SkipStatusCodePages]
    public async Task<IActionResult> ConfirmEmail([FromForm] string? token)
    {
        var de = GermanReader();
        return await _authService.ConfirmEmailChangeAsync(token ?? "") switch
        {
            EmailChangeConfirmResult.Changed => Page(de, de ? "E-Mail-Adresse geändert" : "Email address changed", StatusCodes.Status200OK,
                $"<p>{(de ? "Melde dich in der App neu an." : "Sign in again in the app.")}</p>"),
            EmailChangeConfirmResult.EmailTaken => Page(de, de ? "Adresse vergeben" : "Address already in use", StatusCodes.Status409Conflict,
                $"<p>{(de ? "Ein anderes Konto verwendet diese Adresse inzwischen. Deine Adresse bleibt, wie sie war." : "Another account uses this address now. Your address stays as it was.")}</p>"),
            _ => Page(de, de ? "Link ungültig" : "Link not valid", StatusCodes.Status400BadRequest,
                $"<p>{(de ? "Der Link ist abgelaufen oder wurde schon verwendet. Fordere die Änderung in der App neu an." : "The link has expired or was already used. Ask for the change again in the app.")}</p>"),
        };
    }

    /// <summary>Mails the caller a new link that confirms their address (issue #200).</summary>
    /// <returns>202 Accepted once sent; 204 No Content when the address is already confirmed;
    /// 429 <c>too_many_requests</c> once the day's links are used; 503 <c>email_not_sent</c>.</returns>
    [Authorize]
    [HttpPost("email-confirmation")]
    public async Task<IActionResult> ResendEmailConfirmation()
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized();

        return await _authService.ResendEmailConfirmationAsync(userId, VerifyEmailUrl()) switch
        {
            EmailConfirmationResendResult.Sent => Accepted(),
            EmailConfirmationResendResult.AlreadyConfirmed => NoContent(),
            EmailConfirmationResendResult.UserNotFound => NotFound("User not found."),
            EmailConfirmationResendResult.TooMany => StatusCode(StatusCodes.Status429TooManyRequests, new { error = "too_many_requests", message = $"At most {AuthService.ConfirmationLinksPerDay} links a day." }),
            _ => StatusCode(StatusCodes.Status503ServiceUnavailable, new { error = "email_not_sent", message = "The confirmation email could not be sent. Try again later." }),
        };
    }

    private string VerifyEmailUrl() => $"{PublicBaseUrl()}/api/Auth/verify-email";

    /// <summary>The page the address-confirmation link opens: a button that posts the token back.
    /// Not applied on GET, for the reason <see cref="ConfirmEmailPage"/> gives: mail scanners
    /// open links, and a mistyped address is a stranger's whose scanner would confirm it.</summary>
    [AllowAnonymous]
    [HttpGet("verify-email")]
    public IActionResult VerifyEmailPage([FromQuery] string? token)
    {
        var de = GermanReader();
        var form = $"""
            <form method="post" action="verify-email">
            <input type="hidden" name="token" value="{System.Net.WebUtility.HtmlEncode(token ?? "")}">
            <button type="submit">{(de ? "Adresse bestätigen" : "Confirm address")}</button>
            </form>
            """;
        return Page(de, de ? "E-Mail-Adresse bestätigen" : "Confirm your email address", StatusCodes.Status200OK,
            $"<p>{(de ? "Bestätige, dass diese Adresse zu deinem ForgeForm-Konto gehört." : "Confirm that this address belongs to your ForgeForm account.")}</p>{form}");
    }

    /// <summary>Confirms the address the posted token was mailed to.</summary>
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    [HttpPost("verify-email")]
    [Consumes("application/x-www-form-urlencoded")]
    // A browser posts here: its bodiless 415/429 stays bodiless rather than turning into JSON.
    [SkipStatusCodePages]
    public async Task<IActionResult> VerifyEmail([FromForm] string? token)
    {
        var de = GermanReader();
        return await _authService.ConfirmEmailAsync(token ?? "")
            ? Page(de, de ? "E-Mail-Adresse bestätigt" : "Email address confirmed", StatusCodes.Status200OK,
                $"<p>{(de ? "Danke. Du kannst diese Seite schließen." : "Thank you. You can close this page.")}</p>")
            : Page(de, de ? "Link ungültig" : "Link not valid", StatusCodes.Status400BadRequest,
                $"<p>{(de ? "Der Link ist abgelaufen oder wurde schon verwendet. In der App kannst du einen neuen anfordern." : "The link has expired or was already used. You can ask for a new one in the app.")}</p>");
    }

    private bool GermanReader() =>
        Request.Headers.AcceptLanguage.ToString().StartsWith("de", StringComparison.OrdinalIgnoreCase);

    private ContentResult Page(bool de, string title, int status, string body)
    {
        Response.Headers.CacheControl = "no-store";
        return new ContentResult
        {
            StatusCode = status,
            ContentType = "text/html; charset=utf-8",
            Content = $$"""
                <!doctype html>
                <html lang="{{(de ? "de" : "en")}}">
                <head>
                <meta charset="utf-8">
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <meta name="robots" content="noindex">
                <title>{{title}}: ForgeForm</title>
                <style>
                  body { margin: 0; padding: 32px 16px; font-family: system-ui, sans-serif; background: #F5F5F5; color: #333; text-align: center; }
                  main { max-width: 420px; margin: 0 auto; }
                  .open { display: block; margin: 16px 0; padding: 12px 16px; border-radius: 8px; background: #B24B2B; color: #fff; font-weight: 700; text-decoration: none; }
                  .open[hidden] { display: none; }
                  button { margin-top: 16px; min-height: 44px; padding: 12px 16px; border: 0; border-radius: 8px; background: #B24B2B; color: #fff; font: inherit; font-weight: 700; }
                </style>
                </head>
                <body><main>
                <h1>{{title}}</h1>
                {{body}}
                </main></body>
                </html>
                """,
        };
    }

    /// <summary>The API's own public address, from configuration. Built from the request's Host
    /// header it would be whatever the caller sent (AllowedHosts is "*"), and the links built on
    /// it carry live tokens. The request host is only a fallback so a missing setting degrades
    /// a link rather than breaking it.</summary>
    private string PublicBaseUrl()
    {
        var baseUrl = _configuration["App:PublicBaseUrl"]?.TrimEnd('/');
        if (!string.IsNullOrEmpty(baseUrl)) return baseUrl;
        _logger.LogWarning("App:PublicBaseUrl is not set; building a link from the request host.");
        return $"{Request.Scheme}://{Request.Host}";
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
        catch (Exception ex) when (ex is Stripe.StripeException or SubscriptionNotCancelledException)
        {
            // Nothing was deleted: the account stays until its subscription is cancelled.
            _logger.LogError(ex, "Could not cancel a subscription of account {UserId}; nothing was deleted.", userId);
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
        await _authService.ForgotPasswordAsync(request.Email, ResetLinkBaseUrl());
        return Ok("If an account with that email exists, a reset link has been sent.");
    }

    /// <summary>Where the reset email points; the token follows in the fragment
    /// (<c>#token=</c>). <c>App:ResetLinkUrl</c> when set: the verified Android App Link
    /// (<c>https://app.forgeform.de/reset</c>), which Android opens in ForgeForm and every
    /// other device in the web app (docs/email-confirmation-and-app-links.md §2). It is set only
    /// once <c>assetlinks.json</c> carries the real certificate fingerprint, because before that
    /// an Android 11 or older would offer the link to any app claiming the host. Unset, the API's
    /// own page below, as before. Configuration either way, never the Host header.</summary>
    private string ResetLinkBaseUrl()
    {
        var appLink = _configuration["App:ResetLinkUrl"]?.TrimEnd('/');
        return !string.IsNullOrEmpty(appLink) ? appLink : $"{PublicBaseUrl()}/api/Auth/reset-password-redirect";
    }

    /// <summary>
    /// The page the reset email links to (FF-SEC-003), and still where links already mailed and
    /// an unset <c>App:ResetLinkUrl</c> lead. It used to redirect to
    /// <c>forgeform://reset-password?token=…</c>, and any installed app can claim that scheme
    /// and receive a live token. Now, on Android, its button is an <c>intent:</c> link naming
    /// ForgeForm's package, which no other app can receive (and which falls back to the web app
    /// when ForgeForm isn't installed); elsewhere it opens the web app's reset screen.
    /// The token arrives in the fragment (<c>#token=</c>), which no server, this one included,
    /// ever receives or logs, so the page's script reads it; <c>?token=</c> is still read for a
    /// link mailed before this changed, which lives 15 minutes.
    /// </summary>
    [HttpGet("reset-password-redirect")]
    [AllowAnonymous]
    public IActionResult ResetPasswordRedirect()
    {
        var de = GermanReader();
        var android = Request.Headers.UserAgent.ToString().Contains("Android");
        // The web app's address is the first allowed origin, as for invites and Stripe.
        var webApp = _configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()?.FirstOrDefault()?.TrimEnd('/');
        // shortcut: with no web app configured (local development) the old scheme link is all
        // there is off Android.
        var target = (android, string.IsNullOrEmpty(webApp)) switch
        {
            (true, _) => "android",
            (false, false) => "web",
            _ => "scheme",
        };
        var open = target == "web"
            ? (de ? "ForgeForm im Browser öffnen" : "Open ForgeForm in your browser")
            : (de ? "In ForgeForm öffnen" : "Open in ForgeForm");
        var invalid = de ? "Dieser Link ist unvollständig. Fordere in der App einen neuen an." : "This link is incomplete. Ask for a new one in the app.";
        // Constants and configuration only; the token is read and encoded by the browser.
        var script = $$"""
            <script>
            (function () {
              var token = new URLSearchParams(location.hash.slice(1)).get('token') ||
                          new URLSearchParams(location.search).get('token');
              // The token leaves this page's address, so the browser's history doesn't keep it.
              history.replaceState(null, '', location.pathname);
              if (!token) { document.getElementById('invalid').hidden = false; return; }
              var t = encodeURIComponent(token);
              var webApp = {{System.Text.Json.JsonSerializer.Serialize(webApp ?? "")}};
              var web = webApp + '/#reset=' + t;
              var links = {
                android: 'intent://reset-password?token=' + t +
                  '#Intent;scheme=forgeform;package=com.forgeform.app;' +
                  (webApp ? 'S.browser_fallback_url=' + encodeURIComponent(web) + ';' : '') + 'end',
                web: web,
                scheme: 'forgeform://reset-password?token=' + t
              };
              var a = document.getElementById('open');
              a.href = links[{{System.Text.Json.JsonSerializer.Serialize(target)}}];
              a.hidden = false;
            })();
            </script>
            """;
        return Page(de, de ? "Passwort zurücksetzen" : "Reset your password", StatusCodes.Status200OK,
            $"""<a id="open" class="open" hidden>{open}</a><p id="invalid" hidden>{invalid}</p>""" +
            $"<noscript><p>{(de ? "Diese Seite braucht JavaScript, um den Link an ForgeForm weiterzugeben." : "This page needs JavaScript to hand the link to ForgeForm.")}</p></noscript>" +
            script);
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