using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using System.Security.Claims;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The code halves of docs/legal-compliance-eu-de.md §19: the minimum age is the API's to
/// enforce, a deleted account must stop paying before it goes, and expired tokens are not kept.
/// Each was a rule written only in a document; these make a build fail on it.
/// </summary>
public class LegalComplianceTests : IDisposable
{
    private const string Password = "correct-horse";
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private AuthService Auth(NoSubscriptions? subscriptions = null) => new(
        new UserRepository(_fx.Db),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        }).Build(),
        _fx.Db,
        new NoEmail(),
        new TrainerLicenceRepository(_fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        new NoProgressPhotos(),
        subscriptions ?? new NoSubscriptions());

    // ── Minimum age ─────────────────────────────────────────────────────────

    [Theory]
    [InlineData("2008-10-16", "2024-10-16", true)]  // the 16th birthday
    [InlineData("2008-10-17", "2024-10-16", false)] // the day before it
    [InlineData("2008-02-29", "2024-02-28", false)] // a leap-day birthday, by calendar date
    [InlineData("2008-02-29", "2024-02-29", true)]
    [InlineData("2009-01-01", "2024-12-31", false)] // 365 × 16 days would let this one through
    public void The_minimum_age_is_counted_in_calendar_years(string born, string today, bool met) =>
        Assert.Equal(met, MinimumAge.IsMet(DateTime.Parse(born), DateOnly.Parse(today)));

    [Fact]
    public async Task Registration_under_sixteen_is_refused_by_the_service_and_by_the_endpoint()
    {
        var fifteen = DateTime.UtcNow.Date.AddYears(-16).AddDays(1);

        Assert.Null(await Auth().RegisterAsync("kim", "kim@example.com", Password, "Kim", "Lenz", fifteen, ConsentVersions.Health));
        Assert.Empty(await _fx.Db.Users.ToListAsync());

        var controller = new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance);
        var result = await controller.Register(new RegisterRequestDto
        {
            Username = "kim", Email = "kim@example.com", Password = Password,
            FirstName = "Kim", LastName = "Lenz", DateOfBirth = fifteen,
            HealthConsentVersion = ConsentVersions.Health,
        });
        var bad = Assert.IsType<BadRequestObjectResult>(result);
        Assert.Equal("too_young", bad.Value!.GetType().GetProperty("error")!.GetValue(bad.Value));
    }

    // ── Deletion ends the subscription first ────────────────────────────────

    [Fact]
    public async Task Deleting_an_account_cancels_its_subscriptions()
    {
        var user = UserWithPassword();
        var subscriptions = new NoSubscriptions();

        Assert.True(await Auth(subscriptions).DeleteAccountAsync(user.Id, Password));

        Assert.Equal([user.Id], subscriptions.Cancelled);
        Assert.Empty(await _fx.Db.Users.ToListAsync());
    }

    // Stripe for a trainer's licence, RevenueCat Billing for Pro bought on the web.
    public static TheoryData<Exception> CancellationFailures =>
        [new Stripe.StripeException("Stripe is down"), new SubscriptionNotCancelledException("RevenueCat is down")];

    [Theory]
    [MemberData(nameof(CancellationFailures))]
    public async Task A_subscription_that_cannot_be_cancelled_keeps_the_account_and_answers_503(Exception failure)
    {
        var user = UserWithPassword();
        var failing = new NoSubscriptions { Throw = failure };
        var controller = new AuthController(Auth(failing), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, user.Id.ToString())], "test")),
                },
            },
        };

        var result = await controller.DeleteAccount(new DeleteAccountRequestDto { Password = Password });

        Assert.Equal(StatusCodes.Status503ServiceUnavailable, Assert.IsType<ObjectResult>(result).StatusCode);
        Assert.NotNull(await _fx.Db.Users.FindAsync(user.Id));
    }

    [Fact]
    public async Task A_wrong_password_cancels_nothing()
    {
        var user = UserWithPassword();
        var subscriptions = new NoSubscriptions();

        Assert.False(await Auth(subscriptions).DeleteAccountAsync(user.Id, "wrong"));
        Assert.Empty(subscriptions.Cancelled);
    }

    // ── Retention ───────────────────────────────────────────────────────────

    [Fact]
    public async Task The_retention_sweep_removes_expired_tokens_and_silent_devices_only()
    {
        var user = _fx.AddUser();
        var now = DateTime.UtcNow;
        _fx.Db.RefreshTokens.AddRange(
            new RefreshToken { Id = Guid.NewGuid(), UserId = user.Id, TokenHash = "expired", ExpiresAt = now.AddDays(-1) },
            // Revoked but still inside its lifetime: kept, so presenting it again trips reuse detection.
            new RefreshToken { Id = Guid.NewGuid(), UserId = user.Id, TokenHash = "revoked", ExpiresAt = now.AddDays(5), RevokedAt = now });
        _fx.Db.PasswordResetTokens.AddRange(
            new PasswordResetToken { Id = Guid.NewGuid(), UserId = user.Id, Token = "old", ExpiresAt = now.AddMinutes(-1) },
            new PasswordResetToken { Id = Guid.NewGuid(), UserId = user.Id, Token = "live", ExpiresAt = now.AddMinutes(10) });
        _fx.Db.DeviceTokens.AddRange(
            new DeviceToken { UserId = user.Id, Token = "gone", LastSeenAt = now.AddDays(-91) },
            new DeviceToken { UserId = user.Id, Token = "here", LastSeenAt = now.AddDays(-89) });
        await _fx.Db.SaveChangesAsync();

        Assert.Equal(3, await RetentionSweeper.SweepAsync(_fx.Db, now));

        _fx.Db.ChangeTracker.Clear();
        Assert.Equal("revoked", Assert.Single(await _fx.Db.RefreshTokens.ToListAsync()).TokenHash);
        Assert.Equal("live", Assert.Single(await _fx.Db.PasswordResetTokens.ToListAsync()).Token);
        Assert.Equal("here", Assert.Single(await _fx.Db.DeviceTokens.ToListAsync()).Token);
    }

    private User UserWithPassword()
    {
        var user = _fx.AddUser();
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(Password);
        _fx.Db.SaveChanges();
        return user;
    }

    private sealed class NoEmail : FitTracker.Api.Services.Interfaces.IEmailService
    {
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
    }
}
