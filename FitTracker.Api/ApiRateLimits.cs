using System.Threading.RateLimiting;
using Microsoft.AspNetCore.HttpOverrides;

namespace FitTracker.Api;

/// <summary>The API's rate-limit policies, in one place so a test server can run the real ones.</summary>
public static class ApiRateLimits
{
    // Throttles brute-force-able endpoints (login/register/password-reset/invite-join)
    // by client IP — on Cloud Run, the address UseClientAddressFromCloudRun reads. Fixed-window is sufficient here — these are abuse guards, not
    // precision traffic shaping.
    public static IServiceCollection AddApiRateLimits(this IServiceCollection services) =>
        services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

            options.AddPolicy("auth", httpContext =>
                RateLimitPartition.GetFixedWindowLimiter(
                    partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                    factory: _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 5,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0
                    }));

            options.AddPolicy("invite", httpContext =>
                RateLimitPartition.GetFixedWindowLimiter(
                    partitionKey: httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                    factory: _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 10,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0
                    }));

            // The Stripe webhook is anonymous, so it needs a ceiling — but a generous
            // one, partitioned globally rather than by IP. Stripe retries in bursts
            // from its own address range, and throttling a legitimate retry means a
            // trainer's subscription change silently doesn't land.
            options.AddPolicy("webhook", _ =>
                RateLimitPartition.GetFixedWindowLimiter(
                    partitionKey: "stripe-webhook",
                    factory: _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 300,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0
                    }));

            // Same generous, anonymous-webhook shape as "webhook" above, but its own
            // policy rather than shared: that one's partition key is hardcoded to
            // "stripe-webhook", and reusing it would silently pool RevenueCat's
            // traffic into Stripe's bucket.
            options.AddPolicy("revenuecat-webhook", _ =>
                RateLimitPartition.GetFixedWindowLimiter(
                    partitionKey: "revenuecat-webhook",
                    factory: _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 300,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0
                    }));
        });

    /// <summary>Whether this process is a Cloud Run service. Cloud Run sets <c>K_SERVICE</c>.</summary>
    public static bool IsOnCloudRun => !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("K_SERVICE"));

    /// <summary>Makes <c>Connection.RemoteIpAddress</c> the client's address rather than the
    /// address of Cloud Run's front end, which every request reaches the container from.</summary>
    /// <remarks>
    /// Only the last <c>X-Forwarded-For</c> entry is read (<c>ForwardLimit = 1</c>): Google's
    /// front end appends the address it accepted the connection from to whatever the client
    /// sent, so that entry is Google's and everything before it is the client's own claim. Any
    /// peer is trusted to have written it (the known-proxy lists are cleared) because on Cloud
    /// Run nothing but the front end can reach the container. Off Cloud Run that is not true —
    /// whoever connects could write the header — so <c>Program.cs</c> calls this only when
    /// <see cref="IsOnCloudRun"/>. See docs/security-limits-and-billing.md.
    /// </remarks>
    public static IApplicationBuilder UseClientAddressFromCloudRun(this IApplicationBuilder app)
    {
        var options = new ForwardedHeadersOptions
        {
            ForwardedHeaders = ForwardedHeaders.XForwardedFor,
            ForwardLimit = 1,
        };
        options.KnownNetworks.Clear();
        options.KnownProxies.Clear();
        return app.UseForwardedHeaders(options);
    }
}
