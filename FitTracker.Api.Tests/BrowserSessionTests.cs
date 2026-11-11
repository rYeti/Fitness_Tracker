using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-009 (docs/security-medium-findings.md): in a browser the refresh token sits in
/// storage any script in the page can read, so a browser's session lives a day, renewed by
/// use, instead of a month.
/// </summary>
public class BrowserSessionTests : IDisposable
{
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private AuthService Auth(string? origin) => new(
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
        null!,
        new NoSubscriptions(),
        new HttpContextAccessor { HttpContext = Request(origin) });

    private static DefaultHttpContext Request(string? origin)
    {
        var context = new DefaultHttpContext();
        if (origin != null) context.Request.Headers.Origin = origin;
        return context;
    }

    private async Task<RefreshToken> Latest() =>
        await _fx.Db.RefreshTokens.AsNoTracking().OrderByDescending(t => t.CreatedAt).FirstAsync();

    private Task Register(string? origin) => Auth(origin).RegisterAsync(
        "sam", "sam@example.com", "correct-horse", "Sam", "Reyes", new DateTime(1990, 1, 1), ConsentVersions.Health);

    [Fact]
    public async Task A_browser_sign_in_lasts_a_day_and_the_app_keeps_a_month()
    {
        await Register(origin: null);
        Assert.False((await Latest()).Browser);
        Assert.True((await Latest()).ExpiresAt > DateTime.UtcNow.AddDays(29));

        await Auth("https://app.forgeform.de").LoginAsync("sam", "correct-horse");

        var browser = await Latest();
        Assert.True(browser.Browser);
        Assert.InRange(browser.ExpiresAt, DateTime.UtcNow.AddHours(23), DateTime.UtcNow + AuthService.BrowserRefreshLifetime);
    }

    [Fact]
    public async Task Each_refresh_renews_the_day_and_stays_a_browser_session_whatever_it_sends()
    {
        await Register(origin: null);
        var session = (await Auth("https://app.forgeform.de").LoginAsync("sam", "correct-horse"))!;

        // The row decides, not the header: dropping Origin doesn't buy a month.
        await Auth(origin: null).RefreshAsync(session.RefreshToken);

        var renewed = await Latest();
        Assert.True(renewed.Browser);
        Assert.True(renewed.ExpiresAt < DateTime.UtcNow.AddDays(2));
    }

    private sealed class NoEmail : FitTracker.Api.Services.Interfaces.IEmailService
    {
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }
}
