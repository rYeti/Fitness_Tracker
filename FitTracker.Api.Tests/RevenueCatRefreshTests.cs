using System.Net;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// <see cref="RevenueCatService.RefreshFromStoreAsync"/>: a customer whose webhook events never
/// landed heals when they press Restore, and "couldn't ask" is never mistaken for "no". See
/// docs/revenuecat-self-managed-pins.md.
/// </summary>
public class RevenueCatRefreshTests : IDisposable
{
    private const string Key = "sk_test";
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private sealed class FakeRevenueCat(HttpStatusCode status, string body) : HttpMessageHandler, IHttpClientFactory
    {
        public HttpRequestMessage? Request { get; private set; }

        public HttpClient CreateClient(string name) => new(this, disposeHandler: false);

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Request = request;
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body) });
        }
    }

    private RevenueCatService Service(IHttpClientFactory http, string? key = Key) => new(
        new RevenueCatSubscriptionRepository(_fx.Db),
        new UserRepository(_fx.Db),
        new RevenueCatStateMachine(),
        http,
        new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["RevenueCat:SecretApiKey"] = key,
                ["RevenueCat:WebhookAuthHeader"] = "secret",
            })
            .Build(),
        NullLogger<RevenueCatService>.Instance);

    private static string Iso(TimeSpan fromNow) => (DateTime.UtcNow + fromNow).ToString("yyyy-MM-ddTHH:mm:ssZ");

    private static FakeRevenueCat Answering(string entitlementFields) => new(HttpStatusCode.OK, $$"""
        { "subscriber": { "entitlements": { "ForgeForm Pro": { {{entitlementFields}} } } } }
        """);

    private Task<bool> Entitled(Guid userId) => new RevenueCatSubscriptionRepository(_fx.Db).IsEntitledAsync(userId);

    [Fact]
    public async Task AnEntitledCustomerWithNoRowBecomesEntitled()
    {
        // The case this exists for: RevenueCat knows, the server never heard.
        var user = _fx.AddUser();
        Assert.False(await Entitled(user.Id));

        var answered = await Service(Answering($"\"expires_date\": \"{Iso(TimeSpan.FromDays(30))}\"")).RefreshFromStoreAsync(user.Id);

        Assert.True(answered);
        Assert.True(await Entitled(user.Id));
    }

    [Fact]
    public async Task ALifetimeEntitlementHasNoExpiry()
    {
        var user = _fx.AddUser();

        await Service(Answering("\"expires_date\": null, \"grace_period_expires_date\": null")).RefreshFromStoreAsync(user.Id);

        Assert.True(await Entitled(user.Id));
    }

    [Fact]
    public async Task AnExpiredEntitlementIsNotEntitled()
    {
        var user = _fx.AddUser();

        await Service(Answering($"\"expires_date\": \"{Iso(TimeSpan.FromDays(-1))}\"")).RefreshFromStoreAsync(user.Id);

        Assert.False(await Entitled(user.Id));
    }

    [Fact]
    public async Task ABillingGracePeriodKeepsItEntitledPastTheExpiry()
    {
        var user = _fx.AddUser();

        await Service(Answering(
                $"\"expires_date\": \"{Iso(TimeSpan.FromDays(-1))}\", \"grace_period_expires_date\": \"{Iso(TimeSpan.FromDays(5))}\""))
            .RefreshFromStoreAsync(user.Id);

        Assert.True(await Entitled(user.Id));
    }

    [Fact]
    public async Task ACustomerWithoutTheEntitlementGetsNoRow()
    {
        var user = _fx.AddUser();
        var http = new FakeRevenueCat(HttpStatusCode.Created, """{ "subscriber": { "entitlements": {} } }""");

        Assert.True(await Service(http).RefreshFromStoreAsync(user.Id));

        Assert.Null(await new RevenueCatSubscriptionRepository(_fx.Db).GetByUserAsync(user.Id));
    }

    [Fact]
    public async Task AnEntitlementMissingFromTheAnswerDoesNotRevokeARow()
    {
        var user = _fx.AddUser();
        await Service(Answering("\"expires_date\": null")).RefreshFromStoreAsync(user.Id);

        await Service(new FakeRevenueCat(HttpStatusCode.OK, """{ "subscriber": { "entitlements": {} } }""")).RefreshFromStoreAsync(user.Id);

        Assert.True(await Entitled(user.Id));
    }

    [Theory]
    [InlineData(HttpStatusCode.InternalServerError, "oops")]
    [InlineData(HttpStatusCode.OK, "not json")]
    [InlineData(HttpStatusCode.OK, "{}")]
    [InlineData(HttpStatusCode.OK, """{ "subscriber": { "entitlements": { "ForgeForm Pro": { "expires_date": "soon" } } } }""")]
    public async Task AnUnusableAnswerReportsFailureAndLeavesTheRowAlone(HttpStatusCode status, string body)
    {
        var user = _fx.AddUser();
        await Service(Answering("\"expires_date\": null")).RefreshFromStoreAsync(user.Id);

        Assert.False(await Service(new FakeRevenueCat(status, body)).RefreshFromStoreAsync(user.Id));

        Assert.True(await Entitled(user.Id));
    }

    [Fact]
    public async Task WithNoKeyConfiguredItReportsFailureWithoutCallingOut()
    {
        var user = _fx.AddUser();
        var http = Answering("\"expires_date\": null");

        Assert.False(await Service(http, key: null).RefreshFromStoreAsync(user.Id));

        Assert.Null(http.Request);
        Assert.False(await Entitled(user.Id));
    }

    [Fact]
    public async Task ItAsksByUserIdWithTheSecretKey()
    {
        var user = _fx.AddUser();
        var http = Answering("\"expires_date\": null");

        await Service(http).RefreshFromStoreAsync(user.Id);

        Assert.Equal($"https://api.revenuecat.com/v1/subscribers/{user.Id}", http.Request!.RequestUri!.ToString());
        Assert.Equal("Bearer", http.Request.Headers.Authorization!.Scheme);
        Assert.Equal(Key, http.Request.Headers.Authorization.Parameter);
    }

    [Fact]
    public async Task AWebhookOlderThanTheLookupIsIgnored()
    {
        // The lookup is the fresher word, so a delayed event from before it can't undo it.
        var user = _fx.AddUser();
        var service = Service(Answering("\"expires_date\": null"));
        await service.RefreshFromStoreAsync(user.Id);

        var anHourAgo = DateTimeOffset.UtcNow.AddHours(-1).ToUnixTimeMilliseconds();
        await service.HandleWebhookAsync($$"""
            {
              "event": {
                "type": "EXPIRATION",
                "app_user_id": "{{user.Id}}",
                "entitlement_ids": ["ForgeForm Pro"],
                "expiration_at_ms": {{anHourAgo}},
                "event_timestamp_ms": {{anHourAgo}}
              }
            }
            """, "secret");

        Assert.True(await Entitled(user.Id));
    }
}
