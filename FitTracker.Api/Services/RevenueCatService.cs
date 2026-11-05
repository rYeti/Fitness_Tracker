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
    IHttpClientFactory httpClients,
    IConfiguration configuration,
    ILogger<RevenueCatService> logger) : IRevenueCatService
{
    private readonly IRevenueCatSubscriptionRepository _repository = repository;
    private readonly IUserRepository _userRepository = userRepository;
    private readonly RevenueCatStateMachine _stateMachine = stateMachine;
    private readonly IHttpClientFactory _httpClients = httpClients;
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

    /// <inheritdoc/>
    public async Task<bool> RefreshFromStoreAsync(Guid userId)
    {
        var key = _configuration["RevenueCat:SecretApiKey"];
        if (string.IsNullOrWhiteSpace(key))
        {
            _logger.LogWarning("RevenueCat:SecretApiKey is not set; can't look up account {UserId}.", userId);
            return false;
        }

        RevenueCatSnapshot snapshot;
        try
        {
            // Shorter than the app's own 10 s, so it hears this answer rather than its timeout.
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(8));
            // shortcut: asks by user id only, so a username-keyed customer never aliased to it
            // (no sign-in since 1.0.2+23) isn't found; an event or re-grant still heals them. Asking
            // by username too would create a RevenueCat customer named after it, because this GET
            // creates an unknown id.
            using var request = new HttpRequestMessage(HttpMethod.Get,
                $"https://api.revenuecat.com/v1/subscribers/{userId}");
            request.Headers.Authorization = new("Bearer", key);
            using var response = await _httpClients.CreateClient().SendAsync(request, timeout.Token);
            if (!response.IsSuccessStatusCode)
            {
                _logger.LogWarning("RevenueCat answered {Status} looking up account {UserId}.",
                    (int)response.StatusCode, userId);
                return false;
            }

            await using var body = await response.Content.ReadAsStreamAsync(timeout.Token);
            using var doc = await JsonDocument.ParseAsync(body, cancellationToken: timeout.Token);
            var entitlements = doc.RootElement.GetProperty("subscriber").GetProperty("entitlements");

            // Nothing to write, and not a reason to clear a row: only events take Pro away, so a
            // lookup can't revoke it by mistake.
            if (!entitlements.TryGetProperty(EntitlementId, out var entitlement)) return true;

            snapshot = new RevenueCatSnapshot(userId, ExpiryOf(entitlement), DateTime.UtcNow);
        }
        catch (Exception ex) when (ex is HttpRequestException or OperationCanceledException
            or JsonException or FormatException or KeyNotFoundException or InvalidOperationException)
        {
            _logger.LogWarning(ex, "Could not read RevenueCat's answer for account {UserId}.", userId);
            return false;
        }

        var subscription = await _repository.GetOrCreateAsync(userId);
        if (_stateMachine.Apply(subscription, snapshot))
        {
            await _repository.SaveAsync(subscription);
        }
        return true;
    }

    /// <summary>When an entitlement in a customer lookup ends. No <c>expires_date</c> means it
    /// never does (a lifetime purchase or grant); a billing grace period runs past it.</summary>
    private static DateTime? ExpiryOf(JsonElement entitlement)
    {
        var expires = DateOf(entitlement, "expires_date");
        var grace = DateOf(entitlement, "grace_period_expires_date");
        return expires == null || grace == null || expires > grace ? expires : grace;
    }

    private static DateTime? DateOf(JsonElement obj, string property) =>
        obj.TryGetProperty(property, out var value) && value.ValueKind != JsonValueKind.Null
            ? value.GetDateTimeOffset().UtcDateTime
            : null;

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
        var userId = await ResolveUserIdAsync(appUserId)
            ?? await ResolveUserIdAsync(GetString(evt, "original_app_user_id"));

        if (userId == null && evt.TryGetProperty("aliases", out var aliasesProp)
            && aliasesProp.ValueKind == JsonValueKind.Array)
        {
            foreach (var alias in aliasesProp.EnumerateArray())
            {
                userId = await ResolveUserIdAsync(
                    alias.ValueKind == JsonValueKind.String ? alias.GetString() : null);
                if (userId != null) break;
            }
        }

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

    /// <summary>Resolves a RevenueCat customer identifier to a real user's
    /// id, or null if it doesn't name one. Tried as a server user id first
    /// (the current client's <c>appUserID</c>, per
    /// <c>AccessProvider.initialize</c>), then as a username (what every
    /// RevenueCat customer created before that fix still carries as its
    /// <c>app_user_id</c>, and can never be renamed to match) — never
    /// guessed, always confirmed to name a real, still-existing user, so a
    /// well-formed but stale or unrelated id can't reach
    /// <see cref="IRevenueCatSubscriptionRepository.GetOrCreateAsync"/> and
    /// fail there on the foreign key instead.</summary>
    private async Task<Guid?> ResolveUserIdAsync(string? candidateId)
    {
        if (string.IsNullOrWhiteSpace(candidateId)) return null;

        if (Guid.TryParse(candidateId, out var parsedId))
        {
            var userById = await _userRepository.GetUserByIdAsync(parsedId);
            return userById?.Id;
        }

        var userByUsername = await _userRepository.GetUserByUsernameAsync(candidateId);
        return userByUsername?.Id;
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
