using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Issue #199 (docs/email-confirmation-and-app-links.md §2): the reset email points at a
/// verified Android App Link once <c>App:ResetLinkUrl</c> is set, and at the API's own page
/// until then. Either way the address comes from configuration and the token from the fragment.
/// </summary>
public class ResetLinkAddressTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly Links _mail = new();

    public void Dispose() => _fx.Dispose();

    private async Task<string> MailedLink(Dictionary<string, string?> settings, string host = "evil.example")
    {
        var user = _fx.AddUser();
        var auth = new AuthService(new UserRepository(_fx.Db), new ConfigurationBuilder().Build(), _fx.Db, _mail,
            new TrainerLicenceRepository(_fx.Db), new InMemoryChatAttachmentStore(),
            NullLogger<AuthService>.Instance, null!, new NoSubscriptions());
        var context = new DefaultHttpContext();
        context.Request.Scheme = "https";
        context.Request.Host = new HostString(host);
        var controller = new AuthController(auth,
            new ConfigurationBuilder().AddInMemoryCollection(settings).Build(), NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext { HttpContext = context },
        };

        Assert.IsType<OkObjectResult>(await controller.ForgotPassword(new ForgotPasswordRequestDto { Email = user.Email }));
        return Assert.Single(_mail.Sent);
    }

    [Fact]
    public async Task With_the_App_Link_configured_the_email_points_at_it_with_the_token_in_the_fragment()
    {
        var link = await MailedLink(new()
        {
            ["App:PublicBaseUrl"] = "https://api.example",
            ["App:ResetLinkUrl"] = "https://app.forgeform.de/reset/",
        });

        Assert.StartsWith("https://app.forgeform.de/reset#token=", link);
        Assert.DoesNotContain("?", link);
    }

    [Fact]
    public async Task Without_it_the_email_points_at_the_APIs_own_page_as_before()
    {
        var link = await MailedLink(new() { ["App:PublicBaseUrl"] = "https://api.example" });

        Assert.StartsWith("https://api.example/api/Auth/reset-password-redirect#token=", link);
    }

    [Fact]
    public async Task The_link_is_never_built_from_the_Host_header_when_configured()
    {
        var link = await MailedLink(new() { ["App:ResetLinkUrl"] = "https://app.forgeform.de/reset" }, host: "evil.example");

        Assert.DoesNotContain("evil.example", link);
    }

    private sealed class Links : IEmailService
    {
        public List<string> Sent { get; } = [];
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Sent.Add(resetLink);
            return Task.CompletedTask;
        }
    }
}
