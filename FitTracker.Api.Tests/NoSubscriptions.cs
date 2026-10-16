using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Tests;

/// <summary>For tests that delete an account and are about something else: there is no
/// Stripe or RevenueCat to tell. <see cref="LegalComplianceTests"/> covers the ordering.</summary>
internal sealed class NoSubscriptions : ISubscriptionCanceller
{
    public List<Guid> Cancelled { get; } = [];
    public Exception? Throw { get; init; }

    public Task CancelAllAsync(Guid userId)
    {
        if (Throw != null) throw Throw;
        Cancelled.Add(userId);
        return Task.CompletedTask;
    }
}
