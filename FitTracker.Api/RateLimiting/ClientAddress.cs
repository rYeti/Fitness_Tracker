using System.Net;
using System.Net.Sockets;
using Microsoft.AspNetCore.HttpOverrides;

namespace FitTracker.Api.RateLimiting;

/// <summary>
/// Who a request is from, for the limits that are keyed on a network address.
/// See docs/rate-limiting.md.
/// </summary>
public static class ClientAddress
{
    /// <summary>
    /// Whether this process runs behind Cloud Run's front end. Cloud Run sets
    /// <c>K_SERVICE</c> on every service; nothing else here does.
    /// </summary>
    public static bool IsBehindCloudRun(IConfiguration configuration) =>
        !string.IsNullOrWhiteSpace(configuration["K_SERVICE"]);

    /// <summary>
    /// Makes <see cref="ConnectionInfo.RemoteIpAddress"/> the caller's address instead of the
    /// front end's.
    /// </summary>
    /// <remarks>
    /// On Cloud Run the socket's peer is always Google's front end, so every limit keyed on it
    /// was one bucket for the whole app. The caller is in <c>X-Forwarded-For</c>, and the
    /// front end <em>appends</em> the address it saw to whatever the caller sent. With
    /// <see cref="ForwardedHeadersOptions.ForwardLimit"/> of 1 the middleware reads the last
    /// entry only, the one Google wrote; a client that puts its own entries in front of it
    /// changes nothing. Reading the first entry, the usual default elsewhere, would let a
    /// caller pick its own bucket. If a load balancer is ever put in front of Cloud Run it
    /// appends too, and the right limit becomes 2.
    /// <para>
    /// Known proxies are cleared because Google's front-end addresses aren't published and
    /// change. That is only safe where nothing but the front end can reach the process, which
    /// is why this is applied only when <see cref="IsBehindCloudRun"/>: run locally, nothing
    /// strips the header and trusting it would let any caller choose its bucket.
    /// </para>
    /// </remarks>
    public static IServiceCollection AddClientAddressFromForwardedHeaders(this IServiceCollection services) =>
        services.Configure<ForwardedHeadersOptions>(options =>
        {
            options.ForwardedHeaders = Microsoft.AspNetCore.HttpOverrides.ForwardedHeaders.XForwardedFor;
            options.ForwardLimit = 1;
            options.KnownProxies.Clear();
            options.KnownNetworks.Clear();
        });

    /// <summary>The key of the bucket a request's address belongs to.</summary>
    /// <remarks>
    /// An IPv4-mapped IPv6 address is the same host as its IPv4 form. Any other IPv6 address is
    /// keyed by its /64: a device is normally given a whole /64, so keying on the full address
    /// lets it start a new bucket by changing its own.
    /// </remarks>
    public static string PartitionKey(HttpContext httpContext) =>
        PartitionKey(httpContext.Connection.RemoteIpAddress);

    public static string PartitionKey(IPAddress? address)
    {
        if (address is null) return "unknown";
        if (address.IsIPv4MappedToIPv6) address = address.MapToIPv4();
        if (address.AddressFamily != AddressFamily.InterNetworkV6) return address.ToString();

        var bytes = address.GetAddressBytes();
        Array.Clear(bytes, 8, 8);
        return new IPAddress(bytes).ToString() + "/64";
    }
}
