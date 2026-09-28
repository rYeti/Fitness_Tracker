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
/// The limits keyed on an account, which the per-address limits can't provide: a caller spread
/// across many addresses gets a fresh per-address budget from each. Run through the real
/// <see cref="AuthController"/> and <see cref="AuthService"/> on a real database, because what
/// matters is what the endpoint answers, and that a blocked attempt never reaches the password
/// check.
/// </summary>
public class AccountThrottleTests : IDisposable
{
    private const string Password = "correct-horse-battery";

    private readonly DbFixture _fx = new();
    private readonly MutableClock _clock = new();
    private readonly RecordingEmail _email = new();

    public void Dispose() => _fx.Dispose();

    private AuthController Controller(Guid? signedInAs = null)
    {
        var configuration = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        }).Build();
        var auth = new AuthService(
            new UserRepository(_fx.Db), configuration, _fx.Db, _email,
            new TrainerLicenceRepository(_fx.Db), NullLogger<AuthService>.Instance);

        var http = new DefaultHttpContext();
        if (signedInAs != null)
        {
            http.User = new ClaimsPrincipal(new ClaimsIdentity(
                [new Claim(ClaimTypes.NameIdentifier, signedInAs.Value.ToString())], authenticationType: "Test"));
        }
        return new AuthController(auth, configuration, new AccountThrottle(_fx.Db, _clock))
        {
            ControllerContext = new ControllerContext { HttpContext = http },
        };
    }

    private User UserWithPassword(string? username = null)
    {
        var user = _fx.AddUser();
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(Password, workFactor: 4);
        if (username != null) user.UserName = username;
        _fx.Db.SaveChanges();
        return user;
    }

    private static Task<IActionResult> Login(AuthController c, string username, string password) =>
        c.Login(new LoginRequestDto { Username = username, Password = password });

    private static void AssertTooManyRequests(IActionResult result, AuthController controller)
    {
        Assert.Equal(429, Assert.IsType<ObjectResult>(result).StatusCode);
        Assert.True(int.Parse(controller.Response.Headers.RetryAfter.ToString()) >= 1);
    }

    // ── Login ───────────────────────────────────────────────────────────────

    [Fact]
    public async Task Ten_wrong_passwords_block_the_account_even_for_the_right_one()
    {
        var user = UserWithPassword("alice");
        var controller = Controller();

        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++)
            Assert.IsType<UnauthorizedObjectResult>(await Login(controller, "alice", "wrong-" + i));

        // The attacker's eleventh guess is refused without being checked, and so is the owner's
        // right password: the account is what is limited, wherever the request came from.
        AssertTooManyRequests(await Login(controller, "alice", "wrong-again"), controller);
        AssertTooManyRequests(await Login(controller, "alice", Password), controller);
        Assert.NotNull(user);
    }

    [Fact]
    public async Task Another_account_is_not_affected()
    {
        UserWithPassword("alice");
        UserWithPassword("bob");
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++) await Login(controller, "alice", "wrong");

        Assert.IsType<OkObjectResult>(await Login(controller, "bob", Password));
    }

    [Fact]
    public async Task Case_and_surrounding_spaces_do_not_make_a_new_account()
    {
        UserWithPassword("alice");
        var controller = Controller();
        var spellings = new[] { "alice", "Alice", "ALICE", " alice ", "aLiCe" };
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++)
            await Login(controller, spellings[i % spellings.Length], "wrong");

        AssertTooManyRequests(await Login(controller, "  Alice", Password), controller);
    }

    [Fact]
    public async Task A_name_nobody_has_is_limited_the_same_way()
    {
        // Otherwise a 401 that turns into a 429 only for real accounts would list them.
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++)
            Assert.IsType<UnauthorizedObjectResult>(await Login(controller, "nobody-here", "wrong"));

        AssertTooManyRequests(await Login(controller, "nobody-here", "wrong"), controller);
    }

    [Fact]
    public async Task A_successful_login_is_not_counted()
    {
        UserWithPassword("alice");
        var controller = Controller();

        for (var i = 0; i < 3; i++) Assert.IsType<OkObjectResult>(await Login(controller, "alice", Password));

        Assert.Equal(0, await _fx.Db.AuthThrottleEvents.CountAsync());
    }

    [Fact]
    public async Task Nine_failures_and_then_the_right_password_still_signs_in()
    {
        UserWithPassword("alice");
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.LoginFailureLimit - 1; i++) await Login(controller, "alice", "wrong");

        Assert.IsType<OkObjectResult>(await Login(controller, "alice", Password));
    }

    [Fact]
    public async Task The_block_lifts_when_the_window_passes()
    {
        UserWithPassword("alice");
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++) await Login(controller, "alice", "wrong");
        AssertTooManyRequests(await Login(controller, "alice", Password), controller);

        _clock.Advance(AccountThrottle.LoginWindow + TimeSpan.FromSeconds(1));

        Assert.IsType<OkObjectResult>(await Login(controller, "alice", Password));
    }

    [Fact]
    public async Task The_wait_it_reports_is_until_the_oldest_failure_ages_out()
    {
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++)
        {
            await Login(controller, "alice", "wrong");
            _clock.Advance(TimeSpan.FromMinutes(1));
        }
        // Ten failures over ten minutes: the first is now ten minutes old, so five remain.
        var seconds = 0;
        var blocked = await Login(controller, "alice", "wrong");
        AssertTooManyRequests(blocked, controller);
        seconds = int.Parse(controller.Response.Headers.RetryAfter.ToString());

        Assert.InRange(seconds, 5 * 60 - 1, 5 * 60 + 1);
    }

    [Fact]
    public async Task The_typed_name_is_never_stored()
    {
        // People type their password into the username box, and a failed login is when.
        var controller = Controller();
        await Login(controller, "hunter2-my-password", "wrong");

        var row = await _fx.Db.AuthThrottleEvents.SingleAsync();
        Assert.DoesNotContain("hunter2", row.Key);
        Assert.Equal(64, row.Key.Length);
    }

    // ── Forgot password ─────────────────────────────────────────────────────

    [Fact]
    public async Task A_fourth_reset_request_in_the_hour_is_refused_and_sends_no_email()
    {
        var user = UserWithPassword();
        var controller = Controller();
        var request = new ForgotPasswordRequestDto { Email = user.Email };

        for (var i = 0; i < AccountThrottle.PasswordResetLimit; i++)
            Assert.IsType<OkObjectResult>(await controller.ForgotPassword(request));
        Assert.Equal(AccountThrottle.PasswordResetLimit, _email.Sent);

        AssertTooManyRequests(await controller.ForgotPassword(request), controller);
        Assert.Equal(AccountThrottle.PasswordResetLimit, _email.Sent);
    }

    [Fact]
    public async Task An_address_with_no_account_is_counted_too_so_the_answer_gives_nothing_away()
    {
        var controller = Controller();
        var request = new ForgotPasswordRequestDto { Email = "Nobody@Example.com" };

        for (var i = 0; i < AccountThrottle.PasswordResetLimit; i++)
            Assert.IsType<OkObjectResult>(await controller.ForgotPassword(request));

        AssertTooManyRequests(
            await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = " nobody@example.com" }), controller);
    }

    [Fact]
    public async Task Reset_requests_for_another_address_are_not_affected_and_the_hour_lifts_it()
    {
        var controller = Controller();
        for (var i = 0; i < AccountThrottle.PasswordResetLimit; i++)
            await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = "a@example.com" });

        Assert.IsType<OkObjectResult>(await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = "b@example.com" }));
        AssertTooManyRequests(await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = "a@example.com" }), controller);

        _clock.Advance(AccountThrottle.PasswordResetWindow + TimeSpan.FromSeconds(1));
        Assert.IsType<OkObjectResult>(await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = "a@example.com" }));
    }

    // ── Signed-in endpoints that check the password ─────────────────────────

    [Fact]
    public async Task Change_password_and_delete_account_share_one_budget_of_wrong_passwords()
    {
        var user = UserWithPassword();
        var controller = Controller(user.Id);
        var change = new ChangePasswordRequestDto { CurrentPassword = "wrong", NewPassword = "a-new-password" };
        var delete = new DeleteAccountRequestDto { Password = "wrong" };

        for (var i = 0; i < 3; i++) Assert.IsType<BadRequestObjectResult>(await controller.ChangePassword(change));
        for (var i = 0; i < AccountThrottle.PasswordCheckFailureLimit - 3; i++)
            Assert.IsType<BadRequestObjectResult>(await controller.DeleteAccount(delete));

        AssertTooManyRequests(await controller.ChangePassword(change), controller);
        AssertTooManyRequests(await controller.DeleteAccount(delete), controller);
    }

    [Fact]
    public async Task A_blocked_delete_account_does_not_check_the_password_so_the_right_one_deletes_nothing()
    {
        // Someone with a stolen token who guesses right on the sixth try must not be let in.
        var user = UserWithPassword();
        var controller = Controller(user.Id);
        for (var i = 0; i < AccountThrottle.PasswordCheckFailureLimit; i++)
            await controller.DeleteAccount(new DeleteAccountRequestDto { Password = "wrong" });

        AssertTooManyRequests(await controller.DeleteAccount(new DeleteAccountRequestDto { Password = Password }), controller);

        Assert.True(await _fx.Db.Users.AnyAsync(u => u.Id == user.Id));
    }

    [Fact]
    public async Task Another_user_is_not_affected_by_wrong_passwords_on_this_one()
    {
        var victim = UserWithPassword();
        var other = UserWithPassword();
        var attacker = Controller(victim.Id);
        for (var i = 0; i < AccountThrottle.PasswordCheckFailureLimit; i++)
            await attacker.ChangePassword(new ChangePasswordRequestDto { CurrentPassword = "wrong", NewPassword = "a-new-password" });

        var result = await Controller(other.Id).ChangePassword(
            new ChangePasswordRequestDto { CurrentPassword = Password, NewPassword = "a-new-password" });

        Assert.IsType<NoContentResult>(result);
    }

    [Fact]
    public async Task A_wrong_password_on_login_does_not_spend_the_signed_in_budget()
    {
        var user = UserWithPassword("alice");
        var controller = Controller(user.Id);
        for (var i = 0; i < AccountThrottle.LoginFailureLimit; i++) await Login(controller, "alice", "wrong");

        var result = await controller.ChangePassword(
            new ChangePasswordRequestDto { CurrentPassword = Password, NewPassword = "a-new-password" });

        Assert.IsType<NoContentResult>(result);
    }

    // ── The sweeper ─────────────────────────────────────────────────────────

    [Fact]
    public async Task Pruning_deletes_attempts_older_than_every_window_and_keeps_the_rest()
    {
        var controller = Controller();
        await Login(controller, "old-attempt", "wrong");
        _clock.Advance(AccountThrottle.LongestWindow + TimeSpan.FromMinutes(1));
        await Login(controller, "fresh-attempt", "wrong");

        var pruned = await new AccountThrottle(_fx.Db, _clock).PruneAsync();

        Assert.Equal(1, pruned);
        Assert.Equal(AccountThrottle.KeyFor("fresh-attempt"), (await _fx.Db.AuthThrottleEvents.SingleAsync()).Key);
    }

    private sealed class MutableClock : TimeProvider
    {
        private DateTimeOffset _now = new(2026, 9, 28, 12, 0, 0, TimeSpan.Zero);
        public override DateTimeOffset GetUtcNow() => _now;
        public void Advance(TimeSpan by) => _now += by;
    }

    private sealed class RecordingEmail : IEmailService
    {
        public int Sent { get; private set; }

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Sent++;
            return Task.CompletedTask;
        }
    }
}
