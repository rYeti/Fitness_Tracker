using System.Threading.RateLimiting;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-001 (docs/security-rate-limits-and-dotnet10.md): the per-IP limits must key on the
/// client, not on Google's front end, and must not be steerable by a header the client writes.
/// A test without a proxy can't see the first part, which is how it went unnoticed.
/// </summary>
public class RateLimitTests : IDisposable
{
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    // Google's front end is the TCP peer; the client is whatever it appended last.
    private const string FrontEnd = "169.254.1.1";

    /// <summary>One endpoint behind a 1-per-minute per-IP limit, as Program.cs builds it.</summary>
    private static async Task<IHost> Host(bool onCloudRun) => await new HostBuilder()
        .ConfigureWebHost(web => web
            .UseTestServer()
            .ConfigureServices(services => services.AddRouting().AddRateLimiter(options =>
            {
                options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
                options.AddPolicy("one", context => RateLimitPartition.GetFixedWindowLimiter(
                    context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                    _ => new FixedWindowRateLimiterOptions { PermitLimit = 1, Window = TimeSpan.FromMinutes(1) }));
            }))
            .Configure(app =>
            {
                // TestServer has no peer address; give it the front end's, as Cloud Run would.
                app.Use((context, next) =>
                {
                    context.Connection.RemoteIpAddress = System.Net.IPAddress.Parse(FrontEnd);
                    return next();
                });
                app.UseCloudRunClientAddress(onCloudRun);
                app.UseRouting();
                app.UseRateLimiter();
                app.UseEndpoints(e => e.MapGet("/", () => "ok").RequireRateLimiting("one"));
            }))
        .StartAsync();

    private static async Task<int> Get(IHost host, string? forwardedFor)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, "http://localhost/");
        if (forwardedFor != null) request.Headers.Add("X-Forwarded-For", forwardedFor);
        return (int)(await host.GetTestClient().SendAsync(request)).StatusCode;
    }

    [Fact]
    public async Task On_Cloud_Run_two_clients_get_two_buckets()
    {
        using var host = await Host(onCloudRun: true);

        Assert.Equal(200, await Get(host, "203.0.113.7"));
        Assert.Equal(429, await Get(host, "203.0.113.7"));
        Assert.Equal(200, await Get(host, "198.51.100.9"));
    }

    [Fact]
    public async Task On_Cloud_Run_an_entry_the_client_wrote_does_not_change_the_bucket()
    {
        using var host = await Host(onCloudRun: true);

        Assert.Equal(200, await Get(host, "203.0.113.7"));
        // The front end appends the real address after whatever the client sent.
        Assert.Equal(429, await Get(host, "10.9.9.9, 203.0.113.7"));
    }

    [Fact]
    public async Task Off_Cloud_Run_the_header_is_ignored()
    {
        using var host = await Host(onCloudRun: false);

        Assert.Equal(200, await Get(host, "203.0.113.7"));
        Assert.Equal(429, await Get(host, "198.51.100.9"));
    }

    [Fact]
    public async Task A_username_gets_ten_attempts_and_another_username_is_unaffected()
    {
        var controller = new AuthController(Auth(), new ConfigurationBuilder().Build(), NullLogger<AuthController>.Instance);
        var attempts = new LoginAttemptLimiter();
        Task<IActionResult> Login(string name) =>
            controller.Login(new LoginRequestDto { Username = name, Password = "wrong" }, attempts);

        for (var i = 0; i < 10; i++) Assert.IsType<UnauthorizedObjectResult>(await Login("sam"));

        Assert.Equal(429, Assert.IsType<StatusCodeResult>(await Login("sam")).StatusCode);
        Assert.IsType<UnauthorizedObjectResult>(await Login("alex"));
    }

    private AuthService Auth() => new(
        new UserRepository(_fx.Db),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        }).Build(),
        _fx.Db,
        new NoEmail(),
        new TrainerLicenceRepository(_fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        null!,
        new NoSubscriptions());

    private sealed class NoEmail : IEmailService
    {
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }
}
