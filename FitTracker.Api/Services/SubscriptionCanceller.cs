using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;
using Stripe;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ISubscriptionCanceller"/> and docs/legal-compliance-eu-de.md §8d.</summary>
public class SubscriptionCanceller(
    ITrainerLicenceRepository licences,
    IUserRepository users,
    IHttpClientFactory httpClients,
    IConfiguration configuration,
    ILogger<SubscriptionCanceller> logger) : ISubscriptionCanceller
{
    public async Task CancelAllAsync(Guid userId)
    {
        var customerId = (await licences.GetByTrainerAsync(userId))?.StripeCustomerId;
        if (customerId != null)
        {
            try
            {
                // Deleting the customer cancels every subscription immediately and drops the saved
                // card. Stripe keeps the invoices, which the 8-year retention needs (§8c).
                await new CustomerService().DeleteAsync(customerId);
            }
            catch (StripeException ex) when (ex.StripeError?.Code == "resource_missing")
            {
                // Already gone: a retry after a deletion that failed further on.
            }
        }

        await ForgetRevenueCatCustomerAsync(userId);
    }

    /// <summary>The store subscription itself can only be cancelled by the user in the store;
    /// this removes RevenueCat's copy of their purchase history. Never fails the deletion:
    /// nothing is billed through it.</summary>
    private async Task ForgetRevenueCatCustomerAsync(Guid userId)
    {
        var key = configuration["RevenueCat:SecretApiKey"];
        if (string.IsNullOrWhiteSpace(key))
        {
            logger.LogWarning("RevenueCat:SecretApiKey is not set; account {UserId} stays in RevenueCat.", userId);
            return;
        }

        // Customers created before the app sent the user id carry the username instead
        // (docs/revenuecat-self-managed-pins.md), so both are asked for.
        var username = (await users.GetUserByIdAsync(userId))?.UserName;
        var http = httpClients.CreateClient();
        foreach (var appUserId in new[] { userId.ToString(), username })
        {
            if (string.IsNullOrEmpty(appUserId)) continue;
            try
            {
                using var request = new HttpRequestMessage(HttpMethod.Delete,
                    $"https://api.revenuecat.com/v1/subscribers/{Uri.EscapeDataString(appUserId)}");
                request.Headers.Authorization = new("Bearer", key);
                using var response = await http.SendAsync(request);
                if (!response.IsSuccessStatusCode && response.StatusCode != System.Net.HttpStatusCode.NotFound)
                {
                    logger.LogWarning("RevenueCat answered {Status} deleting a customer of account {UserId}.",
                        (int)response.StatusCode, userId);
                }
            }
            catch (HttpRequestException ex)
            {
                logger.LogWarning(ex, "Could not reach RevenueCat to delete a customer of account {UserId}.", userId);
            }
        }
    }
}
