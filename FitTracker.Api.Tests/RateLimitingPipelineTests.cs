using System.Net;
using System.Security.Claims;
using System.Text.Json;
using FitTracker.Api.RateLimiting;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The address the limits are keyed on, and the shape of a refusal, through a real ASP.NET Core
/// pipeline built from the same pieces Program.cs uses.
/// </summary>
/// <remarks>
/// On Cloud Run every socket peer is Google's front end, so a limit keyed on it was one bucket
/// for the whole app, and nothing failed: the app compiled, every request was answered, and a
/// test that sent requests from one address saw exactly what it expected. These tests give the
/// server two callers behind one peer, which is the case that was never exercised.
/// </remarks>
public class RateLimitingPipelineTests
{
    private const string Peer = "X-Test-Peer";
    private const string FrontEnd = "169.254.8.129";

    private static async Task<IHost> StartAsync(bool trustForwardedHeaders)
    {
        return await new HostBuilder()
            .ConfigureWebHost(web =>
            {
                web.UseTestServer();
                web.ConfigureServices(services =>
                {
                    services.AddRouting();
                    services.AddForgeRateLimiting();
                    if (trustForwardedHeaders) services.AddClientAddressFromForwardedHeaders();
                });
                web.Configure(app =>
                {
                    // The socket peer: in production Google's front end, whoever the caller is.
                    app.Use((context, next) =>
                    {
                        context.Connection.RemoteIpAddress = IPAddress.Parse(context.Request.Headers[Peer].ToString());
                        return next();
                    });
                    if (trustForwardedHeaders) app.UseForwardedHeaders();
                    app.UseRouting();
                    // Stands in for UseAuthentication, which runs before the limiter.
                    app.Use((context, next) =>
                    {
                        if (context.Request.Headers.TryGetValue("X-Test-User", out var user))
                        {
                            context.User = new ClaimsPrincipal(new ClaimsIdentity(
                                [new Claim(ClaimTypes.NameIdentifier, user.ToString())], authenticationType: "Test"));
                        }
                        return next();
                    });
                    app.UseRateLimiter();
                    app.UseEndpoints(endpoints =>
                    {
                        endpoints.MapGet("/auth", () => "ok").RequireRateLimiting(RateLimitPolicies.Auth);
                        endpoints.MapGet("/other", () => "ok");
                    });
                });
            })
            .StartAsync();
    }

    private static Task<HttpResponseMessage> Get(
        HttpClient client, string path, string? forwardedFor = null, string peer = FrontEnd, Guid? user = null)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, path);
        request.Headers.Add(Peer, peer);
        if (forwardedFor != null) request.Headers.Add("X-Forwarded-For", forwardedFor);
        if (user != null) request.Headers.Add("X-Test-User", user.Value.ToString());
        return client.SendAsync(request);
    }

    /// <summary>Requests until one is refused; how many were let through first.</summary>
    private static async Task<int> UntilRefusedAsync(HttpClient client, Func<Task<HttpResponseMessage>> send, int most = 50)
    {
        for (var i = 0; i < most; i++)
        {
            if ((await send()).StatusCode == HttpStatusCode.TooManyRequests) return i;
        }
        return most;
    }

    // ── The address ─────────────────────────────────────────────────────────

    [Fact]
    public async Task Two_callers_behind_one_front_end_get_separate_budgets()
    {
        using var host = await StartAsync(trustForwardedHeaders: true);
        var client = host.GetTestClient();

        // Alice uses her whole minute; the sixth request is refused.
        Assert.Equal(5, await UntilRefusedAsync(client, () => Get(client, "/auth", forwardedFor: "203.0.113.10")));

        // Bob is behind the same front end. Before, he was refused too.
        Assert.Equal(HttpStatusCode.OK, (await Get(client, "/auth", forwardedFor: "203.0.113.20")).StatusCode);
    }

    [Fact]
    public async Task Entries_a_caller_puts_in_front_of_the_real_one_change_nothing()
    {
        using var host = await StartAsync(trustForwardedHeaders: true);
        var client = host.GetTestClient();

        // A caller varying the front of the header to look like a new address each time. Google
        // appends the address it saw, so the last entry is always the caller's real one.
        var refusedAfter = await UntilRefusedAsync(client, () =>
        {
            var spoofed = $"10.0.0.{Random.Shared.Next(1, 250)}";
            return Get(client, "/auth", forwardedFor: $"{spoofed}, 203.0.113.10");
        });

        Assert.Equal(5, refusedAfter);
    }

    [Fact]
    public async Task Entries_a_caller_puts_in_front_do_not_split_someone_elses_bucket_either()
    {
        using var host = await StartAsync(trustForwardedHeaders: true);
        var client = host.GetTestClient();
        await UntilRefusedAsync(client, () => Get(client, "/auth", forwardedFor: "203.0.113.10"));

        // Same real address, a different claimed one in front: still the same, refused, bucket.
        var response = await Get(client, "/auth", forwardedFor: "198.51.100.7, 203.0.113.10");

        Assert.Equal(HttpStatusCode.TooManyRequests, response.StatusCode);
    }

    [Fact]
    public async Task Without_the_front_end_the_header_is_ignored()
    {
        // Run locally, nothing strips X-Forwarded-For, so trusting it would let any caller pick
        // their own bucket by setting it.
        using var host = await StartAsync(trustForwardedHeaders: false);
        var client = host.GetTestClient();

        var refusedAfter = await UntilRefusedAsync(client, () =>
            Get(client, "/auth", forwardedFor: $"203.0.113.{Random.Shared.Next(1, 250)}", peer: "192.0.2.1"));

        Assert.Equal(5, refusedAfter);
    }

    [Fact]
    public void Cloud_Run_is_recognised_by_K_SERVICE_and_nothing_else()
    {
        static IConfiguration Config(params (string, string?)[] values) =>
            new ConfigurationBuilder().AddInMemoryCollection(values.ToDictionary(v => v.Item1, v => v.Item2)).Build();

        Assert.True(ClientAddress.IsBehindCloudRun(Config(("K_SERVICE", "fitness-api"))));
        Assert.False(ClientAddress.IsBehindCloudRun(Config()));
        Assert.False(ClientAddress.IsBehindCloudRun(Config(("K_SERVICE", " "))));
    }

    [Fact]
    public void An_address_is_keyed_so_a_device_cannot_start_a_new_bucket_by_changing_its_own()
    {
        var v4 = IPAddress.Parse("203.0.113.10");
        Assert.Equal("203.0.113.10", ClientAddress.PartitionKey(v4));
        // The same host reached over an IPv6 socket.
        Assert.Equal("203.0.113.10", ClientAddress.PartitionKey(v4.MapToIPv6()));

        // A whole /64 is one device's; a different /64 is someone else.
        var a = ClientAddress.PartitionKey(IPAddress.Parse("2001:db8:1:2:aaaa:bbbb:cccc:dddd"));
        var b = ClientAddress.PartitionKey(IPAddress.Parse("2001:db8:1:2:1111:2222:3333:4444"));
        var c = ClientAddress.PartitionKey(IPAddress.Parse("2001:db8:1:3:aaaa:bbbb:cccc:dddd"));
        Assert.Equal(a, b);
        Assert.NotEqual(a, c);

        Assert.Equal("unknown", ClientAddress.PartitionKey((IPAddress?)null));
    }

    // ── The refusal ─────────────────────────────────────────────────────────

    [Fact]
    public async Task A_refusal_says_how_long_to_wait_in_the_header_and_the_body()
    {
        using var host = await StartAsync(trustForwardedHeaders: true);
        var client = host.GetTestClient();
        await UntilRefusedAsync(client, () => Get(client, "/auth", forwardedFor: "203.0.113.10"));

        var response = await Get(client, "/auth", forwardedFor: "203.0.113.10");

        Assert.Equal(HttpStatusCode.TooManyRequests, response.StatusCode);
        var header = int.Parse(response.Headers.GetValues("Retry-After").Single());
        Assert.InRange(header, 1, 60);
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        Assert.Equal("rate_limited", body.RootElement.GetProperty("error").GetString());
        Assert.Equal(header, body.RootElement.GetProperty("retryAfterSeconds").GetInt32());
    }

    // ── The ceiling on everything else ──────────────────────────────────────

    [Fact]
    public async Task A_signed_in_user_has_a_ceiling_of_their_own_and_it_is_not_shared()
    {
        using var host = await StartAsync(trustForwardedHeaders: true);
        var client = host.GetTestClient();
        var busy = Guid.NewGuid();

        var allowed = await UntilRefusedAsync(
            client, () => Get(client, "/other", forwardedFor: "203.0.113.10", user: busy), most: 400);

        // The bucket holds 300 and refills 5 a second, so a fast loop is refused just after 300.
        Assert.InRange(allowed, 300, 330);
        // Another user on the very same address is untouched, as is an anonymous caller.
        Assert.Equal(HttpStatusCode.OK, (await Get(client, "/other", forwardedFor: "203.0.113.10", user: Guid.NewGuid())).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Get(client, "/other", forwardedFor: "203.0.113.99")).StatusCode);
    }

    // ── Where things sit in Program.cs ──────────────────────────────────────

    [Fact]
    public void Program_runs_forwarded_headers_first_and_the_limiter_after_authentication()
    {
        // Two orderings a compiler and a green suite can't see. Forwarded headers after the
        // limiter (or after HTTPS redirection) and it is keyed on the front end again; the
        // limiter before authentication and "per user" reads nobody.
        var program = File.ReadAllText(Path.Combine(RepositoryRoot(), "FitTracker.Api", "Program.cs"));
        int At(string call) => program.IndexOf(call, StringComparison.Ordinal);

        Assert.True(At("app.UseForwardedHeaders()") >= 0, "Program.cs no longer calls UseForwardedHeaders.");
        Assert.True(At("app.UseForwardedHeaders()") < At("app.UseHttpsRedirection()"));
        Assert.True(At("app.UseForwardedHeaders()") < At("app.UseRateLimiter()"));
        Assert.True(At("app.UseAuthentication()") >= 0);
        Assert.True(At("app.UseAuthentication()") < At("app.UseRateLimiter()"));
        // And before authorization, or a flood of requests with no token is answered 401
        // without ever meeting a limit.
        Assert.True(At("app.UseRateLimiter()") < At("app.UseAuthorization()"));
        Assert.True(At("app.UseRouting()") < At("app.UseRateLimiter()"));
    }

    private static string RepositoryRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "FitTracker.sln"))) dir = dir.Parent;
        Assert.NotNull(dir);
        return dir!.FullName;
    }
}
