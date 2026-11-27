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
