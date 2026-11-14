using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace FitTracker.Api.Controllers;

/// <summary>Manages the trainer-client relationship lifecycle: invites, joining,
/// roster listing, and removal.</summary>
[ApiController]
[Route("api/[controller]")]
[Authorize]
public class TrainerClientController(
    ITrainerClientService service,
    IUserRepository users,
    LiveUpdateNotifier liveUpdates,
    IConfiguration configuration) : ControllerBase
{
    private readonly ITrainerClientService _service = service;
    private readonly IUserRepository _users = users;
    private readonly LiveUpdateNotifier _liveUpdates = liveUpdates;

    /// <summary>Returns whether the current user is a client of a trainer, and/or a
    /// trainer themselves, along with where their premium access comes from.</summary>
    [HttpGet("status")]
    public async Task<IActionResult> GetStatus()
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        var status = await _service.GetStatusAsync(userId.Value);

        // Asked here, with the answer the app already fetches on every start, so an
        // account made before registration asked for health consent is asked once.
        var user = await _users.GetUserByIdAsync(userId.Value);
        status.HealthConsentRequired = user?.HealthConsentAt == null;
        // The same answer tells the app whether to show "confirm your email" (issue #200).
        status.EmailUnconfirmed = user != null && user.EmailConfirmedAt == null;
        return Ok(status);
    }

    /// <summary>Trainer generates a one-time invite code to share with a client.</summary>
    [HttpPost("invite")]
    public async Task<IActionResult> CreateInvite()
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();

        var result = await _service.CreateInviteAsync(userId.Value);
        return result.Status switch
        {
            CreateInviteStatus.Ok => Ok(result.Invite),

            // 409 rather than 402: the trainer's plan is a fine plan, it's just
            // full. The seat numbers travel with the error so the console can
            // say "10 of 10 seats used" without asking again.
            CreateInviteStatus.SeatLimitReached => Conflict(new
            {
                error = "seat_limit_reached",
                message = $"Your plan covers {result.SeatLimit} clients and all of them are in use.",
                seatsUsed = result.SeatsUsed,
                seatLimit = result.SeatLimit,
            }),

            CreateInviteStatus.NotEntitled => StatusCode(StatusCodes.Status402PaymentRequired, new
            {
                error = "licence_lapsed",
                message = "Your licence has lapsed. Renew it to take on new clients.",
            }),

            CreateInviteStatus.NoLicence => StatusCode(StatusCodes.Status403Forbidden, new
            {
                error = "not_a_trainer",
                message = "Set up a trainer plan before inviting clients.",
            }),

            _ => StatusCode(StatusCodes.Status500InternalServerError),
        };
    }

    /// <summary>Trainer withdraws an invite they issued, freeing its seat.</summary>
    [HttpDelete("invite/{inviteId}")]
    public async Task<IActionResult> RevokeInvite(Guid inviteId)
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        return await _service.RevokeInviteAsync(inviteId, userId.Value)
            ? NoContent()
            : NotFound();
    }

    /// <summary>Trainer's outstanding invites, so they can share, re-copy or
    /// withdraw a code they've already generated.</summary>
    [HttpGet("invites")]
    public async Task<IActionResult> GetPendingInvites()
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        return Ok(await _service.GetPendingInvitesAsync(userId.Value));
    }

    /// <summary>Client joins a trainer using the invite code.</summary>
    [EnableRateLimiting("invite")]
    [HttpPost("join/{inviteCode}")]
    public async Task<IActionResult> JoinTrainer(string inviteCode, [FromBody] ConsentRequestDto? consent)
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();

        var result = await _service.AcceptInviteAsync(inviteCode, userId.Value, consent?.Version);
        if (result.Relationship is { } joined)
        {
            await _liveUpdates.RosterChangedAsync(joined.TrainerId, joined.ClientId);
            // One trainer per client: the join ended any other, and its chat with it. A second
            // code from the same trainer replaces that trainer's own relationship, but the chat
            // carries on under the new one, so its group is left alone.
            foreach (var replaced in result.ReplacedTrainerIds.Where(t => t != joined.TrainerId))
            {
                await _liveUpdates.ConversationEndedAsync(replaced, userId.Value);
            }
        }
        return result.Status switch
        {
            AcceptInviteStatus.Ok => Ok(result.Relationship),

            // Each failure gets its own message. Telling someone their code is
            // invalid when their trainer has simply run out of seats sends them
            // hunting for the wrong problem.
            AcceptInviteStatus.NotFound => BadRequest(new
            {
                error = "invalid_code",
                message = "That code doesn't match an invite. Check it and try again.",
            }),
            AcceptInviteStatus.Expired => BadRequest(new
            {
                error = "expired_code",
                message = "That invite has expired. Ask your trainer for a new code.",
            }),
            AcceptInviteStatus.SelfInvite => BadRequest(new
            {
                error = "self_invite",
                message = "That's your own invite code.",
            }),
            AcceptInviteStatus.TrainerAtSeatLimit => Conflict(new
            {
                error = "trainer_at_seat_limit",
                message = "Your trainer's plan is full. Ask them to free up a seat.",
            }),
            AcceptInviteStatus.TrainerNotEntitled => Conflict(new
            {
                error = "trainer_not_entitled",
                message = "Your trainer's plan isn't active. Ask them to renew it.",
            }),
            AcceptInviteStatus.ConsentRequired => BadRequest(new
            {
                error = "sharing_consent_required",
                message = "Joining a trainer needs your consent to share your data with them.",
            }),

            _ => StatusCode(StatusCodes.Status500InternalServerError),
        };
    }

    private const string PlayStoreUrl = "https://play.google.com/store/apps/details?id=com.forgeform.app";

    /// <summary>The invite link a trainer shares: a page that opens the app on the
    /// join screen with the code filled in, or the store when the app isn't installed.</summary>
    /// <remarks>Anonymous and reads nothing: whether the code is real is decided by
    /// <see cref="JoinTrainer"/>, so this page can't be used to probe for codes.</remarks>
    [AllowAnonymous]
    [HttpGet("join-link/{inviteCode}")]
    public IActionResult JoinLink(string inviteCode)
    {
        // The code is written into the page, so nothing but its own shape gets in.
        var code = inviteCode.ToUpperInvariant();
        if (!System.Text.RegularExpressions.Regex.IsMatch(code, "^[0-9A-F]{12}$")) return NotFound();

        var android = Request.Headers.UserAgent.ToString().Contains("Android");
        // Off Android (an iPhone, which has no app yet, or a computer) the client joins in
        // the web app, which reads ?invite= at startup. Its address is the first allowed
        // origin, as for Stripe's return. Unset, the old app link is all there is.
        // docs/trainer-invite-links.md section 8.
        var webApp = configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()?.FirstOrDefault()?.TrimEnd('/');
        var inBrowser = !android && !string.IsNullOrEmpty(webApp);
        // On Android, Chrome opens the app if it is installed and the fallback (the store) if not.
        var openLink = android
            ? $"intent://join-trainer?code={code}#Intent;scheme=forgeform;package=com.forgeform.app;" +
              $"S.browser_fallback_url={Uri.EscapeDataString(PlayStoreUrl)};end"
            : inBrowser ? $"{webApp}/?invite={code}" : $"forgeform://join-trainer?code={code}";

        var de = Request.Headers.AcceptLanguage.ToString().StartsWith("de", StringComparison.OrdinalIgnoreCase);
        var (lang, title, open, store, again, typeIt) = de
            ? ("de", "Deinem Trainer auf ForgeForm beitreten",
               inBrowser ? "ForgeForm im Browser öffnen" : "In ForgeForm öffnen", "ForgeForm bei Google Play laden",
               "Nach der Installation öffne diesen Link noch einmal.",
               "Oder gib diesen Code in der App unter Einstellungen → Trainer beitreten ein:")
            : ("en", "Join your trainer on ForgeForm",
               inBrowser ? "Open ForgeForm in your browser" : "Open in ForgeForm", "Get ForgeForm on Google Play",
               "Once it's installed, open this link again.",
               "Or enter this code in the app under Settings → Join a trainer:");
        // The store and "open it again" only mean something where the app can be installed.
        var storePart = inBrowser ? "" : $"""
            <a class="store" href="{PlayStoreUrl}">{store}</a>
            <p>{again}</p>
            """;

        var html = $$"""
            <!doctype html>
            <html lang="{{lang}}">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="robots" content="noindex">
            <title>{{title}}</title>
            <style>
              body { margin: 0; padding: 32px 16px; font-family: system-ui, sans-serif; background: #F5F5F5; color: #333; text-align: center; }
              main { max-width: 420px; margin: 0 auto; }
              a { display: block; margin: 16px 0; padding: 12px 16px; border-radius: 8px; font-weight: 700; text-decoration: none; }
              .open { background: #B24B2B; color: #fff; }
              .store { border: 1px solid #B24B2B; color: #B24B2B; }
              code { display: block; font-size: 24px; font-weight: 800; letter-spacing: 4px; margin-top: 8px; }
            </style>
            </head>
            <body><main>
            <h1>{{title}}</h1>
            <a class="open" href="{{openLink}}">{{open}}</a>
            {{storePart}}
            <p>{{typeIt}}<code>{{code}}</code></p>
            </main></body>
            </html>
            """;
        Response.Headers.CacheControl = "no-store";
        return Content(html, "text/html; charset=utf-8");
    }

    /// <summary>Returns the trainer's active client list.</summary>
    [HttpGet("my-clients")]
    public async Task<IActionResult> GetClients()
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        return Ok(await _service.GetClientsAsync(userId.Value));
    }

    /// <summary>The nutrients the caller's trainer has pinned for them to track,
    /// read-only. Defaults for a caller with no active trainer, or whose trainer
    /// never chose — see <see cref="ITrainerClientService.GetMyNutrientPinsAsync"/>.</summary>
    [HttpGet("my-nutrient-pins")]
    public async Task<IActionResult> GetMyNutrientPins()
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        return Ok(await _service.GetMyNutrientPinsAsync(userId.Value));
    }

    /// <summary>Replaces the caller's own pinned-nutrients selection — only for
    /// a user with no active trainer who holds the RevenueCat premium
    /// entitlement. See <see cref="ITrainerClientService.SetMyNutrientPinsAsync"/>.</summary>
    [HttpPut("my-nutrient-pins")]
    [BatchLimit]
    public async Task<IActionResult> SetMyNutrientPins([FromBody] List<string> nutrientKeys)
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();

        var result = await _service.SetMyNutrientPinsAsync(userId.Value, nutrientKeys);
        return result.Status switch
        {
            SetMyNutrientPinsStatus.Ok => Ok(result),
            SetMyNutrientPinsStatus.InvalidNutrientKey => BadRequest("Unrecognised nutrient key."),
            SetMyNutrientPinsStatus.HasActiveTrainer => StatusCode(StatusCodes.Status403Forbidden, new
            {
                error = "has_active_trainer",
                message = "Your trainer manages your tracked nutrients.",
            }),
            SetMyNutrientPinsStatus.NotEntitled => StatusCode(StatusCodes.Status403Forbidden, new
            {
                error = "not_entitled",
                message = "Choosing your own tracked nutrients requires Premium.",
            }),
            _ => StatusCode(StatusCodes.Status403Forbidden),
        };
    }

    /// <summary>Trainer removes a client, or client leaves their trainer.</summary>
    [HttpDelete("{relationshipId}")]
    public async Task<IActionResult> Remove(Guid relationshipId)
    {
        var userId = GetUserId();
        if (userId == null) return Unauthorized();
        var removed = await _service.RemoveRelationshipAsync(relationshipId, userId.Value);
        if (removed == null) return NotFound();
        if (removed.ClientId is { } clientId)
        {
            await _liveUpdates.RosterChangedAsync(removed.TrainerId, clientId);
            await _liveUpdates.ConversationEndedAsync(removed.TrainerId, clientId);
        }
        return NoContent();
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
