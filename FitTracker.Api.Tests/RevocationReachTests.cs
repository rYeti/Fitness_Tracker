using System.IdentityModel.Tokens.Jwt;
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
/// What "end every session" has to reach besides refresh tokens: the push tokens and the chat
/// device keys registered under the account. Either one left behind keeps delivering the
/// account's messages to whoever registered it, with no session at all.
/// See docs/security-revocation-reach.md.
/// </summary>
public class RevocationReachTests : IDisposable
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

    private async Task<(AuthResponseDto Session, Guid Id)> Register(string name)
    {
        var session = (await Auth().RegisterAsync(
            name, $"{name}@example.com", "correct-horse", "Sam", "Reyes",
            new DateTime(1990, 1, 1), ConsentVersions.Health))!;
        var id = (await _fx.Db.Users.SingleAsync(u => u.UserName == name)).Id;
        return (session, id);
    }

    /// <summary>What an intruder signed in as the victim leaves behind: their phone's push
    /// token and their install's chat key, beside the owner's own.</summary>
    private async Task Plant(Guid userId, string tag)
    {
        await new DeviceTokenRepository(_fx.Db).UpsertAsync(userId, $"{tag}-push", DevicePlatform.Android);
        await new UserChatKeyRepository(_fx.Db).UpsertAsync(userId, $"{tag}-device", "{\"kty\":\"EC\"}");
    }

    private async Task AssertNothingLeftFor(Guid userId)
    {
        Assert.Empty(await new DeviceTokenRepository(_fx.Db).GetForUserAsync(userId));
        Assert.Empty(await new UserChatKeyRepository(_fx.Db).GetAllAsync(userId));
    }

    private async Task AssertUntouched(Guid userId, string tag)
    {
        Assert.Equal($"{tag}-push", Assert.Single(await new DeviceTokenRepository(_fx.Db).GetForUserAsync(userId)).Token);
        Assert.Equal($"{tag}-device", Assert.Single(await new UserChatKeyRepository(_fx.Db).GetAllAsync(userId)).DeviceId);
    }

    [Fact]
    public async Task A_password_change_removes_every_push_token_and_chat_key_of_that_account_only()
    {
        var (_, victim) = await Register("sam");
        var (_, bystander) = await Register("dana");
        await Plant(victim, "intruder");
        await Plant(bystander, "dana");

        Assert.NotNull(await Auth().ChangePasswordAsync(victim, "correct-horse", "a-new-password"));

        await AssertNothingLeftFor(victim);
        await AssertUntouched(bystander, "dana");
    }

    [Fact]
    public async Task A_wrong_current_password_removes_nothing()
    {
        var (_, victim) = await Register("sam");
        await Plant(victim, "phone");

        Assert.Null(await Auth().ChangePasswordAsync(victim, "wrong", "a-new-password"));

        await AssertUntouched(victim, "phone");
    }

    [Fact]
    public async Task A_reset_removes_every_push_token_and_chat_key()
    {
        var (_, victim) = await Register("sam");
        await Plant(victim, "intruder");

        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        var raw = Uri.UnescapeDataString(_email.Link!.Split("token=")[1]);
        Assert.True(await Auth().ResetPasswordAsync(raw, "a-new-password"));

        await AssertNothingLeftFor(victim);
    }

    [Fact]
    public async Task Refresh_token_reuse_removes_every_push_token_and_chat_key()
    {
        var (session, victim) = await Register("sam");
        Assert.NotNull(await Auth().RefreshAsync(session.RefreshToken));
        await Plant(victim, "intruder");

        // The rotated-out token again: read as theft, and the whole account is signed out.
        Assert.Null(await Auth().RefreshAsync(session.RefreshToken));

        await AssertNothingLeftFor(victim);
    }

    [Fact]
    public async Task After_a_reset_a_chat_message_is_pushed_to_no_device()
    {
        var (_, victim) = await Register("sam");
        await Plant(victim, "intruder");
        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        Assert.True(await Auth().ResetPasswordAsync(Uri.UnescapeDataString(_email.Link!.Split("token=")[1]), "a-new-password"));

        var sender = new RecordingPushSender();
        await new PushNotificationService(new DeviceTokenRepository(_fx.Db), sender, NullLogger<PushNotificationService>.Instance)
            .SendChatMessageAsync(victim, "Dana Ruiz", Guid.NewGuid(), new EncryptedChatBody("ct", "iv", 2), Guid.NewGuid());

        Assert.Empty(sender.Sent);
    }

    // ── Registering a device needs a live session ────────────────────────────

    private static Guid? SessionOf(string accessToken) =>
        Guid.TryParse(new JwtSecurityTokenHandler().ReadJwtToken(accessToken).Payload["sid"] as string, out var id) ? id : null;

    private DeviceTokenController Devices(Guid userId, Guid? sessionId)
    {
        var claims = new List<Claim> { new(ClaimTypes.NameIdentifier, userId.ToString()) };
        if (sessionId != null) claims.Add(new Claim(ClaimTypes.Sid, sessionId.ToString()!));
        return new DeviceTokenController(new DeviceTokenRepository(_fx.Db), Auth())
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(new ClaimsIdentity(claims, "Test")) },
            },
        };
    }

    private static readonly DeviceTokenController.RegisterDeviceTokenRequest Phone = new("intruder-push", DevicePlatform.Android);

    [Fact]
    public async Task An_access_token_that_outlived_a_reset_cannot_register_a_device_again()
    {
        var (stolen, victim) = await Register("sam");
        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        Assert.True(await Auth().ResetPasswordAsync(Uri.UnescapeDataString(_email.Link!.Split("token=")[1]), "a-new-password"));

        // A challenge, not a bare 401: the app reads WWW-Authenticate: Bearer as "this session
        // is over", and a foreground app refreshes first, so a live one simply retries.
        Assert.IsType<ChallengeResult>(await Devices(victim, SessionOf(stolen.Token)).Register(Phone));
        Assert.IsType<ChallengeResult>(await Devices(victim, null).Register(Phone));
        Assert.Empty(await new DeviceTokenRepository(_fx.Db).GetForUserAsync(victim));
    }

    [Fact]
    public async Task A_live_session_registers_its_device()
    {
        var (session, user) = await Register("sam");

        Assert.IsType<NoContentResult>(await Devices(user, SessionOf(session.Token)).Register(Phone));
        Assert.Single(await new DeviceTokenRepository(_fx.Db).GetForUserAsync(user));
    }

    private sealed class RecordingPushSender : IPushSender
    {
        public List<(IReadOnlyList<string> tokens, PushMessage message)> Sent { get; } = [];
        public bool IsConfigured => true;

        public Task<PushSendResult> SendAsync(IReadOnlyList<string> tokens, PushMessage message, CancellationToken cancellationToken = default)
        {
            Sent.Add((tokens, message));
            return Task.FromResult(new PushSendResult([]));
        }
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
