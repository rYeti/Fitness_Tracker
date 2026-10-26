using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// <see cref="RevenueCatService.HandleWebhookAsync"/> end to end — the auth
/// check, the JSON parse, and above all how a webhook's <c>app_user_id</c>
/// resolves to a real user. <see cref="RevenueCatStateMachineTests"/> covers
/// what happens once a snapshot exists; nothing there constructs one from an
/// actual payload, which is exactly how a webhook that could never match a
/// real user shipped alongside the feature it was meant to power — see
/// docs/revenuecat-self-managed-pins.md.
/// </summary>
public class RevenueCatWebhookTests : IDisposable
{
    private const string Secret = "test-shared-secret";
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private RevenueCatService Service() => new(
        new RevenueCatSubscriptionRepository(_fx.Db),
        new UserRepository(_fx.Db),
        new RevenueCatStateMachine(),
        Configuration(),
        NullLogger<RevenueCatService>.Instance);

    private static IConfiguration Configuration() => new ConfigurationBuilder()
        .AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["RevenueCat:WebhookAuthHeader"] = Secret,
        })
        .Build();

    private static string Payload(
        string appUserId,
        long expiresInMs = 30L * 24 * 60 * 60 * 1000,
        string entitlementId = "ForgeForm Pro",
        string type = "INITIAL_PURCHASE",
        string? originalAppUserId = null,
        string[]? aliases = null) =>
        $$"""
        {
          "event": {
            "type": "{{type}}",
            "app_user_id": "{{appUserId}}",
            {{(originalAppUserId is null ? "" : $"\"original_app_user_id\": \"{originalAppUserId}\",")}}
            {{(aliases is null ? "" : $"\"aliases\": [{string.Join(",", aliases.Select(a => $"\"{a}\""))}],")}}
            "entitlement_ids": ["{{entitlementId}}"],
            "expiration_at_ms": {{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + expiresInMs}},
            "event_timestamp_ms": {{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}}
          }
        }
        """;

    [Fact]
    public async Task AUsernameAppUserIdIsResolvedAndGrantsEntitlement()
    {
        // The regression this change exists to fix: every RevenueCat customer
        // created before AccessProvider.initialize was given the real user
        // id still carries their username as app_user_id, and can never be
        // renamed to match. A webhook for one of them must still land.
        var user = _fx.AddUser();

        await Service().HandleWebhookAsync(Payload(user.UserName), Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.True(await repo.IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task AGuidAppUserIdStillGrantsEntitlement()
    {
        var user = _fx.AddUser();

        await Service().HandleWebhookAsync(Payload(user.Id.ToString()), Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.True(await repo.IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task AnAliasIsTriedWhenAppUserIdDoesNotResolve()
    {
        var user = _fx.AddUser();

        await Service().HandleWebhookAsync(
            Payload("$RCAnonymousID:doesnotexist", aliases: [user.UserName]), Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.True(await repo.IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task ADeletedAccountsEventDoesNotReachWhoeverTookItsUsername()
    {
        // alice's account is deleted and someone registers "alice" again. Her
        // RevenueCat customer still renews, naming her old id and, as a legacy
        // customer, her username. The username now names a stranger; the id
        // says whose customer this is, and that account is gone.
        var oldAlice = Guid.NewGuid();
        var newAlice = _fx.AddUser();

        await Service().HandleWebhookAsync(
            Payload(oldAlice.ToString(), type: "RENEWAL",
                originalAppUserId: newAlice.UserName, aliases: [newAlice.UserName, oldAlice.ToString()]),
            Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.False(await repo.IsEntitledAsync(newAlice.Id));
        Assert.Null(await repo.GetByUserAsync(newAlice.Id));
    }

    [Fact]
    public async Task AnIdOutranksAUsernameThatNamesSomeoneElse()
    {
        // A legacy customer's app_user_id is a username; once the app logged in
        // with the account id that id is an alias. If the username has since
        // passed to someone else, the id decides.
        var owner = _fx.AddUser();
        var other = _fx.AddUser();

        await Service().HandleWebhookAsync(
            Payload(other.UserName, aliases: [other.UserName, owner.Id.ToString()]), Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.True(await repo.IsEntitledAsync(owner.Id));
        Assert.Null(await repo.GetByUserAsync(other.Id));
    }

    private static string NoExpiryPayload(string appUserId, string type) =>
        $$"""
        {
          "event": {
            "type": "{{type}}",
            "app_user_id": "{{appUserId}}",
            "entitlement_ids": ["ForgeForm Pro"],
            "expiration_at_ms": null,
            "event_timestamp_ms": {{DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}}
          }
        }
        """;

    [Fact]
    public async Task ALifetimeGrantWithNoExpiryIsEntitled()
    {
        // A "Lifetime" grant from the dashboard, or a lifetime purchase, has no
        // expiry — which used to read as never entitled.
        var user = _fx.AddUser();

        await Service().HandleWebhookAsync(NoExpiryPayload(user.Id.ToString(), "INITIAL_PURCHASE"), Secret);

        Assert.True(await new RevenueCatSubscriptionRepository(_fx.Db).IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task ARefundedLifetimeGrantEndsTheEntitlement()
    {
        var user = _fx.AddUser();
        await Service().HandleWebhookAsync(NoExpiryPayload(user.Id.ToString(), "INITIAL_PURCHASE"), Secret);
        await Task.Delay(5); // a later event_timestamp_ms

        await Service().HandleWebhookAsync(NoExpiryPayload(user.Id.ToString(), "CANCELLATION"), Secret);

        Assert.False(await new RevenueCatSubscriptionRepository(_fx.Db).IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task AWellFormedGuidForNoRealUserIsDroppedWithoutThrowing()
    {
        var exception = await Record.ExceptionAsync(() =>
            Service().HandleWebhookAsync(Payload(Guid.NewGuid().ToString()), Secret));

        // No FK violation from handing an unresolved id to GetOrCreateAsync.
        Assert.Null(exception);
    }

    [Fact]
    public async Task AnUnresolvableAppUserIdIsDroppedWithoutThrowing()
    {
        var exception = await Record.ExceptionAsync(() =>
            Service().HandleWebhookAsync(Payload("not-a-known-username-or-guid"), Secret));

        Assert.Null(exception);
    }

    [Fact]
    public async Task AWrongAuthorizationHeaderIsRejected()
    {
        var user = _fx.AddUser();

        await Assert.ThrowsAsync<UnauthorizedAccessException>(() =>
            Service().HandleWebhookAsync(Payload(user.UserName), "wrong-secret"));

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.False(await repo.IsEntitledAsync(user.Id));
    }

    [Fact]
    public async Task ADifferentEntitlementWritesNothing()
    {
        var user = _fx.AddUser();

        await Service().HandleWebhookAsync(
            Payload(user.UserName, entitlementId: "SomeOtherAppsEntitlement"), Secret);

        var repo = new RevenueCatSubscriptionRepository(_fx.Db);
        Assert.Null(await repo.GetByUserAsync(user.Id));
    }
}
