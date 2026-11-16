using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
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
        liveUpdates: null!, // status sends no live update
        configuration: null!) // nor reads configuration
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

    // ── Headers ─────────────────────────────────────────────────────────────

    private sealed class CapturingEmail : IEmailService
    {
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;

        public string? Link { get; private set; }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Link = resetLink;
            return Task.CompletedTask;
        }
    }
}
