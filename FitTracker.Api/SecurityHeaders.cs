namespace FitTracker.Api;

/// <summary>Response headers every API answer carries (Art. 32 GDPR; docs/legal-compliance-eu-de.md §10).</summary>
public static class SecurityHeaders
{
    /// <summary>Adds HSTS, <c>nosniff</c>, <c>Referrer-Policy</c> and a framing ban to every response.</summary>
    /// <remarks>
    /// HSTS is written here rather than with <c>UseHsts()</c>: that middleware only acts on
    /// requests it sees as HTTPS, and behind Cloud Run the container listens on plain HTTP
    /// (TLS ends at Google's front end, and <see cref="ClientAddress"/> forwards only the
    /// client's address, not the scheme), so it would send nothing. Browsers ignore the header over plain HTTP anyway, so
    /// sending it always is harmless in development.
    /// </remarks>
    public static IApplicationBuilder UseSecurityHeaders(this IApplicationBuilder app) =>
        app.Use(async (context, next) =>
        {
            context.Response.OnStarting(() =>
            {
                var headers = context.Response.Headers;
                headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains";
                headers["X-Content-Type-Options"] = "nosniff";
                headers["Referrer-Policy"] = "no-referrer";
                headers["Content-Security-Policy"] = "frame-ancestors 'none'";
                return Task.CompletedTask;
            });
            await next();
        });
}
