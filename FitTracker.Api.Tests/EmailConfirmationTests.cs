using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Migrations;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.EntityFrameworkCore.Migrations.Operations;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Issue #200 (docs/email-confirmation-and-app-links.md §1): registration never checked that
/// the address reaches the person, and the address is what password resets go to. The rule is
/// gentle (nothing is refused while unconfirmed), so what the server owns is the proof: only a
/// POST with a token mailed to the address, or a confirmed email change, marks it confirmed.
/// </summary>
public class EmailConfirmationTests : IDisposable
{
    private const string VerifyUrl = "https://api.example/api/Auth/verify-email";
    private readonly DbFixture _fx = new();
    private readonly Outbox _mail = new();

    public void Dispose() => _fx.Dispose();

    private AuthService Auth(FitTracker.Api.Data.AppDbContext? db = null) => new(
        new UserRepository(db ?? _fx.Db),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        }).Build(),
        db ?? _fx.Db,
        _mail,
        new TrainerLicenceRepository(db ?? _fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        null!,
        new NoSubscriptions());

    private async Task<Guid> Register(string name = "sam", AccountType type = AccountType.Trainee)
    {
        Assert.NotNull(await Auth().RegisterAsync(name, $"{name}@example.com", "correct-horse", "Sam", "Reyes",
            new DateTime(1990, 1, 1), ConsentVersions.Health, type, VerifyUrl));
        return (await _fx.Db.Users.SingleAsync(u => u.UserName == name)).Id;
    }

    private string LinkToken(int index = 0) =>
        Uri.UnescapeDataString(_mail.Sent.Where(m => m.Body.Contains("verify-email?token=")).ElementAt(index)
            .Body.Split("token=")[1].Split('\n')[0]);

    private async Task<DateTime?> ConfirmedAt(Guid id) =>
        (await _fx.Db.Users.AsNoTracking().SingleAsync(u => u.Id == id)).EmailConfirmedAt;

    private AuthController Controller(Guid? caller = null, string? publicBaseUrl = "https://api.example") => new(
        Auth(),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["App:PublicBaseUrl"] = publicBaseUrl,
        }).Build(),
        NullLogger<AuthController>.Instance)
    {
        ControllerContext = new ControllerContext
        {
            HttpContext = new DefaultHttpContext
            {
                User = caller == null
                    ? new ClaimsPrincipal()
                    : new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, caller.ToString()!)], "test")),
            },
        },
    };

    [Theory]
    [InlineData(AccountType.Trainee)]
    [InlineData(AccountType.Trainer)]
    public async Task Registration_mails_a_link_stored_only_as_a_hash_and_leaves_the_address_unconfirmed(AccountType type)
    {
        var id = await Register(type: type);

        var mail = Assert.Single(_mail.Sent);
        Assert.Equal("sam@example.com", mail.To);
        Assert.Contains($"{VerifyUrl}?token=", mail.Body);
        Assert.Contains("Bestätige", mail.Subject); // both languages, like the email-change mails
        var row = await _fx.Db.EmailConfirmationTokens.SingleAsync();
        Assert.NotEqual(LinkToken(), row.Token);
        Assert.True(row.ExpiresAt > DateTime.UtcNow.AddDays(6));
        Assert.Null(await ConfirmedAt(id));
    }

    [Fact]
    public async Task A_mail_that_fails_still_makes_the_account_and_leaves_no_link_behind()
    {
        _mail.Failing.Add("sam@example.com");

        var id = await Register();

        Assert.NotNull(await _fx.Db.Users.FindAsync(id));
        Assert.Empty(_fx.Db.EmailConfirmationTokens);
    }

    [Fact]
    public async Task Confirming_forgets_the_users_other_links()
    {
        var id = await Register();
        Assert.Equal(EmailConfirmationResendResult.Sent, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));

        Assert.True(await Auth().ConfirmEmailAsync(LinkToken(1)));

        // Only the link that was used is left, and the other one confirms nothing.
        Assert.Single(_fx.Db.EmailConfirmationTokens.AsNoTracking());
        Assert.False(await Auth().ConfirmEmailAsync(LinkToken(0)));
    }

    [Fact]
    public async Task Opening_the_link_shows_a_button_and_confirms_nothing()
    {
        // Mail scanners open links; only the page's POST applies anything.
        var id = await Register();

        var page = Assert.IsType<ContentResult>(Controller().VerifyEmailPage(LinkToken()));

        Assert.Contains("<form method=\"post\" action=\"verify-email\"", page.Content);
        Assert.Null(await ConfirmedAt(id));
    }

    [Fact]
    public async Task The_pages_button_confirms_the_address_once()
    {
        var id = await Register();
        var token = LinkToken();

        var page = Assert.IsType<ContentResult>(await Controller().VerifyEmail(token));

        Assert.Equal(StatusCodes.Status200OK, page.StatusCode);
        Assert.NotNull(await ConfirmedAt(id));
        Assert.Equal(StatusCodes.Status400BadRequest,
            Assert.IsType<ContentResult>(await Controller().VerifyEmail(token)).StatusCode);
    }

    [Fact]
    public async Task An_expired_or_unknown_link_confirms_nothing()
    {
        var id = await Register();
        var token = LinkToken();
        (await _fx.Db.EmailConfirmationTokens.SingleAsync()).ExpiresAt = DateTime.UtcNow.AddMinutes(-1);
        await _fx.Db.SaveChangesAsync();

        Assert.False(await Auth().ConfirmEmailAsync(token));
        Assert.False(await Auth().ConfirmEmailAsync("not-a-token"));
        Assert.False(await Auth().ConfirmEmailAsync(""));
        Assert.Null(await ConfirmedAt(id));
    }

    [Fact]
    public async Task A_resend_mails_a_new_link_and_every_live_link_works()
    {
        var id = await Register();

        Assert.Equal(EmailConfirmationResendResult.Sent, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));

        Assert.Equal(2, _mail.Sent.Count);
        Assert.True(await Auth().ConfirmEmailAsync(LinkToken(0)));
        Assert.NotNull(await ConfirmedAt(id));
        Assert.Equal(EmailConfirmationResendResult.AlreadyConfirmed, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));
        Assert.Equal(2, _mail.Sent.Count);
    }

    [Fact]
    public async Task Resends_stop_at_the_days_budget_the_registration_included()
    {
        var id = await Register();
        for (var i = 1; i < AuthService.ConfirmationLinksPerDay; i++)
            Assert.Equal(EmailConfirmationResendResult.Sent, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));

        Assert.Equal(EmailConfirmationResendResult.TooMany, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));
        Assert.Equal(AuthService.ConfirmationLinksPerDay, _mail.Sent.Count);

        // A day later the budget is back.
        foreach (var row in _fx.Db.EmailConfirmationTokens) row.CreatedAt = DateTime.UtcNow.AddDays(-1).AddMinutes(-1);
        await _fx.Db.SaveChangesAsync();
        Assert.Equal(EmailConfirmationResendResult.Sent, await Auth().ResendEmailConfirmationAsync(id, VerifyUrl));
    }

    [Fact]
    public async Task A_confirmed_email_change_confirms_the_new_address()
    {
        var id = await Register();
        await Auth().RequestEmailChangeAsync(id, "correct-horse", "sam@new.example", "https://api.example/api/Auth/confirm-email");
        var token = Uri.UnescapeDataString(_mail.Sent.Single(m => m.Body.Contains("confirm-email?token="))
            .Body.Split("token=")[1].Split('\n')[0]);

        Assert.Equal(EmailChangeConfirmResult.Changed, await Auth().ConfirmEmailChangeAsync(token));

        Assert.NotNull(await ConfirmedAt(id));
        // A link mailed to the old address can never confirm the new one.
        Assert.Empty(_fx.Db.EmailConfirmationTokens.AsNoTracking());
        Assert.False(await Auth().ConfirmEmailAsync(LinkToken()));
    }

    [Fact]
    public async Task The_status_answer_says_whether_the_address_is_unconfirmed()
    {
        var id = await Register();
        var controller = StatusController(id);

        Assert.True((await Status(controller)).EmailUnconfirmed);

        Assert.True(await Auth().ConfirmEmailAsync(LinkToken()));
        Assert.False((await Status(controller)).EmailUnconfirmed);
    }

    [Fact]
    public async Task An_unconfirmed_account_still_signs_in_and_still_gets_a_reset_link()
    {
        // The gentle rule: nothing is refused while the address is unconfirmed.
        await Register();

        Assert.NotNull(await Auth().LoginAsync("sam", "correct-horse"));
        Assert.True(await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/api/Auth/reset-password-redirect"));
        Assert.Single(_mail.ResetLinks);
    }

    private TrainerClientController StatusController(Guid callerId) => new(
        new TrainerClientService(
            new TrainerClientRepository(_fx.Db), new TrainerLicenceRepository(_fx.Db),
            new TrainerNutrientPinRepository(_fx.Db), new UserNutrientPinRepository(_fx.Db),
            new RevenueCatSubscriptionRepository(_fx.Db)),
        new UserRepository(_fx.Db),
        liveUpdates: null!,
        configuration: null!)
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
        (TrainerClientStatusDto)Assert.IsType<OkObjectResult>(await c.GetStatus()).Value!;

    private sealed class Outbox : IEmailService
    {
        public List<(string To, string Subject, string Body)> Sent { get; } = [];
        public List<string> ResetLinks { get; } = [];
        public HashSet<string> Failing { get; } = [];

        public Task SendTextAsync(string toEmail, string subject, string body)
        {
            if (Failing.Contains(toEmail)) throw new InvalidOperationException("mail is down");
            Sent.Add((toEmail, subject, body));
            return Task.CompletedTask;
        }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            ResetLinks.Add(resetLink);
            return Task.CompletedTask;
        }
    }
}

/// <summary>Fails any save that adds an address-confirmation link.</summary>
internal sealed class FailTokenSaves : SaveChangesInterceptor
{
    public override ValueTask<InterceptionResult<int>> SavingChangesAsync(
        DbContextEventData eventData, InterceptionResult<int> result, CancellationToken cancellationToken = default)
    {
        if (eventData.Context!.ChangeTracker.Entries<EmailConfirmationToken>().Any(e => e.State == EntityState.Added))
            throw new DbUpdateException("simulated failure");
        return base.SavingChangesAsync(eventData, result, cancellationToken);
    }
}
