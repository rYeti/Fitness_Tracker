using System.Threading.RateLimiting;
using Microsoft.AspNetCore.HttpOverrides;

namespace FitTracker.Api;

/// <summary>
/// Where a request really came from, for the per-IP rate limits. See
/// docs/security-rate-limits-and-dotnet10.md.
/// </summary>
public static class ClientAddress
{
    /// <summary>
    /// Sets <c>Connection.RemoteIpAddress</c> to the client Google's front end saw, on Cloud Run only.
    /// </summary>
    /// <remarks>
    /// Behind Cloud Run every request reaches the container from Google's front end, so without
    /// this the per-IP limits are one bucket for everyone. The front end appends the address it
    /// saw to <c>X-Forwarded-For</c>, so only the last entry is believed (<c>ForwardLimit = 1</c>);
    /// anything earlier was written by the client. Off Cloud Run there is no such proxy and the
    /// header is ignored, or a client could pick its own bucket.
    /// </remarks>
    public static IApplicationBuilder UseCloudRunClientAddress(this IApplicationBuilder app, bool onCloudRun) =>
        onCloudRun ? app.UseForwardedHeaders(CloudRunOptions()) : app;

    /// <summary>True when Cloud Run started this process (it always sets <c>K_SERVICE</c>).</summary>
    public static bool OnCloudRun => !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("K_SERVICE"));

    private static ForwardedHeadersOptions CloudRunOptions()
    {
        // Only the address: X-Forwarded-Proto would change what UseHttpsRedirection does.
        var options = new ForwardedHeadersOptions
        {
            ForwardedHeaders = ForwardedHeaders.XForwardedFor,
            ForwardLimit = 1,
        };
        // The front end's addresses aren't published, and only it can reach the container.
        options.KnownIPNetworks.Clear();
        options.KnownProxies.Clear();
        return options;
    }
}

/// <summary>
/// A login budget per username, on top of the per-IP <c>auth</c> policy, so an attack
/// spread over many addresses still gets ten guesses per account per quarter hour.
/// </summary>
/// <remarks>
/// Checked in <c>AuthController.Login</c>, not as a rate-limit policy: a policy's partition is
/// chosen before model binding and can't read the username from the body.
/// shortcut: in memory, so each Cloud Run instance has its own budget; move to a shared store
/// if the API ever runs more than a few instances.
/// </remarks>
public sealed class LoginAttemptLimiter
{
    private readonly PartitionedRateLimiter<string> _limiter =
        PartitionedRateLimiter.Create<string, string>(username =>
            RateLimitPartition.GetFixedWindowLimiter(username, _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = 10,
                Window = TimeSpan.FromMinutes(15),
                QueueLimit = 0,
            }));

    /// <summary>Takes one attempt from <paramref name="username"/>'s budget; false when it is spent.</summary>
    public bool TryAcquire(string username)
    {
        using var lease = _limiter.AttemptAcquire(username);
        return lease.IsAcquired;
    }
}
