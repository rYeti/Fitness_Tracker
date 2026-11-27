namespace FitTracker.Api.Services.Interfaces;

/// <summary>Handles inbound RevenueCat webhook events and answers whether a
/// user currently holds the app-store premium entitlement.</summary>
public interface IRevenueCatService
{
    /// <summary>Verifies <paramref name="authHeader"/> against the configured
    /// shared secret, parses <paramref name="payload"/>, and applies it.
    /// Throws <see cref="UnauthorizedAccessException"/> on a bad or missing
    /// header — the only authentication this endpoint has, since anyone can
    /// POST to it.</summary>
    Task HandleWebhookAsync(string payload, string? authHeader);

    /// <summary>Whether this user currently holds the RevenueCat premium
    /// entitlement. Independent of <see cref="ITrainerClientService.DerivesProAsync"/> —
    /// see docs/revenuecat-self-managed-pins.md for why the two are siblings,
    /// not merged.</summary>
    Task<bool> IsEntitledAsync(Guid userId);

    /// <summary>Asks RevenueCat directly about this user's entitlement and records the answer,
    /// for a customer whose webhook events never landed. Returns false when RevenueCat couldn't
    /// be asked, which says nothing about whether they hold it. Only on the user's request, never
    /// on a routine read: the lookup creates a RevenueCat customer for an unknown id. See
    /// docs/revenuecat-self-managed-pins.md.</summary>
    Task<bool> RefreshFromStoreAsync(Guid userId);
}
