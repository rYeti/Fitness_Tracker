using FitTracker.Api.Controllers;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>The page behind a trainer's invite link.</summary>
public class InviteLinkTests
{
    [Fact]
    public void On_Android_the_button_opens_the_app_or_falls_back_to_the_store()
    {
        var html = Page("a3f2b891c7e4", userAgent: "Mozilla/5.0 (Linux; Android 14)");

        Assert.Contains("intent://join-trainer?code=A3F2B891C7E4#Intent;scheme=forgeform;package=com.forgeform.app;", html);
        Assert.Contains("S.browser_fallback_url=https%3A%2F%2Fplay.google.com%2Fstore%2Fapps%2Fdetails%3Fid%3Dcom.forgeform.app;end", html);
    }

    [Fact]
    public void On_Android_the_web_app_changes_nothing()
    {
        var html = Page("A3F2B891C7E4", userAgent: "Mozilla/5.0 (Linux; Android 14)", webApp: "https://app.forgeform.de");

        Assert.Contains("href=\"intent://join-trainer?code=A3F2B891C7E4#Intent;", html);
        Assert.DoesNotContain("?invite=", html);
    }

    [Fact]
    public void On_an_iPhone_the_button_opens_the_web_app_with_the_code_and_no_store_is_offered()
    {
        // No App Store app exists: the web app is where an iPhone joins.
        var html = Page("a3f2b891c7e4", userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)",
            webApp: "https://app.forgeform.de/");

        Assert.Contains("href=\"https://app.forgeform.de/?invite=A3F2B891C7E4\"", html);
        Assert.Contains("Open ForgeForm in your browser", html);
        Assert.DoesNotContain("play.google.com", html);
        Assert.Contains("<code>A3F2B891C7E4</code>", html);
    }

    [Fact]
    public void Elsewhere_the_button_is_the_app_link_and_the_code_is_shown_to_type()
    {
        var html = Page("A3F2B891C7E4", userAgent: "Mozilla/5.0 (iPhone)", language: "de-DE,de;q=0.9");

        Assert.Contains("href=\"forgeform://join-trainer?code=A3F2B891C7E4\"", html);
        Assert.Contains("<code>A3F2B891C7E4</code>", html);
        Assert.Contains("lang=\"de\"", html);
    }

    [Theory]
    [InlineData("A3F2B891C7E")]
    [InlineData("A3F2B891C7E4X")]
    [InlineData("<script>x</sc")]
    public void Anything_but_a_code_is_not_found(string code) =>
        Assert.IsType<NotFoundResult>(Controller("", "").JoinLink(code));

    private static string Page(string code, string userAgent, string language = "en", string? webApp = null) =>
        Assert.IsType<ContentResult>(Controller(userAgent, language, webApp).JoinLink(code)).Content!;

    // The page reads nothing but configuration, so the controller gets no services.
    private static TrainerClientController Controller(string userAgent, string language, string? webApp = null)
    {
        var context = new DefaultHttpContext();
        context.Request.Headers.UserAgent = userAgent;
        context.Request.Headers.AcceptLanguage = language;
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(webApp == null ? [] : new Dictionary<string, string?> { ["Cors:AllowedOrigins:0"] = webApp })
            .Build();
        return new TrainerClientController(null!, null!, null!, configuration)
        {
            ControllerContext = new ControllerContext { HttpContext = context },
        };
    }
}
