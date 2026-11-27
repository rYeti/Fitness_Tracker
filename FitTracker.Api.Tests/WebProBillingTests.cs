using System.Net;
using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>Pro bought on the web through RevenueCat Billing: the purchase link carries the
/// account's own id, and deleting the account cancels the web subscription first or not at
/// all. See docs/web-pro-billing.md.</summary>
public class WebProBillingTests : IDisposable
{
    private const string Link = "https://pay.rev.cat/abc123token";
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private static IConfiguration Config(string? link = Link, string? v2Key = "sk_v2", string? project = "proj1")
        => new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["RevenueCat:WebPurchaseLink"] = link,
                ["RevenueCat:V2SecretApiKey"] = v2Key,
                ["RevenueCat:ProjectId"] = project,
            })
            .Build();

    // ---- The link ----

    private static RevenueCatEntitlementController LinkController(IConfiguration config, Guid? caller) => new(null!, config)
    {
        ControllerContext = new ControllerContext
        {
            HttpContext = new DefaultHttpContext
            {
                User = caller == null
                    ? new ClaimsPrincipal(new ClaimsIdentity())
                    : new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, caller.ToString()!)], "test")),
            },
        },
    };

    [Fact]
    public void The_link_carries_the_callers_own_id()
    {
        var caller = Guid.NewGuid();

        var result = Assert.IsType<OkObjectResult>(LinkController(Config(link: Link + "/"), caller).WebPurchaseLink());

        Assert.Equal($"{Link}/{caller}", result.Value!.GetType().GetProperty("url")!.GetValue(result.Value));
    }

    [Fact]
    public void Without_a_configured_link_the_web_sells_nothing()
    {
        Assert.IsType<NotFoundResult>(LinkController(Config(link: null), Guid.NewGuid()).WebPurchaseLink());
    }

    [Fact]
    public void A_caller_without_an_id_gets_no_link()
    {
        Assert.IsType<UnauthorizedResult>(LinkController(Config(), caller: null).WebPurchaseLink());
    }

    // ---- Account deletion ----

    /// <summary>Answers RevenueCat's API v2 by path and records every request.</summary>
    private sealed class FakeRevenueCat : HttpMessageHandler, IHttpClientFactory
    {
        public List<(HttpMethod Method, string Path)> Requests { get; } = [];
        public Func<HttpMethod, string, (HttpStatusCode, string)> Answer { get; init; } = (_, _) => (HttpStatusCode.OK, "{}");

        public HttpClient CreateClient(string name) => new(this, disposeHandler: false);

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Requests.Add((request.Method, request.RequestUri!.AbsolutePath));
            Assert.Equal("Bearer", request.Headers.Authorization?.Scheme);
            var (status, body) = Answer(request.Method, request.RequestUri.AbsolutePath);
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body) });
        }
    }

    private SubscriptionCanceller Canceller(FakeRevenueCat http, IConfiguration config) => new(
        new TrainerLicenceRepository(_fx.Db), new UserRepository(_fx.Db), http, config,
        NullLogger<SubscriptionCanceller>.Instance);

    private static string Subscriptions(params (string Id, string Store, string Renewal, string Status)[] items) =>
        $$"""
        { "object": "list", "items": [{{string.Join(",", items.Select(i =>
            $$"""{ "id": "{{i.Id}}", "store": "{{i.Store}}", "auto_renewal_status": "{{i.Renewal}}", "status": "{{i.Status}}" }"""))}}] }
        """;

    [Fact]
    public async Task Only_a_renewing_web_subscription_is_cancelled()
    {
        var user = _fx.AddUser();
        var http = new FakeRevenueCat
        {
            Answer = (method, path) => method == HttpMethod.Get
                ? (HttpStatusCode.OK, Subscriptions(
                    ("sub_web", "rc_billing", "will_renew", "active"),
                    ("sub_play", "play_store", "will_renew", "active"),       // only the user can cancel it, in Play
                    ("sub_ending", "rc_billing", "will_not_renew", "active"), // already set to end
                    ("sub_old", "rc_billing", "will_renew", "expired")))
                : (HttpStatusCode.OK, "{}"),
        };

        await Canceller(http, Config()).CancelAllAsync(user.Id);

        Assert.Equal((HttpMethod.Get, $"/v2/projects/proj1/customers/{user.Id}/subscriptions"), http.Requests[0]);
        Assert.Equal([(HttpMethod.Post, "/v2/projects/proj1/subscriptions/sub_web/actions/cancel")], http.Requests.Skip(1));
    }

    [Fact]
    public async Task A_customer_RevenueCat_has_never_seen_has_nothing_to_cancel()
    {
        var user = _fx.AddUser();
        var http = new FakeRevenueCat
        {
            Answer = (_, _) => (HttpStatusCode.NotFound, """{ "object": "error", "type": "resource_missing" }"""),
        };

        await Canceller(http, Config()).CancelAllAsync(user.Id);

        Assert.Single(http.Requests);
    }

    [Fact]
    public async Task A_404_that_is_not_RevenueCats_answer_is_not_taken_for_no_customer()
    {
        // A wrong address answers 404 too; reading it as "never bought" would let a
        // subscription keep billing a deleted account.
        var user = _fx.AddUser();
        var http = new FakeRevenueCat { Answer = (_, _) => (HttpStatusCode.NotFound, "<html>Not Found</html>") };

        await Assert.ThrowsAsync<SubscriptionNotCancelledException>(() => Canceller(http, Config()).CancelAllAsync(user.Id));
    }

    [Fact]
    public async Task A_failed_cancel_stops_the_deletion()
    {
        var user = _fx.AddUser();
        var http = new FakeRevenueCat
        {
            Answer = (method, _) => method == HttpMethod.Get
                ? (HttpStatusCode.OK, Subscriptions(("sub_web", "rc_billing", "will_renew", "active")))
                : (HttpStatusCode.InternalServerError, "{}"),
        };

        await Assert.ThrowsAsync<SubscriptionNotCancelledException>(() => Canceller(http, Config()).CancelAllAsync(user.Id));
    }

    [Fact]
    public async Task Selling_on_the_web_without_the_keys_to_cancel_stops_the_deletion()
    {
        var user = _fx.AddUser();

        await Assert.ThrowsAsync<SubscriptionNotCancelledException>(
            () => Canceller(new FakeRevenueCat(), Config(v2Key: null)).CancelAllAsync(user.Id));
    }

    [Fact]
    public async Task While_the_web_sells_nothing_RevenueCat_is_not_asked()
    {
        var user = _fx.AddUser();
        var http = new FakeRevenueCat();

        await Canceller(http, Config(link: null, v2Key: null, project: null)).CancelAllAsync(user.Id);

        Assert.Empty(http.Requests);
    }
}
