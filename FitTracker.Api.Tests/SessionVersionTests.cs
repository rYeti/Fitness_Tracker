using System.Net;
using System.Net.Http.Headers;
using System.Security.Claims;
using System.Text;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.IdentityModel.Tokens;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-014 (docs/security-low-findings-auth.md): an access token issued before a password
/// reset, a password or email change, or an account deletion stops working then, not an hour
/// later, and the refusal carries the challenge that tells the app its session is over.
/// </summary>
public class SessionVersionTests : IDisposable
{
    private const string Key = "test-signing-key-that-is-long-enough-for-hs256";
    private const string Issuer = "forgeform-tests";

    private readonly DbFixture _fx = new();
    private readonly CapturingEmail _email = new();
    /// <summary>The cache of the instance that serves the requests and ends the sessions.</summary>
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());

    public void Dispose()
    {
        _cache.Dispose();
        _fx.Dispose();
    }

    private AuthService Auth() => new(
        new UserRepository(_fx.Db),
        new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = Key,
            ["Jwt:Issuer"] = Issuer,
            ["Jwt:Audience"] = Issuer,
        }).Build(),
        _fx.Db,
        _email,
        new TrainerLicenceRepository(_fx.Db),
        new InMemoryChatAttachmentStore(),
        NullLogger<AuthService>.Instance,
        new NoProgressPhotos(),
        new NoSubscriptions(),
        cache: _cache);

    private Task<AuthResponseDto?> Register() => Auth().RegisterAsync(
        "sam", "sam@example.com", "correct-horse", "Sam", "Reyes", new DateTime(1990, 1, 1), ConsentVersions.Health);

    /// <summary>One protected endpoint behind JwtBearer as Program.cs sets it up: the same
    /// validation parameters and the same <c>OnTokenValidated</c>.</summary>
    private async Task<IHost> Api() => await new HostBuilder()
        .ConfigureWebHost(web => web
            .UseTestServer()
            .ConfigureServices(services =>
            {
                services.AddRouting();
                services.AddScoped(_ => _fx.NewContext());
                services.AddSingleton<IMemoryCache>(_cache);
                services.AddAuthorization();
                services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(option =>
                {
                    option.TokenValidationParameters = new TokenValidationParameters
                    {
                        ValidIssuer = Issuer,
                        ValidAudience = Issuer,
                        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(Key)),
                        ClockSkew = TimeSpan.Zero,
                    };
                    option.Events = new JwtBearerEvents { OnTokenValidated = AccessTokenChecks.ValidateAsync };
                });
            })
            .Configure(app =>
            {
                app.UseRouting();
                app.UseAuthentication();
                app.UseAuthorization();
                app.UseEndpoints(e =>
                {
                    e.MapGet("/me", () => "ok").RequireAuthorization();
                    e.MapGet(HubTicket.HubPath + "/negotiate", () => "ok").RequireAuthorization();
                });
            }))
        .StartAsync();

    private static async Task<HttpResponseMessage> Get(IHost api, string accessToken, string path = "/me")
    {
        var request = new HttpRequestMessage(HttpMethod.Get, "http://localhost" + path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await api.GetTestClient().SendAsync(request);
    }

    private static void AssertSessionEnded(HttpResponseMessage response)
    {
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        // The challenge, not the status, is what the app reads as "the session ended".
        Assert.Equal("Bearer", Assert.Single(response.Headers.WwwAuthenticate).Scheme);
    }

    [Fact]
    public async Task A_token_from_before_a_password_reset_is_refused_with_the_bearer_challenge()
    {
        var session = (await Register())!;
        using var api = await Api();
        Assert.Equal(HttpStatusCode.OK, (await Get(api, session.Token)).StatusCode);

        await Auth().ForgotPasswordAsync("sam@example.com", "https://api.example/reset");
        Assert.True(await Auth().ResetPasswordAsync(Uri.UnescapeDataString(_email.Link!.Split("token=")[1]), "a-new-password"));

        AssertSessionEnded(await Get(api, session.Token));
        // Signing in again works: the new token carries the new version.
        var again = (await Auth().LoginAsync("sam", "a-new-password"))!;
        Assert.Equal(HttpStatusCode.OK, (await Get(api, again.Token)).StatusCode);
    }

    [Fact]
    public async Task A_password_change_ends_the_other_tokens_and_the_pair_it_answers_with_works()
    {
        var other = (await Register())!;
        var userId = (await _fx.Db.Users.SingleAsync()).Id;
        using var api = await Api();

        var mine = (await Auth().ChangePasswordAsync(userId, "correct-horse", "a-new-password"))!;

        AssertSessionEnded(await Get(api, other.Token));
        Assert.Equal(HttpStatusCode.OK, (await Get(api, mine.Token)).StatusCode);
    }

    [Fact]
    public async Task A_deleted_accounts_token_is_refused()
    {
        var session = (await Register())!;
        var userId = (await _fx.Db.Users.SingleAsync()).Id;
        using var api = await Api();
        Assert.Equal(HttpStatusCode.OK, (await Get(api, session.Token)).StatusCode);

        Assert.True(await Auth().DeleteAccountAsync(userId, "correct-horse"));

        AssertSessionEnded(await Get(api, session.Token));
    }

    [Fact]
    public async Task A_refresh_token_presented_twice_ends_the_access_tokens_too()
    {
        var session = (await Register())!;
        using var api = await Api();
        var renewed = (await Auth().RefreshAsync(session.RefreshToken))!;

        Assert.Null(await Auth().RefreshAsync(session.RefreshToken));

        AssertSessionEnded(await Get(api, renewed.Token));
    }

    [Fact]
    public async Task An_instance_that_did_not_end_the_session_learns_of_it_from_the_database()
    {
        await Register();
        var user = await _fx.Db.Users.SingleAsync();
        var before = Principal(user.Id, user.SessionVersion);
        // Another instance: its own cache, which heard nothing of the change.
        using var elsewhere = new MemoryCache(new MemoryCacheOptions());
        Assert.True(await SessionVersions.IsCurrentAsync(before, _fx.Db, elsewhere));

        await Auth().ChangePasswordAsync(user.Id, "correct-horse", "a-new-password");

        // Still what it read, for up to SessionVersions.CacheFor…
        Assert.True(await SessionVersions.IsCurrentAsync(before, _fx.Db, elsewhere));
        // …and one read for all those requests, not one each.
        _fx.Queries.Reset();
        Assert.True(await SessionVersions.IsCurrentAsync(before, _fx.Db, elsewhere));
        Assert.Equal(0, _fx.Queries.Count);
        // Once its copy has run out it reads the new version.
        using var later = new MemoryCache(new MemoryCacheOptions());
        Assert.False(await SessionVersions.IsCurrentAsync(before, _fx.Db, later));
    }

    [Fact]
    public async Task The_new_pair_is_accepted_at_once_by_an_instance_that_did_not_end_the_session()
    {
        await Register();
        var user = await _fx.Db.Users.SingleAsync();
        // Another instance that read the old version just before the change.
        using var elsewhere = new MemoryCache(new MemoryCacheOptions());
        var old = user.SessionVersion; // `user` is tracked: the change moves it on too
        Assert.True(await SessionVersions.IsCurrentAsync(Principal(user.Id, old), _fx.Db, elsewhere));

        await Auth().ChangePasswordAsync(user.Id, "correct-horse", "a-new-password");
        var current = (await _fx.Db.Users.AsNoTracking().SingleAsync()).SessionVersion;
        Assert.True(current > old);

        // The user's own new token is accepted there at once, not refused for half a minute…
        Assert.True(await SessionVersions.IsCurrentAsync(Principal(user.Id, current), _fx.Db, elsewhere));
        // …and the read taught that instance the old token is over.
        Assert.False(await SessionVersions.IsCurrentAsync(Principal(user.Id, old), _fx.Db, elsewhere));
    }

    [Fact]
    public async Task A_hub_ticket_opens_the_hub_only_and_carries_the_session_version()
    {
        await Register();
        var userId = (await _fx.Db.Users.SingleAsync()).Id;
        // A session ended once: the account's version is above 0, as for anyone who has ever
        // changed or reset their password. A ticket without the claim would read as 0.
        var mine = (await Auth().ChangePasswordAsync(userId, "correct-horse", "a-new-password"))!;
        var version = (await _fx.Db.Users.AsNoTracking().SingleAsync()).SessionVersion;
        Assert.True(version > 0);
        using var api = await Api();
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = Key,
            ["Jwt:Issuer"] = Issuer,
            ["Jwt:Audience"] = Issuer,
        }).Build();
        var ticket = HubTicket.Mint(config, userId, version);

        Assert.Equal(HttpStatusCode.OK, (await Get(api, ticket, HubTicket.HubPath + "/negotiate")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await Get(api, ticket)).StatusCode);
        // The access token it was asked with still works everywhere.
        Assert.Equal(HttpStatusCode.OK, (await Get(api, mine.Token)).StatusCode);

        // And a ticket from before the session ended is refused at the hub too.
        await Auth().ChangePasswordAsync(userId, "a-new-password", "another-password");
        AssertSessionEnded(await Get(api, ticket, HubTicket.HubPath + "/negotiate"));
    }

    [Fact]
    public async Task A_token_issued_before_the_claim_existed_keeps_working_until_a_session_ends()
    {
        await Register();
        var user = await _fx.Db.Users.SingleAsync();
        var shipped = new ClaimsPrincipal(new ClaimsIdentity([new Claim("sub", user.Id.ToString())], "test"));
        using var cache = new MemoryCache(new MemoryCacheOptions());

        Assert.True(await SessionVersions.IsCurrentAsync(shipped, _fx.Db, cache));
    }

    private static ClaimsPrincipal Principal(Guid userId, int version) => new(new ClaimsIdentity(
        [new Claim("sub", userId.ToString()), new Claim(SessionVersions.Claim, version.ToString())], "test"));

    private sealed class CapturingEmail : IEmailService
    {
        public string? Link { get; private set; }

        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
        {
            Link = resetLink;
            return Task.CompletedTask;
        }
    }
}
