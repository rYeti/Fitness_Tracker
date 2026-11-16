using System.Security.Claims;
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
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-005 (docs/security-medium-findings.md): the email address resets the password, so
/// it is a credential. It used to change with nothing but a bearer token, silently.
/// </summary>
public class EmailChangeTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly Outbox _mail = new();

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
        _mail,
        new TrainerLicenceRepository(_fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        null!,
        new NoSubscriptions());

    private async Task<(Guid Id, AuthResponseDto Session)> Register(string name = "sam")
    {
        var session = (await Auth().RegisterAsync(name, $"{name}@example.com", "correct-horse", "Sam", "Reyes",
            new DateTime(1990, 1, 1), ConsentVersions.Health))!;
        return ((await _fx.Db.Users.SingleAsync(u => u.UserName == name)).Id, session);
    }

    private Task<EmailChangeRequestResult> Request(Guid id, string password = "correct-horse", string to = "sam@new.example") =>
        Auth().RequestEmailChangeAsync(id, password, to, "https://api.example/api/Auth/confirm-email");

    private string LinkToken() =>
        Uri.UnescapeDataString(_mail.Sent.Single(m => m.Body.Contains("token=")).Body.Split("token=")[1].Split('\n')[0]);

    private async Task<string> EmailOf(Guid id) =>
        (await _fx.Db.Users.AsNoTracking().SingleAsync(u => u.Id == id)).Email;

    [Fact]
    public async Task A_profile_update_cannot_change_the_address()
    {
        var (id, _) = await Register();

        await Assert.ThrowsAsync<EmailChangeNeedsConfirmationException>(() =>
            Auth().UpdateProfileAsync(id, "Sam", "Reyes", "thief@example.com", new DateTime(1990, 1, 1), null));
        Assert.Equal("sam@example.com", await EmailOf(id));

        // The same address, however a shipped app spells it, is still a normal profile save.
        Assert.NotNull(await Auth().UpdateProfileAsync(id, "Samuel", "Reyes", " SAM@example.com", new DateTime(1990, 1, 1), null));
    }

    [Fact]
    public async Task The_controller_answers_a_changed_address_with_a_code_the_app_can_word()
    {
        var (id, _) = await Register();
        var controller = new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, id.ToString())], "test")),
                },
            },
        };

        var result = await controller.UpdateProfile(new UpdateProfileRequestDto
        {
            FirstName = "Sam", LastName = "Reyes", Email = "thief@example.com", DateOfBirth = new DateTime(1990, 1, 1),
        });

        Assert.Contains("email_change_needs_confirmation", Assert.IsType<BadRequestObjectResult>(result).Value!.ToString());
    }

    [Fact]
    public async Task A_wrong_password_sends_nothing()
    {
        var (id, _) = await Register();

        Assert.Equal(EmailChangeRequestResult.WrongPassword, await Request(id, password: "guess"));
        Assert.Empty(_mail.Sent);
        Assert.Empty(_fx.Db.EmailChangeTokens);
    }

    [Fact]
    public async Task A_request_mails_the_new_address_a_link_and_the_old_one_a_notice_and_changes_nothing_yet()
    {
        var (id, _) = await Register();

        Assert.Equal(EmailChangeRequestResult.Sent, await Request(id));

        Assert.Equal(["sam@new.example", "sam@example.com"], _mail.Sent.Select(m => m.To));
        Assert.Contains("https://api.example/api/Auth/confirm-email?token=", _mail.Sent[0].Body);
        Assert.DoesNotContain("token=", _mail.Sent[1].Body); // the notice carries no way to confirm
        Assert.Contains("sam@new.example", _mail.Sent[1].Body);
        Assert.Equal("sam@example.com", await EmailOf(id));
        Assert.NotEqual(LinkToken(), (await _fx.Db.EmailChangeTokens.SingleAsync()).Token); // stored hashed
    }

    [Fact]
    public async Task Confirming_switches_the_address_once_and_signs_out_every_session()
    {
        var (id, session) = await Register();
        await Request(id);
        var token = LinkToken();

        Assert.Equal(EmailChangeConfirmResult.Changed, await Auth().ConfirmEmailChangeAsync(token));

        Assert.Equal("sam@new.example", await EmailOf(id));
        Assert.Null(await Auth().RefreshAsync(session.RefreshToken));
        Assert.Equal(EmailChangeConfirmResult.Invalid, await Auth().ConfirmEmailChangeAsync(token));
    }

    [Fact]
    public async Task Changing_the_password_cancels_a_change_the_owner_did_not_ask_for()
    {
        var (id, _) = await Register();
        await Request(id);
        var token = LinkToken();

        await Auth().ChangePasswordAsync(id, "correct-horse", "a-new-password");

        Assert.Equal(EmailChangeConfirmResult.Invalid, await Auth().ConfirmEmailChangeAsync(token));
        Assert.Equal("sam@example.com", await EmailOf(id));
    }

    [Fact]
    public async Task An_address_another_account_took_meanwhile_is_not_taken_over()
    {
        var (id, _) = await Register();
        await Request(id);
        var token = LinkToken();
        await Register("sam2");
        var other = await _fx.Db.Users.SingleAsync(u => u.UserName == "sam2");
        other.Email = "sam@new.example";
        await _fx.Db.SaveChangesAsync();

        Assert.Equal(EmailChangeConfirmResult.EmailTaken, await Auth().ConfirmEmailChangeAsync(token));
        Assert.Equal("sam@example.com", await EmailOf(id));
    }

    [Fact]
    public async Task A_taken_address_is_refused_up_front()
    {
        var (id, _) = await Register();
        await Register("alex");

        Assert.Equal(EmailChangeRequestResult.EmailTaken, await Request(id, to: "alex@example.com"));
    }

    [Fact]
    public async Task An_expired_link_changes_nothing()
    {
        var (id, _) = await Register();
        await Request(id);
        var token = LinkToken();
        (await _fx.Db.EmailChangeTokens.SingleAsync()).ExpiresAt = DateTime.UtcNow.AddMinutes(-1);
        await _fx.Db.SaveChangesAsync();

        Assert.Equal(EmailChangeConfirmResult.Invalid, await Auth().ConfirmEmailChangeAsync(token));
        Assert.Equal("sam@example.com", await EmailOf(id));
    }

    [Fact]
    public async Task A_link_that_could_not_be_mailed_is_not_left_behind()
    {
        var (id, _) = await Register();
        _mail.Failing.Add("sam@new.example");

        Assert.Equal(EmailChangeRequestResult.NotSent, await Request(id));
        Assert.Empty(_fx.Db.EmailChangeTokens);
    }

    [Fact]
    public async Task Opening_the_link_shows_a_button_and_changes_nothing()
    {
        // Mail scanners open links; only the button's POST applies the change.
        var (id, _) = await Register();
        await Request(id);
        var controller = new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext() },
        };

        var page = Assert.IsType<ContentResult>(controller.ConfirmEmailPage(LinkToken()));

        Assert.Contains("<form method=\"post\"", page.Content);
        Assert.Equal("sam@example.com", await EmailOf(id));
    }

    private sealed class Outbox : IEmailService
    {
        public List<(string To, string Subject, string Body)> Sent { get; } = [];
        public HashSet<string> Failing { get; } = [];

        public Task SendTextAsync(string toEmail, string subject, string body)
        {
            if (Failing.Contains(toEmail)) throw new InvalidOperationException("mail is down");
            Sent.Add((toEmail, subject, body));
            return Task.CompletedTask;
        }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }
}
