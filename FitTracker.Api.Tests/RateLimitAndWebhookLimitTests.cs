using System.Net;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Stripe;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The rate limits and body limits that stand in front of the anonymous endpoints, run through
/// the real policies (<see cref="ApiRateLimits"/>) and the real webhook controllers.
/// See docs/security-limits-and-billing.md.
/// </summary>
public class RateLimitAndWebhookLimitTests
{
    private const string GoodSecret = "good";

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

    // ── The webhooks (L10, L21) ──────────────────────────────────────────

    private sealed class FakeStripe : ITrainerLicenceService
    {
        public int Applied;
        public Task HandleWebhookAsync(string payload, string signatureHeader)
        {
            if (signatureHeader != GoodSecret) throw new StripeException("bad signature");
            Applied++;
            return Task.CompletedTask;
        }
        public Task<TrainerLicenceDto?> GetMineAsync(Guid trainerId) => throw new NotSupportedException();
        public Task<bool> IsTrainerAsync(Guid userId) => throw new NotSupportedException();
        public Task<string?> CreateCheckoutSessionAsync(Guid trainerId, LicenceTier tier) => throw new NotSupportedException();
        public Task<string?> CreatePortalSessionAsync(Guid trainerId) => throw new NotSupportedException();
        public Task<IReadOnlyList<PlanPriceDto>> GetPricesAsync() => throw new NotSupportedException();
    }

    private sealed class FakeRevenueCat : IRevenueCatService
    {
        public int Applied;
        public Task HandleWebhookAsync(string payload, string? authHeader)
        {
            if (authHeader != GoodSecret) throw new UnauthorizedAccessException();
            Applied++;
            return Task.CompletedTask;
        }
        public Task<bool> IsEntitledAsync(Guid userId) => throw new NotSupportedException();
    }

    /// <summary>The two webhook controllers behind the API's rate limiter, on a test server or,
    /// for body limits (which a test server does not enforce), on Kestrel at a loopback port.</summary>
    private static async Task<(IHost Host, HttpClient Client)> StartWebhooksAsync(
        FakeStripe stripe, FakeRevenueCat revenueCat, bool kestrel = false)
    {
        var host = await new HostBuilder()
            .ConfigureWebHost(web =>
            {
                if (kestrel) web.UseKestrel().UseUrls("http://127.0.0.1:0");
                else web.UseTestServer();
                web.ConfigureServices(services =>
                    {
                        services.AddControllers().AddApplicationPart(typeof(StripeWebhookController).Assembly);
                        services.AddApiRateLimits();
                        services.AddSingleton<ITrainerLicenceService>(stripe);
                        services.AddSingleton<IRevenueCatService>(revenueCat);
                    })
                    .Configure(app =>
                    {
                        app.UseRouting();
                        app.UseRateLimiter();
                        app.UseEndpoints(e => e.MapControllers());
                    });
            })
            .StartAsync();

        if (!kestrel) return (host, host.GetTestClient());
        var address = host.Services.GetRequiredService<IServer>()
            .Features.Get<IServerAddressesFeature>()!.Addresses.First();
        return (host, new HttpClient { BaseAddress = new Uri(address) });
    }

    private static HttpRequestMessage Delivery(string path, string secret, HttpContent? body = null)
    {
        var request = new HttpRequestMessage(HttpMethod.Post, path)
        {
            Content = body ?? new StringContent("{\"event\":{}}"),
        };
        if (path.Contains("stripe")) request.Headers.Add("Stripe-Signature", secret);
        else request.Headers.TryAddWithoutValidation("Authorization", secret);
        return request;
    }

    [Theory]
    [InlineData("/api/stripe/webhook")]
    [InlineData("/api/revenuecat/webhook")]
    public async Task AFloodOfForgedDeliveriesDoesNotStarveAGenuineOne(string path)
    {
        // Anyone can POST to a webhook. With one bucket for every caller, 300 forged deliveries a
        // minute spent every permit and Stripe's or RevenueCat's real event got a 429.
        var stripe = new FakeStripe();
        var revenueCat = new FakeRevenueCat();
        var (host, client) = await StartWebhooksAsync(stripe, revenueCat);
        using (host)
        using (client)
        {
            for (var i = 0; i < 300; i++)
            {
                var forged = await client.SendAsync(Delivery(path, "forged"));
                Assert.True(forged.StatusCode is HttpStatusCode.BadRequest or HttpStatusCode.Unauthorized,
                    $"forged delivery {i} answered {forged.StatusCode}");
            }

            var genuine = await client.SendAsync(Delivery(path, GoodSecret));

            Assert.Equal(HttpStatusCode.OK, genuine.StatusCode);
            Assert.Equal(1, stripe.Applied + revenueCat.Applied);
        }
    }

    [Theory]
    [InlineData("/api/stripe/webhook")]
    [InlineData("/api/revenuecat/webhook")]
    public async Task AnOversizedDeliveryIsRefusedBeforeItIsRead(string path)
    {
        // Before authenticating, each webhook read the whole body into a string, up to Kestrel's
        // 30 MB default — from anyone.
        var stripe = new FakeStripe();
        var revenueCat = new FakeRevenueCat();
        var (host, client) = await StartWebhooksAsync(stripe, revenueCat, kestrel: true);
        using (host)
        using (client)
        {
            var request = Delivery(path, GoodSecret, new ByteArrayContent(new byte[25 * 1024 * 1024]));
            // So the client waits for the server's go-ahead and hears the refusal, rather than
            // pushing 25 MB into a socket the server has already closed.
            request.Headers.ExpectContinue = true;

            var response = await client.SendAsync(request);

            Assert.Equal(HttpStatusCode.RequestEntityTooLarge, response.StatusCode);
            Assert.Equal(0, stripe.Applied + revenueCat.Applied);
        }
    }

    [Theory]
    [InlineData("/api/stripe/webhook")]
    [InlineData("/api/revenuecat/webhook")]
    public async Task ARealSizedDeliveryStillFits(string path)
    {
        // A Stripe event carrying a subscription or an invoice is tens of kilobytes at most.
        var stripe = new FakeStripe();
        var revenueCat = new FakeRevenueCat();
        var (host, client) = await StartWebhooksAsync(stripe, revenueCat, kestrel: true);
        using (host)
        using (client)
        {
            var body = new StringContent(new string(' ', 100 * 1024));

            var response = await client.SendAsync(Delivery(path, GoodSecret, body));

            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        }
    }
}
