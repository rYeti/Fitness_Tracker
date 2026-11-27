using Npgsql;

namespace FitTracker.Api.Services;

/// <summary>Makes the database connection encrypted when nobody said otherwise (FF-SEC-029).</summary>
/// <remarks>
/// Npgsql's default is <c>SSL Mode=Prefer</c>: TLS if the server offers it, plaintext if it
/// doesn't, and nothing says which was used. Someone on the path can make the server look as
/// though it offers none. See docs/security-low-findings-data-chat-platform.md §6.
/// </remarks>
public static class DatabaseTls
{
    /// <summary>
    /// <paramref name="connectionString"/> with <c>SSL Mode=Require</c> added, unless it is for
    /// development, reaches the database on this machine (a socket or loopback, where there is
    /// no network to listen on), or names an SSL mode itself, which is then the owner's choice.
    /// </summary>
    /// <returns>The connection string to use, and whether it still allows plaintext over a
    /// network, which the caller logs.</returns>
    public static (string? ConnectionString, bool AllowsPlaintext) Enforce(string? connectionString, bool isDevelopment)
    {
        if (isDevelopment || string.IsNullOrWhiteSpace(connectionString)) return (connectionString, false);

        var settings = new NpgsqlConnectionStringBuilder(connectionString);
        if (IsThisMachine(settings.Host)) return (connectionString, false);

        // Keys lists what the string set, under Npgsql's own name for it whichever alias was
        // written; ContainsKey answers true for any keyword Npgsql knows.
        if (settings.Keys.Cast<string>().Contains("SSL Mode"))
        {
            return (connectionString, settings.SslMode is SslMode.Disable or SslMode.Allow or SslMode.Prefer);
        }

        settings.SslMode = SslMode.Require;
        return (settings.ConnectionString, false);
    }

    private static bool IsThisMachine(string? host) =>
        string.IsNullOrEmpty(host)
        || host.StartsWith('/') // a unix socket, as the Cloud SQL connector mounts
        || host is "localhost" or "127.0.0.1" or "::1";
}
