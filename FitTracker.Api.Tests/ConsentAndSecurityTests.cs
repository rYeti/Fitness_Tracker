using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.IdentityModel.Tokens;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The code halves of docs/legal-compliance-eu-de.md §7 and §10: health data and sharing
/// it with a trainer need explicit, recorded consent that the API enforces, and the
/// account-recovery paths must not leave a leaked token or an old session usable.
/// None of this fails to compile or crashes when it is wrong, which is why it is pinned here.
/// </summary>
public class ConsentAndSecurityTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly CapturingEmail _email = new();

    public void Dispose() => _fx.Dispose();

    private AuthService Auth() => new(
        new UserRepository(_fx.Db),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        }).Build(),
        _fx.Db,
        _email,
        new TrainerLicenceRepository(_fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        null!,
        new NoSubscriptions());

    private Task<AuthResponseDto?> Register(string name = "sam") => Auth().RegisterAsync(
        name, $"{name}@example.com", "correct-horse", "Sam", "Reyes",
        new DateTime(1990, 1, 1), ConsentVersions.Health);

    // ── Health-data consent ─────────────────────────────────────────────────

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("0")]
    public async Task Registration_is_refused_without_the_current_health_consent(string? version)
    {
        var result = await Auth().RegisterAsync(
            "sam", "sam@example.com", "correct-horse", "Sam", "Reyes",
            new DateTime(1990, 1, 1), version);

        Assert.Null(result);
        Assert.Empty(await _fx.Db.Users.ToListAsync());
    }

    [Fact]
    public async Task Registration_records_when_and_which_wording_was_accepted()
    {
        var before = DateTime.UtcNow.AddSeconds(-1);
        await Register();

        var user = await _fx.Db.Users.SingleAsync();
        Assert.Equal(ConsentVersions.Health, user.HealthConsentVersion);
        Assert.True(user.HealthConsentAt >= before);
    }

    [Fact]
    public async Task The_register_endpoint_answers_with_a_code_the_app_can_translate()
    {
        var controller = new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance);

        var result = await controller.Register(new RegisterRequestDto
        {
            Username = "sam", Email = "sam@example.com", Password = "correct-horse",
            FirstName = "Sam", LastName = "Reyes", DateOfBirth = new DateTime(1990, 1, 1),
        });

        var bad = Assert.IsType<BadRequestObjectResult>(result);
        Assert.Equal("health_consent_required", bad.Value!.GetType().GetProperty("error")!.GetValue(bad.Value));
    }

    [Fact]
    public async Task An_account_made_before_the_consent_existed_is_asked_once()
    {
        var user = _fx.AddUser();
        var controller = StatusController(user.Id);

        Assert.True((await Status(controller)).HealthConsentRequired);

        Assert.False(await Auth().RecordHealthConsentAsync(user.Id, "0"));
        Assert.True((await Status(controller)).HealthConsentRequired);

        Assert.True(await Auth().RecordHealthConsentAsync(user.Id, ConsentVersions.Health));
        Assert.False((await Status(controller)).HealthConsentRequired);
    }

    private TrainerClientController StatusController(Guid callerId) => new(
        new TrainerClientService(
            new TrainerClientRepository(_fx.Db), new TrainerLicenceRepository(_fx.Db),
            new TrainerNutrientPinRepository(_fx.Db), new UserNutrientPinRepository(_fx.Db),
            new RevenueCatSubscriptionRepository(_fx.Db)),
        new UserRepository(_fx.Db),
        liveUpdates: null!) // status sends no live update
    {
        ControllerContext = new ControllerContext
        {
            HttpContext = new DefaultHttpContext
            {
                User = new ClaimsPrincipal(new ClaimsIdentity(
                    [new Claim(ClaimTypes.NameIdentifier, callerId.ToString())], "Test")),
            },
        },
    };

    private static async Task<TrainerClientStatusDto> Status(TrainerClientController c) =>
        Assert.IsType<TrainerClientStatusDto>(Assert.IsType<OkObjectResult>(await c.GetStatus()).Value);

    // ── Sharing with a trainer ──────────────────────────────────────────────

    [Theory]
    [InlineData(null)]
    [InlineData("0")]
    public async Task Redeeming_an_invite_needs_the_sharing_consent_and_changes_nothing_without_it(string? version)
    {
        var trainer = _fx.AddUser();
        _fx.AddLicence(trainer.Id);
        var client = _fx.AddUser();
        var repo = new TrainerClientRepository(_fx.Db);
        var invite = (await repo.CreateInviteAsync(trainer.Id)).Invite!;

        var result = await repo.AcceptInviteAsync(invite.InviteCode, client.Id, version);

        Assert.Equal(AcceptInviteStatus.ConsentRequired, result.Status);
        var row = await _fx.Db.TrainerClients.SingleAsync();
        Assert.Equal(TrainerClientStatus.Pending, row.Status);
        Assert.Null(row.ClientId);
    }

    [Fact]
    public async Task Redeeming_records_the_wording_and_the_status_names_the_relationship_to_leave()
    {
        var trainer = _fx.AddUser();
        _fx.AddLicence(trainer.Id);
        var client = _fx.AddUser();
        var repo = new TrainerClientRepository(_fx.Db);
        var invite = (await repo.CreateInviteAsync(trainer.Id)).Invite!;

        await repo.AcceptInviteAsync(invite.InviteCode, client.Id, ConsentVersions.TrainerSharing);

        var row = await _fx.Db.TrainerClients.SingleAsync();
        Assert.Equal(ConsentVersions.TrainerSharing, row.SharingConsentVersion);
        Assert.NotNull(row.AcceptedAt);
        Assert.Equal(row.Id, (await Status(StatusController(client.Id))).RelationshipId);
    }

    // ── Password reset and sessions ─────────────────────────────────────────

    [Fact]
    public async Task A_reset_token_is_stored_hashed_and_still_redeems_once()
    {
        await Register();
        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        var raw = Uri.UnescapeDataString(_email.Link!.Split("token=")[1]);

        var stored = await _fx.Db.PasswordResetTokens.SingleAsync();
        Assert.NotEqual(raw, stored.Token);

        Assert.True(await Auth().ResetPasswordAsync(raw, "a-new-password"));
        Assert.False(await Auth().ResetPasswordAsync(raw, "another-password"));
        // The stored value is not itself a credential.
        Assert.False(await Auth().ResetPasswordAsync(stored.Token, "another-password"));
    }

    [Fact]
    public async Task Resetting_the_password_ends_every_session()
    {
        var session = (await Register())!;
        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        var raw = Uri.UnescapeDataString(_email.Link!.Split("token=")[1]);

        await Auth().ResetPasswordAsync(raw, "a-new-password");

        Assert.Null(await Auth().RefreshAsync(session.RefreshToken));
    }

    [Fact]
    public async Task Changing_the_password_signs_out_other_devices_and_keeps_this_one_in()
    {
        var other = (await Register())!;
        var user = await _fx.Db.Users.SingleAsync();

        Assert.Null(await Auth().ChangePasswordAsync(user.Id, "wrong", "a-new-password"));
        Assert.NotNull(await Auth().RefreshAsync(other.RefreshToken)); // a wrong password changes nothing
        var fresh = (await Auth().LoginAsync("sam", "correct-horse"))!;

        var mine = await Auth().ChangePasswordAsync(user.Id, "correct-horse", "a-new-password");

        Assert.NotNull(mine);
        // This device first: presenting the revoked one trips reuse detection, which
        // revokes the whole chain.
        Assert.NotNull(await Auth().RefreshAsync(mine!.RefreshToken));
        Assert.Null(await Auth().RefreshAsync(fresh.RefreshToken));
        Assert.NotNull(await Auth().LoginAsync("sam", "a-new-password"));
    }

    // ── Profile updates (docs/security-profile-and-session.md) ──────────────

    private static readonly DateTime Dob = new(1990, 1, 1);

    /// <summary>The session an access token names, read the way a client never does.</summary>
    private static Guid? SessionOf(string accessToken) =>
        Guid.TryParse(new JwtSecurityTokenHandler().ReadJwtToken(accessToken).Payload["sid"] as string, out var id) ? id : null;

    private async Task<string> ResetPassword()
    {
        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        var raw = Uri.UnescapeDataString(_email.Link!.Split("token=")[1]);
        Assert.True(await Auth().ResetPasswordAsync(raw, "a-new-password"));
        return raw;
    }

    [Fact]
    public async Task An_access_token_that_outlived_a_reset_cannot_mint_a_session_or_change_the_profile()
    {
        var stolen = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;
        await ResetPassword();

        var result = await Auth().UpdateProfileAsync(id, SessionOf(stolen.Token), null, "Mallory", "Reyes", "sam@example.com", Dob, null);

        Assert.Equal(UpdateProfileStatus.SessionEnded, result.Status);
        Assert.Null(result.Response);
        Assert.Equal("Sam", (await _fx.Db.Users.SingleAsync()).FirstName);
        Assert.DoesNotContain(await _fx.Db.RefreshTokens.ToListAsync(), t => t.RevokedAt == null);
    }

    [Fact]
    public async Task A_token_without_a_session_cannot_update_the_profile()
    {
        // Every access token minted before the sid claim existed; they run out within the hour.
        await Register();
        var id = (await _fx.Db.Users.SingleAsync()).Id;

        var result = await Auth().UpdateProfileAsync(id, null, null, "Mallory", "Reyes", "sam@example.com", Dob, null);

        Assert.Equal(UpdateProfileStatus.SessionEnded, result.Status);
        Assert.Equal("Sam", (await _fx.Db.Users.SingleAsync()).FirstName);
    }

    [Fact]
    public async Task A_profile_update_rotates_the_session_so_a_thief_loses_it_at_the_owners_next_refresh()
    {
        var owner = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;

        // A shipped build stores the pair this answers with, exactly as before.
        var updated = await Auth().UpdateProfileAsync(id, SessionOf(owner.Token), null, "Samantha", "Reyes", "sam@example.com", Dob, null);
        Assert.Equal(UpdateProfileStatus.Updated, updated.Status);
        Assert.Equal("Samantha", updated.Response!.FirstName);
        Assert.Equal(1, await _fx.Db.RefreshTokens.CountAsync(t => t.RevokedAt == null));

        // Had someone else made that call with a copied access token, the owner still holds
        // the old refresh token: presenting it is reuse, and it ends the copy's session too.
        Assert.Null(await Auth().RefreshAsync(owner.RefreshToken));
        Assert.Null(await Auth().RefreshAsync(updated.Response.RefreshToken));
    }

    [Fact]
    public async Task The_rotated_token_refreshes_and_names_its_own_session()
    {
        var s = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;

        var updated = (await Auth().UpdateProfileAsync(id, SessionOf(s.Token), null, "Samantha", "Reyes", "sam@example.com", Dob, null)).Response!;
        var again = await Auth().UpdateProfileAsync(id, SessionOf(updated.Token), null, "Sam", "Reyes", "sam@example.com", Dob, null);

        Assert.Equal(UpdateProfileStatus.Updated, again.Status);
        Assert.NotNull(await Auth().RefreshAsync(again.Response!.RefreshToken));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("wrong")]
    public async Task Changing_the_email_needs_the_current_password(string? password)
    {
        var s = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;

        var result = await Auth().UpdateProfileAsync(id, SessionOf(s.Token), password, "Sam", "Reyes", "attacker@example.com", Dob, null);

        Assert.Equal(UpdateProfileStatus.PasswordRequired, result.Status);
        Assert.Equal("sam@example.com", (await _fx.Db.Users.SingleAsync()).Email);
        // So the reset link still goes nowhere but the owner.
        await Auth().ForgotPasswordAsync("attacker@example.com", "https://api.example/reset");
        Assert.Null(_email.Link);
        Assert.NotNull(await Auth().RefreshAsync(s.RefreshToken)); // a refusal rotates nothing
    }

    [Fact]
    public async Task The_email_changes_with_the_password_and_the_rest_without_it()
    {
        var s = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;

        // What every older build sends: the stored email back, no password.
        var unchanged = await Auth().UpdateProfileAsync(id, SessionOf(s.Token), null, "Samantha", "Reyes", "sam@example.com", Dob, null);
        Assert.Equal(UpdateProfileStatus.Updated, unchanged.Status);

        var changed = await Auth().UpdateProfileAsync(id, SessionOf(unchanged.Response!.Token), "correct-horse", "Samantha", "Reyes", "sam@new.example", Dob, null);
        Assert.Equal(UpdateProfileStatus.Updated, changed.Status);
        Assert.Equal("sam@new.example", (await _fx.Db.Users.SingleAsync()).Email);
    }

    [Fact]
    public async Task The_endpoint_answers_an_ended_session_with_a_challenge_and_a_missing_password_with_a_code()
    {
        var s = (await Register())!;
        var id = (await _fx.Db.Users.SingleAsync()).Id;
        var request = new UpdateProfileRequestDto
        {
            FirstName = "Sam", LastName = "Reyes", Email = "attacker@example.com", DateOfBirth = Dob,
        };

        var bad = Assert.IsType<BadRequestObjectResult>(await ProfileController(id, SessionOf(s.Token)).UpdateProfile(request));
        Assert.Equal("current_password_required", bad.Value!.GetType().GetProperty("error")!.GetValue(bad.Value));

        // A challenge, not a bare 401: the app reads WWW-Authenticate: Bearer as "this session is over".
        Assert.IsType<ChallengeResult>(await ProfileController(id, null).UpdateProfile(request));
    }

    private AuthController ProfileController(Guid userId, Guid? sessionId)
    {
        var claims = new List<Claim> { new(ClaimTypes.NameIdentifier, userId.ToString()) };
        if (sessionId != null) claims.Add(new Claim(ClaimTypes.Sid, sessionId.ToString()!));
        return new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(new ClaimsIdentity(claims, "Test")) },
            },
        };
    }

    [Fact]
    public async Task The_session_claim_survives_the_jwt_middleware()
    {
        // The claim is renamed on the way in (sid becomes ClaimTypes.Sid). Nothing but a real
        // bearer pipeline shows which name a controller sees.
        const string key = "test-signing-key-that-is-long-enough-for-hs256";
        var s = (await Register())!;
        using var host = await new HostBuilder()
            .ConfigureWebHost(web => web
                .UseTestServer()
                .ConfigureServices(services => services
                    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
                    .AddJwtBearer(o => o.TokenValidationParameters = new TokenValidationParameters
                    {
                        ValidIssuer = "forgeform-tests",
                        ValidAudience = "forgeform-tests",
                        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)),
                    }))
                .Configure(app =>
                {
                    app.UseAuthentication();
                    app.Run(context => context.Response.WriteAsync(
                        context.User.TryGetSessionId(out var sid) ? sid.ToString() : "none"));
                }))
            .StartAsync();
        var client = host.GetTestClient();
        client.DefaultRequestHeaders.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", s.Token);

        var seen = await client.GetStringAsync("http://localhost/");

        Assert.Equal((await _fx.Db.RefreshTokens.SingleAsync()).Id.ToString(), seen);
    }

    // ── Headers ─────────────────────────────────────────────────────────────

    [Fact]
    public async Task Every_answer_carries_the_security_headers_even_over_plain_http()
    {
        using var host = await new HostBuilder()
            .ConfigureWebHost(web => web
                .UseTestServer()
                .Configure(app =>
                {
                    app.UseSecurityHeaders();
                    app.Run(context => context.Response.WriteAsync("ok"));
                }))
            .StartAsync();

        var response = await host.GetTestClient().GetAsync("http://localhost/anything");

        Assert.Contains("max-age=", response.Headers.GetValues("Strict-Transport-Security").Single());
        Assert.Equal("nosniff", response.Headers.GetValues("X-Content-Type-Options").Single());
        Assert.Equal("no-referrer", response.Headers.GetValues("Referrer-Policy").Single());
        Assert.Equal("frame-ancestors 'none'", response.Headers.GetValues("Content-Security-Policy").Single());
    }

    private sealed class CapturingEmail : IEmailService
    {
        public string? Link { get; private set; }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Link = resetLink;
            return Task.CompletedTask;
        }
    }
}
