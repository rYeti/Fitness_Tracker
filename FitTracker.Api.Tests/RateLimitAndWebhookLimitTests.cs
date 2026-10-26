using System.Net;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The rate limits and body limits that stand in front of the anonymous endpoints, run through
/// the real policies (<see cref="ApiRateLimits"/>) and the real webhook controllers.
/// See docs/security-limits-and-billing.md.
/// </summary>
public class RateLimitAndWebhookLimitTests
{
    // ── Who a request is from (L09) ──────────────────────────────────────

    /// <summary>A pipeline whose every request arrives from one peer, the way every request
    /// reaches a Cloud Run container from Google's front end.</summary>
    private static async Task<IHost> StartBehindOneProxyAsync(bool behindCloudRun) =>
        await new HostBuilder()
            .ConfigureWebHost(web => web
                .UseTestServer()
                .ConfigureServices(services => services.AddRouting().AddApiRateLimits())
                .Configure(app =>
                {
                    app.Use((context, next) =>
                    {
                        context.Connection.RemoteIpAddress = IPAddress.Parse("169.254.1.1");
                        return next();
                    });
                    if (behindCloudRun) app.UseClientAddressFromCloudRun();
                    app.UseRouting();
                    app.UseRateLimiter();
                    app.UseEndpoints(e => e.MapPost("/login", () => "ok").RequireRateLimiting("auth"));
                }))
            .StartAsync();

    private static Task<HttpResponseMessage> Login(HttpClient client, string forwardedFor)
    {
        var request = new HttpRequestMessage(HttpMethod.Post, "/login");
        request.Headers.Add("X-Forwarded-For", forwardedFor);
        return client.SendAsync(request);
    }

    [Fact]
    public async Task BehindCloudRunEachClientHasItsOwnAuthBucket()
    {
        // Every request reaches the container from Cloud Run's front end, so the peer address
        // is the same for everyone. Keyed on it, one client's five failed logins locked every
        // other user out of login, registration and password reset.
        using var host = await StartBehindOneProxyAsync(behindCloudRun: true);
        var client = host.GetTestClient();

        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.OK, (await Login(client, "203.0.113.10")).StatusCode);
        Assert.Equal(HttpStatusCode.TooManyRequests, (await Login(client, "203.0.113.10")).StatusCode);

        Assert.Equal(HttpStatusCode.OK, (await Login(client, "198.51.100.20")).StatusCode);
    }

    [Fact]
    public async Task AForgedForwardedForDoesNotBuyAFreshBucket()
    {
        // Google's front end appends the address it saw to whatever the client sent, so only the
        // last entry is Google's word. A client that writes its own entries in front of it still
        // lands in its own bucket.
        using var host = await StartBehindOneProxyAsync(behindCloudRun: true);
        var client = host.GetTestClient();

        for (var i = 0; i < 5; i++)
            await Login(client, $"10.0.0.{i}, 203.0.113.10");

        Assert.Equal(HttpStatusCode.TooManyRequests,
            (await Login(client, "10.9.9.9, 203.0.113.10")).StatusCode);
    }

    [Fact]
    public async Task OffCloudRunTheHeaderIsNotTrusted()
    {
        // With no proxy known to be in front, the header is whatever the client chose to send.
        using var host = await StartBehindOneProxyAsync(behindCloudRun: false);
        var client = host.GetTestClient();

        for (var i = 0; i < 5; i++)
            await Login(client, $"203.0.113.{i}");

        Assert.Equal(HttpStatusCode.TooManyRequests, (await Login(client, "198.51.100.20")).StatusCode);
    }
}
