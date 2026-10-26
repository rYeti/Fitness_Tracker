using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

public class RevenueCatService(
    IRevenueCatSubscriptionRepository repository,
    IUserRepository userRepository,
    RevenueCatStateMachine stateMachine,
    IConfiguration configuration,
    ILogger<RevenueCatService> logger) : IRevenueCatService
{
    private readonly IRevenueCatSubscriptionRepository _repository = repository;
    private readonly IUserRepository _userRepository = userRepository;
    private readonly RevenueCatStateMachine _stateMachine = stateMachine;
    private readonly IConfiguration _configuration = configuration;
    private readonly ILogger<RevenueCatService> _logger = logger;

    /// <summary>The RevenueCat entitlement identifier this app grants premium
    /// for. Must match <c>premiumEntitlementId</c> in
    /// fittnes_tracker/lib/core/providers/access_provider.dart — kept as a
    /// constant rather than config because a mismatch here fails silently
    /// (the entitlement id just never matches, no error raised), so both
    /// sides living as a plain, greppable string is safer than one of them
    /// depending on an environment variable staying in sync.</summary>
    private const string EntitlementId = "ForgeForm Pro";

    /// <inheritdoc/>
    public async Task HandleWebhookAsync(string payload, string? authHeader)
    {
        var secret = _configuration["RevenueCat:WebhookAuthHeader"];
        if (string.IsNullOrWhiteSpace(secret))
        {
            throw new InvalidOperationException("RevenueCat:WebhookAuthHeader is not configured.");
        }

        // RevenueCat has no HMAC signature the way Stripe does — the dashboard
        // lets you configure an arbitrary shared-secret string that's echoed
        // back verbatim in the Authorization header on every delivery. A
        // constant-time compare avoids leaking the secret's length/prefix
        // through response-timing, the way a plain `==` would.
        if (!FixedTimeEquals(authHeader, secret))
        {
            throw new UnauthorizedAccessException("RevenueCat webhook Authorization header did not match.");
        }

        var snapshot = await ParseAsync(payload);
        if (snapshot == null) return;

        var subscription = await _repository.GetOrCreateAsync(snapshot.UserId);
        if (_stateMachine.Apply(subscription, snapshot))
        {
            await _repository.SaveAsync(subscription);
        }
    }

    /// <inheritdoc/>
    public async Task<bool> IsEntitledAsync(Guid userId) => await _repository.IsEntitledAsync(userId);

    /// <summary>Extracts the fields we act on, or null for a payload we don't
    /// handle — a customer id that resolves to no known user, an event
    /// carrying none of our entitlement ids, or a <c>TRANSFER</c> (moving a
    /// subscription between app_user_ids — a real edge case with real
    /// complexity this app's login flow, always
    /// <c>Purchases.logIn(serverUserId)</c>, isn't expected to hit;
    /// deliberately unhandled rather than silently mishandled).</summary>
    private async Task<RevenueCatSnapshot?> ParseAsync(string payload)
    {
        using var doc = JsonDocument.Parse(payload);
        if (!doc.RootElement.TryGetProperty("event", out var evt)) return null;

        var type = GetString(evt, "type");
        if (type == "TRANSFER")
        {
            _logger.LogWarning(
                "Ignoring a RevenueCat TRANSFER event — not handled, see RevenueCatService.ParseAsync");
            return null;
        }

        var entitlementIds = evt.TryGetProperty("entitlement_ids", out var idsProp)
            && idsProp.ValueKind == JsonValueKind.Array
                ? idsProp.EnumerateArray().Select(e => e.GetString()).ToArray()
                : [];
        if (!entitlementIds.Contains(EntitlementId))
        {
            // An event about a different entitlement (or product) than the
            // one this app grants premium for — not an error, just nothing to do.
            return null;
        }

        var appUserId = GetString(evt, "app_user_id");
        var candidateIds = new List<string?> { appUserId, GetString(evt, "original_app_user_id") };
        if (evt.TryGetProperty("aliases", out var aliasesProp)
            && aliasesProp.ValueKind == JsonValueKind.Array)
        {
            candidateIds.AddRange(aliasesProp.EnumerateArray()
                .Select(a => a.ValueKind == JsonValueKind.String ? a.GetString() : null));
        }
        var userId = await ResolveUserIdAsync(candidateIds);

        if (userId == null)
        {
            // Not necessarily an error: an anonymous RevenueCat customer that
            // was never logged in as a real account resolves to nothing, and
            // that's expected. What made this worth logging by name is that
            // it also used to be the *only* outcome for every genuine
            // customer, back when the client sent a username here instead of
            // the account's id — see docs/revenuecat-self-managed-pins.md.
            _logger.LogWarning(
                "RevenueCat {EventType} event's app_user_id {AppUserId} did not resolve to a known user",
                type ?? "(no type)", appUserId ?? "(none)");
            return null;
        }

        DateTime? expiresAt = evt.TryGetProperty("expiration_at_ms", out var expProp)
            && expProp.ValueKind == JsonValueKind.Number
                ? DateTimeOffset.FromUnixTimeMilliseconds(expProp.GetInt64()).UtcDateTime
                : null;

        var eventTimeMs = evt.TryGetProperty("event_timestamp_ms", out var tsProp)
            && tsProp.ValueKind == JsonValueKind.Number
                ? tsProp.GetInt64()
                : DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var eventTime = DateTimeOffset.FromUnixTimeMilliseconds(eventTimeMs).UtcDateTime;

        // No expiry means lifetime (RevenueCatSubscription.IsEntitled), except
        // on an event that ends the entitlement — a refunded lifetime purchase.
        if (expiresAt == null && type is "CANCELLATION" or "EXPIRATION")
        {
            expiresAt = eventTime;
        }

        return new RevenueCatSnapshot(
            UserId: userId.Value,
            ExpiresAt: expiresAt,
            EventTime: eventTime);
    }

    /// <summary>Resolves the ids a RevenueCat customer goes by to a real user's
    /// id, or null if they name nobody who still exists.
    ///
    /// An account id outranks a username. The current client logs in with the
    /// account id (<c>AccessProvider.initialize</c>); every customer created
    /// before that fix still carries a username, and can never be renamed, so a
    /// username is the fallback for them (docs/revenuecat-self-managed-pins.md).
    /// But a username is not an identity: once its account is deleted anyone
    /// may register it again. So when the event names any account id, that id
    /// decides, and if none of them still exists the customer belonged to a
    /// deleted account and the event is dropped — never handed to whoever holds
    /// the username now. Only a customer that never knew an account id is
    /// matched by username. Every id is confirmed to name a real user, so a
    /// stale id can't reach
    /// <see cref="IRevenueCatSubscriptionRepository.GetOrCreateAsync"/> and fail
    /// there on the foreign key.</summary>
    private async Task<Guid?> ResolveUserIdAsync(IReadOnlyList<string?> candidateIds)
    {
        var ids = candidateIds.Where(id => !string.IsNullOrWhiteSpace(id)).Select(id => id!).ToList();

        var accountIds = ids.Select(id => Guid.TryParse(id, out var g) ? g : (Guid?)null)
            .OfType<Guid>().Distinct().ToList();
        if (accountIds.Count > 0)
        {
            foreach (var accountId in accountIds)
            {
                if (await _userRepository.GetUserByIdAsync(accountId) is { } user) return user.Id;
            }
            _logger.LogWarning(
                "RevenueCat customer names account id(s) {AccountIds}, none of which exists; not matching it by username",
                string.Join(", ", accountIds));
            return null;
        }

        foreach (var username in ids)
        {
            if (await _userRepository.GetUserByUsernameAsync(username) is { } user) return user.Id;
        }
        return null;
    }

    private static string? GetString(JsonElement obj, string property) =>
        obj.TryGetProperty(property, out var value) && value.ValueKind == JsonValueKind.String
            ? value.GetString()
            : null;

    private static bool FixedTimeEquals(string? actual, string expected)
    {
        if (actual == null) return false;
        // CryptographicOperations.FixedTimeEquals requires equal-length
        // inputs, and branching on a length mismatch before calling it would
        // leak the secret's length through response timing. Hashing both
        // sides first (SHA-256, always 32 bytes) removes the length
        // difference entirely rather than short-circuiting on it.
        var actualHash = SHA256.HashData(Encoding.UTF8.GetBytes(actual));
        var expectedHash = SHA256.HashData(Encoding.UTF8.GetBytes(expected));
        return CryptographicOperations.FixedTimeEquals(actualHash, expectedHash);
    }
}
