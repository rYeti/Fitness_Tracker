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

    private readonly LogLines _log = new();

    private AuthService Auth(AppDbContext? db = null, IEmailService? email = null) => new(
        new UserRepository(db ?? _fx.Db),
        Config,
        db ?? _fx.Db,
        email ?? new NoEmail(),
        new TrainerLicenceRepository(db ?? _fx.Db),
        new InMemoryChatAttachmentStore(),
        _log,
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

    // ── FF-SEC-022 ──────────────────────────────────────────────────────────

    [Fact]
    public async Task A_refresh_that_loses_the_race_for_its_token_gets_nothing_and_ends_the_chain()
    {
        var session = (await Register())!;
        // Another request spends the token after this one has read it as unspent and before
        // this one writes anything: the window two simultaneous refreshes share.
        var spentElsewhere = new InterleavedCommit(
            """UPDATE "RefreshTokens" SET "RevokedAt" = '2026-11-12 00:00:00' WHERE "RevokedAt" IS NULL""");
        await using var racing = _fx.NewContext(spentElsewhere);

        var answer = await Auth(racing).RefreshAsync(session.RefreshToken);

        Assert.Null(answer);
        // Nothing was issued to the loser, and nothing is left unrevoked.
        Assert.Equal(1, await _fx.Db.RefreshTokens.CountAsync());
        Assert.Equal(0, await _fx.Db.RefreshTokens.CountAsync(t => t.RevokedAt == null));
    }

    [Fact]
    public async Task A_refresh_alone_still_rotates_and_links_the_chain()
    {
        var session = (await Register())!;

        var renewed = await Auth().RefreshAsync(session.RefreshToken);

        Assert.NotNull(renewed);
        var tokens = await _fx.Db.RefreshTokens.AsNoTracking().OrderBy(t => t.CreatedAt).ToListAsync();
        Assert.Equal(2, tokens.Count);
        Assert.NotNull(tokens[0].RevokedAt);
        Assert.Equal(tokens[1].Id, tokens[0].ReplacedByTokenId);
        Assert.Null(tokens[1].RevokedAt);
    }

    // ── FF-SEC-020 ──────────────────────────────────────────────────────────

    private async Task<User> Stored() => await _fx.Db.Users.AsNoTracking().SingleAsync(u => u.UserName == "sam");

    private static DateTime Aged(int years) => DateTime.UtcNow.Date.AddYears(-years);

    [Fact]
    public async Task A_profile_update_cannot_move_the_date_of_birth_under_the_minimum_age()
    {
        await Register();
        var user = await Stored();

        await Assert.ThrowsAsync<TooYoungException>(() =>
            Auth().UpdateProfileAsync(user.Id, "Sam", "Reyes", user.Email, Aged(14), null));

        Assert.Equal(user.DateOfBirth, (await Stored()).DateOfBirth);
        // An adult date is still a change anyone may make.
        Assert.NotNull(await Auth().UpdateProfileAsync(user.Id, "Sam", "Reyes", user.Email, Aged(30), null));
    }

    [Fact]
    public async Task The_endpoint_answers_too_young_with_400()
    {
        await Register();
        var user = await Stored();
        var controller = new Controllers.AuthController(Auth(), Config, NullLogger<Controllers.AuthController>.Instance)
        {
            ControllerContext = new()
            {
                HttpContext = new Microsoft.AspNetCore.Http.DefaultHttpContext
                {
                    User = new(new System.Security.Claims.ClaimsIdentity(
                        [new System.Security.Claims.Claim("sub", user.Id.ToString())], "test")),
                },
            },
        };

        var answer = await controller.UpdateProfile(new UpdateProfileRequestDto
        {
            FirstName = "Sam", LastName = "Reyes", Email = user.Email, DateOfBirth = Aged(14),
        });

        var refused = Assert.IsType<Microsoft.AspNetCore.Mvc.BadRequestObjectResult>(answer);
        Assert.Contains("too_young", System.Text.Json.JsonSerializer.Serialize(refused.Value));
    }

    [Fact]
    public async Task An_account_from_before_the_age_rule_can_still_edit_its_name()
    {
        await Register();
        var user = await _fx.Db.Users.SingleAsync();
        user.DateOfBirth = Aged(14);
        await _fx.Db.SaveChangesAsync();

        // The app sends the stored date back with every edit.
        var answer = await Auth().UpdateProfileAsync(user.Id, "Samuel", "Reyes", user.Email, user.DateOfBirth, null);

        Assert.Equal("Samuel", answer!.FirstName);
    }

    [Fact]
    public async Task An_address_is_stored_lower_case_and_another_spelling_of_it_is_taken()
    {
        var session = await Register(email: " Sam@Example.com ");

        Assert.Equal("sam@example.com", session!.Email);
        Assert.Equal("sam@example.com", (await Stored()).Email);
        Assert.Null(await Register(username: "sam2", email: "SAM@example.COM"));
    }

    [Fact]
    public async Task An_older_mixed_case_address_is_still_found_and_still_taken()
    {
        await Register();
        var user = await _fx.Db.Users.SingleAsync();
        user.Email = "Sam@Example.com"; // as stored before addresses were lowered
        await _fx.Db.SaveChangesAsync();
        var mail = new Outbox();

        Assert.Null(await Register(username: "sam2", email: "sam@example.com"));
        await Auth(email: mail).ForgotPasswordAsync("SAM@EXAMPLE.COM", "https://api.example/reset");

        Assert.Equal("Sam@Example.com", Assert.Single(mail.ResetsSentTo));
    }

    [Fact]
    public async Task An_email_change_to_another_spelling_of_a_taken_address_is_refused()
    {
        await Register();
        await Register(username: "kim", email: "kim@example.com");
        var kim = await _fx.Db.Users.SingleAsync(u => u.UserName == "kim");

        var answer = await Auth().RequestEmailChangeAsync(kim.Id, "correct-horse", "SAM@Example.com", "https://api.example/confirm");

        Assert.Equal(EmailChangeRequestResult.EmailTaken, answer);
    }

    // ── FF-SEC-017 ──────────────────────────────────────────────────────────

    [Fact]
    public async Task Every_security_event_is_logged_by_name_with_the_account_id_and_nothing_secret()
    {
        var mail = new Outbox();
        var session = (await Register())!;
        var id = (await Stored()).Id;

        await Auth().LoginAsync("sam", "a-wrong-password");
        await Auth().LoginAsync("typed-by-mistake", "a-wrong-password");
        await Auth().ChangePasswordAsync(id, "a-wrong-password", "new-password-1");
        var changed = (await Auth().ChangePasswordAsync(id, "correct-horse", "new-password-1"))!;
        await Auth().RefreshAsync(session.RefreshToken); // revoked by the change: presented again
        await Auth(email: mail).ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        var resetToken = Uri.UnescapeDataString(mail.Links.Single().Split("token=")[1]);
        await Auth().ResetPasswordAsync(resetToken, "new-password-2");
        await Auth(email: mail).RequestEmailChangeAsync(id, "a-wrong-password", "sam@new.example", "https://api.example/confirm");
        await Auth(email: mail).RequestEmailChangeAsync(id, "new-password-2", "sam@new.example", "https://api.example/confirm");
        var confirmToken = Uri.UnescapeDataString(mail.Texts.First(t => t.Contains("token=")).Split("token=")[1].Split('\n')[0]);
        await Auth().ConfirmEmailChangeAsync(confirmToken);
        await Auth().DeleteAccountAsync(id, "a-wrong-password");
        await Auth().DeleteAccountAsync(id, "new-password-2");

        string[] expected =
        [
            $"Warning: auth.login_failed for {id}",
            "Warning: auth.login_failed for an unknown username",
            $"Warning: auth.password_check_failed for {id} (password change)",
            $"Information: auth.password_changed for {id}",
            $"Warning: auth.refresh_reuse for {id}: a spent refresh token was presented; every session ended",
            $"Information: auth.password_reset_requested for {id}",
            $"Information: auth.password_reset for {id}",
            $"Warning: auth.password_check_failed for {id} (email change)",
            $"Information: auth.email_change_requested for {id}",
            $"Information: auth.email_changed for {id}",
            $"Warning: auth.password_check_failed for {id} (account deletion)",
            $"Information: auth.account_deleted for {id}",
        ];
        Assert.Equal(expected, _log.Lines);
        string[] secrets =
        [
            "a-wrong-password", "correct-horse", "new-password-1", "new-password-2", "typed-by-mistake", "sam",
            "example", session.RefreshToken, session.Token, changed.RefreshToken, changed.Token, resetToken, confirmToken,
        ];
        Assert.All(_log.Lines, line => Assert.DoesNotContain(secrets, secret => line.Contains(secret)));
    }

    [Fact]
    public async Task Losing_the_race_for_a_refresh_token_is_logged_as_reuse()
    {
        var session = (await Register())!;
        var id = (await Stored()).Id;
        await using var racing = _fx.NewContext(new InterleavedCommit(
            """UPDATE "RefreshTokens" SET "RevokedAt" = '2026-11-12 00:00:00' WHERE "RevokedAt" IS NULL"""));

        await Auth(racing).RefreshAsync(session.RefreshToken);

        Assert.Equal(
            $"Warning: auth.refresh_reuse for {id}: a refresh token was presented twice at once; every session ended",
            Assert.Single(_log.Lines));
    }

    private sealed class LogLines : Microsoft.Extensions.Logging.ILogger<AuthService>
    {
        public List<string> Lines { get; } = [];

        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;

        public bool IsEnabled(Microsoft.Extensions.Logging.LogLevel logLevel) => true;

        public void Log<TState>(Microsoft.Extensions.Logging.LogLevel logLevel, Microsoft.Extensions.Logging.EventId eventId,
            TState state, Exception? exception, Func<TState, Exception?, string> formatter) =>
            Lines.Add($"{logLevel}: {formatter(state, exception)}");
    }

    private sealed class Outbox : IEmailService
    {
        public List<string> ResetsSentTo { get; } = [];
        public List<string> Links { get; } = [];
        public List<string> Texts { get; } = [];
        public Task SendTextAsync(string toEmail, string subject, string body)
        {
            Texts.Add(body);
            return Task.CompletedTask;
        }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Links.Add(resetLink);
            ResetsSentTo.Add(toEmail);
            return Task.CompletedTask;
        }
    }

    private sealed class NoEmail : IEmailService
    {
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }
}
