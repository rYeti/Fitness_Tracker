using System.Globalization;
using System.Threading.RateLimiting;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.RateLimiting;

/// <summary>Names of the rate-limit policies, so an attribute and a test can't disagree on one.</summary>
public static class RateLimitPolicies
{
    /// <summary>Login, register, forgot/reset password, change password, delete account: per address.</summary>
    public const string Auth = "auth";

    /// <summary>Refresh and logout, which need no sign-in: per address, and looser than <see cref="Auth"/>.</summary>
    public const string Refresh = "refresh";

    public const string Invite = "invite";
    public const string StripeWebhook = "webhook";
    public const string RevenueCatWebhook = "revenuecat-webhook";
}

/// <summary>
/// Every request-level limit, in one place. See docs/rate-limiting.md for what each is for and
/// the ceiling it really gives with more than one instance.
/// </summary>
public static class RateLimits
{
    public const string Error = "rate_limited";

    public static IServiceCollection AddForgeRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            options.OnRejected = async (context, cancellationToken) =>
            {
                context.Lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter);
                await WriteTooManyRequestsAsync(context.HttpContext.Response, retryAfter, Error, cancellationToken);
            };

            // Every request that isn't already under a policy of its own: per user once signed
            // in, per address before. A ceiling on what a stolen token or a runaway client can
            // do, sized so that sync's per-row DELETEs and the console's refetches never reach
            // it. UseRateLimiter runs after UseAuthentication, so the user is known here.
            options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(httpContext =>
            {
                var key = httpContext.User.TryGetUserId(out var userId)
                    ? "user:" + userId.ToString("N")
                    : "ip:" + ClientAddress.PartitionKey(httpContext);
                return RateLimitPartition.GetTokenBucketLimiter(key, _ => new TokenBucketRateLimiterOptions
                {
                    TokenLimit = 300,
                    TokensPerPeriod = 5,
                    ReplenishmentPeriod = TimeSpan.FromSeconds(1),
                    QueueLimit = 0,
                    AutoReplenishment = true,
                });
            });

            options.AddPolicy(RateLimitPolicies.Auth, httpContext =>
                PerAddress(httpContext, permitLimit: 5, TimeSpan.FromMinutes(1)));

            options.AddPolicy(RateLimitPolicies.Refresh, httpContext =>
                PerAddress(httpContext, permitLimit: 30, TimeSpan.FromMinutes(1)));

            options.AddPolicy(RateLimitPolicies.Invite, httpContext =>
                PerAddress(httpContext, permitLimit: 10, TimeSpan.FromMinutes(1)));

            // The Stripe webhook is anonymous, so it needs a ceiling — but a generous
            // one, partitioned globally rather than by address. Stripe retries in bursts
            // from its own address range, and throttling a legitimate retry means a
            // trainer's subscription change silently doesn't land.
            options.AddPolicy(RateLimitPolicies.StripeWebhook, _ =>
                Global("stripe-webhook", permitLimit: 300, TimeSpan.FromMinutes(1)));

            // Same shape as the Stripe webhook, but its own bucket: sharing one key would
            // silently pool RevenueCat's traffic into Stripe's.
            options.AddPolicy(RateLimitPolicies.RevenueCatWebhook, _ =>
                Global("revenuecat-webhook", permitLimit: 300, TimeSpan.FromMinutes(1)));
        });
        return services;
    }

    private static RateLimitPartition<string> PerAddress(HttpContext httpContext, int permitLimit, TimeSpan window) =>
        Global(ClientAddress.PartitionKey(httpContext), permitLimit, window);

    private static RateLimitPartition<string> Global(string key, int permitLimit, TimeSpan window) =>
        RateLimitPartition.GetFixedWindowLimiter(key, _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = permitLimit,
            Window = window,
            QueueLimit = 0,
        });

    /// <summary>
    /// The 429 every limit answers with, whether it is the rate limiter's or one counted in the
    /// database: a <c>Retry-After</c> header and <c>{ error, retryAfterSeconds }</c>, which is
    /// what the app reads to say how long to wait.
    /// </summary>
    public static IActionResult TooManyRequests(ControllerBase controller, TimeSpan retryAfter, string error = Error)
    {
        var seconds = Seconds(retryAfter);
        controller.Response.Headers.RetryAfter = seconds.ToString(CultureInfo.InvariantCulture);
        return controller.StatusCode(StatusCodes.Status429TooManyRequests, new { error, retryAfterSeconds = seconds });
    }

    public static Task WriteTooManyRequestsAsync(
        HttpResponse response, TimeSpan retryAfter, string error, CancellationToken cancellationToken)
    {
        var seconds = Seconds(retryAfter);
        response.StatusCode = StatusCodes.Status429TooManyRequests;
        response.Headers.RetryAfter = seconds.ToString(CultureInfo.InvariantCulture);
        return response.WriteAsJsonAsync(new { error, retryAfterSeconds = seconds }, cancellationToken);
    }

    /// <summary>Whole seconds, rounded up and never below 1: "0" would tell a client to retry at once.</summary>
    private static int Seconds(TimeSpan retryAfter) => Math.Max(1, (int)Math.Ceiling(retryAfter.TotalSeconds));
}
