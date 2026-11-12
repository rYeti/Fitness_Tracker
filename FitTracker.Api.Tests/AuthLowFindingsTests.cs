using System.Diagnostics;
using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The sign-in half of the Low findings of the November 2026 review (#189):
/// docs/security-low-findings-auth.md.
/// </summary>
public class AuthLowFindingsTests : IDisposable
{
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private static readonly IConfiguration Config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
    {
        ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
        ["Jwt:Issuer"] = "forgeform-tests",
        ["Jwt:Audience"] = "forgeform-tests",
    }).Build();

    private AuthService Auth(AppDbContext? db = null) => new(
        new UserRepository(db ?? _fx.Db),
        Config,
        db ?? _fx.Db,
        new NoEmail(),
        new TrainerLicenceRepository(db ?? _fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        new NoProgressPhotos(),
        new NoSubscriptions());

    private Task<AuthResponseDto?> Register(string username = "sam", string email = "sam@example.com") => Auth().RegisterAsync(
        username, email, "correct-horse", "Sam", "Reyes", new DateTime(1990, 1, 1), ConsentVersions.Health);

    // ── FF-SEC-011 ──────────────────────────────────────────────────────────

    [Fact]
    public async Task An_unknown_username_costs_a_password_check_like_a_known_one()
    {
        await Register();

        // The fastest of three, so a busy machine can only make either look slower. Without
        // the check an unknown name answers in about a millisecond; a BCrypt verify takes
        // a hundred times that.
        var known = await Fastest(() => Auth().LoginAsync("sam", "wrong-password"));
        var unknown = await Fastest(() => Auth().LoginAsync("nobody-by-this-name", "wrong-password"));

        Assert.True(unknown > known / 2, $"unknown username: {unknown.TotalMilliseconds} ms, known: {known.TotalMilliseconds} ms");
    }

    private static async Task<TimeSpan> Fastest(Func<Task<AuthResponseDto?>> login)
    {
        var fastest = TimeSpan.MaxValue;
        for (var i = 0; i < 3; i++)
        {
            var watch = Stopwatch.StartNew();
            Assert.Null(await login());
            if (watch.Elapsed < fastest) fastest = watch.Elapsed;
        }
        return fastest;
    }

    private sealed class NoEmail : IEmailService
    {
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }
}
