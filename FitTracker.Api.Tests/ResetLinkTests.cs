using FitTracker.Api.Controllers;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-003 (docs/security-medium-findings.md): the reset link used to redirect to
/// <c>forgeform://</c>, which any installed app can claim, with the live token in the URL.
/// The page now names ForgeForm's package on Android and never holds the token itself.
/// </summary>
public class ResetLinkTests
{
    private static string Page(string userAgent, string? webApp = "https://app.forgeform.de", string query = "")
    {
        var context = new DefaultHttpContext();
        context.Request.Headers.UserAgent = userAgent;
        context.Request.QueryString = new QueryString(query);
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Cors:AllowedOrigins:0"] = webApp,
        }).Build();
        var controller = new AuthController(null!, config, NullLogger<AuthController>.Instance)
        {
            ControllerContext = new ControllerContext { HttpContext = context },
        };
        return Assert.IsType<ContentResult>(controller.ResetPasswordRedirect()).Content!;
    }

    [Fact]
    public void On_Android_the_link_names_ForgeForms_package_and_falls_back_to_the_web_app()
    {
        var html = Page("Mozilla/5.0 (Linux; Android 14)");

        Assert.Contains("#Intent;scheme=forgeform;package=com.forgeform.app;", html);
        Assert.Contains("'S.browser_fallback_url=' + encodeURIComponent(web)", html);
        Assert.Contains("links[\"android\"]", html);
    }

    [Fact]
    public void Off_Android_the_link_opens_the_web_apps_reset_screen_never_the_open_scheme()
    {
        var html = Page("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)");

        Assert.Contains("links[\"web\"]", html);
        Assert.Contains("var webApp = \"https://app.forgeform.de\";", html);
        Assert.Contains("Open ForgeForm in your browser", html);
    }

    [Fact]
    public void The_token_is_never_written_into_the_page()
    {
        // A link mailed before the change carries ?token=; the script reads it, the server doesn't.
        var html = Page("Mozilla/5.0 (Linux; Android 14)", query: "?token=c2VjcmV0K3Rva2Vu");

        Assert.DoesNotContain("c2VjcmV0K3Rva2Vu", html);
        Assert.Contains("history.replaceState", html);
    }

    [Fact]
    public void Without_a_web_app_configured_only_development_falls_back_to_the_scheme()
    {
        Assert.Contains("links[\"scheme\"]", Page("Mozilla/5.0 (Macintosh)", webApp: null));
    }
}
