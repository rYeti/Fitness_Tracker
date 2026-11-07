namespace FitTracker.Api.Services.Interfaces;

/// <summary>Ends what an account pays for, outside this database, before the account is
/// deleted. Its own interface so account deletion can be tested without Stripe.</summary>
public interface ISubscriptionCanceller
{
    /// <summary>Deletes the user's Stripe customer, which cancels any subscription at once,
    /// cancels any Pro bought on the web (RevenueCat Billing), and asks RevenueCat to forget
    /// them. Throws if a subscription could not be ended (a <see cref="Stripe.StripeException"/>
    /// or a <see cref="SubscriptionNotCancelledException"/>): the caller must then keep the
    /// account, so the deletion can be retried rather than leave a subscription billing someone
    /// with no account.</summary>
    Task CancelAllAsync(Guid userId);
}

/// <summary>A subscription sold through RevenueCat Billing could not be cancelled, so the
/// account must not be deleted yet. docs/web-pro-billing.md.</summary>
public class SubscriptionNotCancelledException(string message, Exception? inner = null)
    : Exception(message, inner);
