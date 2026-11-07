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

        // Before forgetting the customer: RevenueCat Billing keeps charging a deleted customer's
        // card, and once forgotten nobody could find the subscription to stop it.
        await CancelWebSubscriptionsAsync(userId);
        await ForgetRevenueCatCustomerAsync(userId);
    }

    /// <summary>Cancels every Pro subscription bought on the web, which RevenueCat Billing
    /// charges through Stripe on ForgeForm's behalf. A store subscription (Google Play) is
    /// left alone: only the user can cancel it, in the store. Throws when one can't be
    /// cancelled, and when the web sells Pro but the keys to cancel it aren't configured.
    /// docs/web-pro-billing.md section 4.</summary>
    private async Task CancelWebSubscriptionsAsync(Guid userId)
    {
        // Nothing is sold on the web without a purchase link, so nothing can be billing there.
        if (string.IsNullOrWhiteSpace(configuration["RevenueCat:WebPurchaseLink"])) return;

        var key = configuration["RevenueCat:V2SecretApiKey"];
        var project = configuration["RevenueCat:ProjectId"];
        if (string.IsNullOrWhiteSpace(key) || string.IsNullOrWhiteSpace(project))
        {
            throw new SubscriptionNotCancelledException(
                "Pro is sold on the web, but RevenueCat:V2SecretApiKey or RevenueCat:ProjectId is not set.");
        }

        var http = httpClients.CreateClient();
        var root = $"https://api.revenuecat.com/v2/projects/{Uri.EscapeDataString(project)}";
        // Web purchases are always made under the user id (the purchase link is built with it).
        string? next = $"{root}/customers/{Uri.EscapeDataString(userId.ToString())}/subscriptions?limit=100";
        while (next != null)
        {
            using var page = await SendAsync(http, HttpMethod.Get, next, key);
            var body = await page.Content.ReadAsStringAsync();
            if (page.StatusCode == System.Net.HttpStatusCode.NotFound && ErrorType(body) == "resource_missing")
            {
                return; // Never bought anything from RevenueCat: no customer, nothing billing.
            }
            if (!page.IsSuccessStatusCode)
            {
                throw new SubscriptionNotCancelledException(
                    $"RevenueCat answered {(int)page.StatusCode} listing the subscriptions of account {userId}.");
            }

            using var json = System.Text.Json.JsonDocument.Parse(body);
            foreach (var sub in json.RootElement.GetProperty("items").EnumerateArray())
            {
                if (sub.GetProperty("store").GetString() != "rc_billing") continue;
                // Already set to end, or ended: nothing will be charged again.
                if (sub.GetProperty("auto_renewal_status").GetString() == "will_not_renew") continue;
                if (sub.GetProperty("status").GetString() == "expired") continue;

                var id = sub.GetProperty("id").GetString();
                using var cancelled = await SendAsync(http, HttpMethod.Post,
                    $"{root}/subscriptions/{Uri.EscapeDataString(id!)}/actions/cancel", key);
                if (!cancelled.IsSuccessStatusCode)
                {
                    throw new SubscriptionNotCancelledException(
                        $"RevenueCat answered {(int)cancelled.StatusCode} cancelling web subscription {id} of account {userId}.");
                }
            }

            next = json.RootElement.TryGetProperty("next_page", out var more) && more.ValueKind == System.Text.Json.JsonValueKind.String
                ? $"https://api.revenuecat.com{more.GetString()}"
                : null;
        }
    }

    private static async Task<HttpResponseMessage> SendAsync(HttpClient http, HttpMethod method, string url, string key)
    {
        using var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new("Bearer", key);
        try
        {
            return await http.SendAsync(request);
        }
        catch (HttpRequestException ex)
        {
            throw new SubscriptionNotCancelledException("Could not reach RevenueCat to cancel a web subscription.", ex);
        }
    }

    private static string? ErrorType(string body)
    {
        try
        {
            using var json = System.Text.Json.JsonDocument.Parse(body);
            return json.RootElement.TryGetProperty("type", out var type) ? type.GetString() : null;
        }
        catch (System.Text.Json.JsonException)
        {
            return null; // A 404 without RevenueCat's error body is a wrong address, not a missing customer.
        }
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
