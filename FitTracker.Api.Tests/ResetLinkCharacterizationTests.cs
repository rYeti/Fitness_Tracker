using FitTracker.Api.Controllers;
using FitTracker.Api.Models;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// CHARACTERIZATION, not a guarantee: pins how the password-reset link behaves today, so
/// whichever fix docs/security-reset-link.md settles on has to change these assertions on
/// purpose. Today the emailed link redirects to the unverified <c>forgeform://</c> scheme
/// with the raw token in it, and that token alone (no install binding, no verifier)
/// resets the password. Any app that also registers <c>forgeform</c> could receive it.
/// </summary>
public class ResetLinkCharacterizationTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly CapturingEmail _email = new();

    public void Dispose() => _fx.Dispose();

    [Fact]
    public async Task Current_behaviour_the_redirect_hands_the_raw_token_to_the_custom_scheme_and_the_token_alone_resets()
    {
        await Auth().RegisterAsync("sam", "sam@example.com", "correct-horse", "Sam", "Reyes",
            new DateTime(1990, 1, 1), ConsentVersions.Health);
        var controller = Controller();

        await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = "sam@example.com" });
        Assert.StartsWith("https://api.example/api/Auth/reset-password-redirect?token=", _email.Link);
        var raw = Uri.UnescapeDataString(_email.Link!.Split("token=")[1]);

        // The redirect is a plain 302 to a scheme any installed app may declare.
        var redirect = Assert.IsType<RedirectResult>(controller.ResetPasswordRedirect(raw));
        var deepLink = new Uri(redirect.Url);
        Assert.Equal("forgeform", deepLink.Scheme);
        Assert.Equal($"token={Uri.EscapeDataString(raw)}", deepLink.Query.TrimStart('?'));

        // Whoever received it needs nothing else: the request carries no verifier.
        Assert.Equal(new[] { "NewPassword", "Token" },
            typeof(ResetPasswordRequestDto).GetProperties().Select(p => p.Name).OrderBy(n => n));
        var reset = await controller.ResetPassword(new ResetPasswordRequestDto
        {
            Token = raw,
            NewPassword = "chosen-by-whoever-got-the-link",
        });
        Assert.IsType<OkObjectResult>(reset);
        Assert.NotNull(await Auth().LoginAsync("sam", "chosen-by-whoever-got-the-link"));
    }

    private AuthController Controller() => new(
        Auth(),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["App:PublicBaseUrl"] = "https://api.example",
        }).Build(),
        NullLogger<AuthController>.Instance);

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
