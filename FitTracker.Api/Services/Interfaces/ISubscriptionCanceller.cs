namespace FitTracker.Api.Services.Interfaces;

/// <summary>Ends what an account pays for, outside this database, before the account is
/// deleted. Its own interface so account deletion can be tested without Stripe.</summary>
public interface ISubscriptionCanceller
{
    /// <summary>Deletes the user's Stripe customer, which cancels any subscription at once,
    /// and asks RevenueCat to forget them. Throws if Stripe could not be told: the caller
    /// must then keep the account, so the deletion can be retried rather than leave a
    /// subscription billing someone with no account.</summary>
    Task CancelAllAsync(Guid userId);
}
