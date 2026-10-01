using System.IO.Compression;
using Microsoft.AspNetCore.ResponseCompression;

namespace FitTracker.Api.Services;

/// <summary>
/// Compresses what the API sends — the changes feed, the exercise catalogue, everything
/// JSON — for clients that accept it.
/// </summary>
/// <remarks>
/// <para>
/// Nothing was compressed before. The catalogue went to phones as 770 KB of JSON that
/// gzips to about a fifth of that, and a phone stuck on a pull with no cursor downloaded
/// it, and the whole account beside it, on every app open (docs/mobile-data-usage.md).
/// The app's HTTP client asks for gzip on its own, so nothing on the device changes.
/// </para>
/// <para>
/// <c>/api/auth</c> is left alone. Compressing a secret beside text an attacker can
/// influence leaks the secret through the length of what is sent (BREACH); the auth
/// answers carry tokens, and are small enough that compressing them saves nothing. The
/// default MIME list covers JSON and leaves out <c>text/event-stream</c>, and a WebSocket
/// is not a response body, so SignalR is untouched.
/// </para>
/// </remarks>
public static class ApiResponseCompression
{
    public static IServiceCollection AddApiResponseCompression(this IServiceCollection services)
    {
        services.AddResponseCompression(options =>
        {
            // Every request reaches Cloud Run over HTTPS; off, nothing would be compressed.
            options.EnableForHttps = true;
            options.Providers.Add<BrotliCompressionProvider>();
            options.Providers.Add<GzipCompressionProvider>();
        });
        // Fastest: most of the saving at a fraction of the CPU, on every request.
        services.Configure<BrotliCompressionProviderOptions>(o => o.Level = CompressionLevel.Fastest);
        services.Configure<GzipCompressionProviderOptions>(o => o.Level = CompressionLevel.Fastest);
        return services;
    }

    public static IApplicationBuilder UseApiResponseCompression(this IApplicationBuilder app) =>
        app.UseWhen(
            // StartsWithSegments ignores case: the route is api/[controller], i.e. /api/Auth.
            context => !context.Request.Path.StartsWithSegments("/api/auth"),
            branch => branch.UseResponseCompression());
}
