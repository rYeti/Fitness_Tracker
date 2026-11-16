using System.Security.Claims;
using FitTracker.Api.Data;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace FitTracker.Api.Services;

/// <summary>
/// Ends access tokens early (FF-SEC-014). A token carries the <see cref="Models.User.SessionVersion"/>
/// its user had when it was issued; a password reset or change, an email change, a refresh
/// token presented twice and account deletion move the stored one on, and a token carrying
/// another number is refused from then on.
/// </summary>
/// <remarks>
/// The stored number is read at most once per user per <see cref="CacheFor"/> on each
/// instance, not once per request. The instance that ended the sessions knows at once
/// (<see cref="Remember"/>); another instance goes on accepting the old token until its copy
/// runs out, so "at once" is within half a minute. A token carrying a *newer* number than an
/// instance's copy is never refused on that copy's word: the instance reads again. See
/// docs/security-low-findings-auth.md.
/// </remarks>
public static class SessionVersions
{
    /// <summary>The claim an access token carries its session version in.</summary>
    public const string Claim = "sv";

    /// <summary>How long an instance trusts what it last read: the longest an ended session's
    /// token still works on an instance that didn't end it.</summary>
    public static readonly TimeSpan CacheFor = TimeSpan.FromSeconds(30);

    /// <summary><c>JwtBearerEvents.OnTokenValidated</c>: fails a token whose session has ended.
    /// The handler then answers 401 with the <c>WWW-Authenticate: Bearer</c> challenge, which
    /// is what tells the app the session is over (docs/auth-session-expiry.md).</summary>
    public static async Task ValidateAsync(TokenValidatedContext context)
    {
        var services = context.HttpContext.RequestServices;
        if (!await IsCurrentAsync(context.Principal, services.GetRequiredService<AppDbContext>(), services.GetRequiredService<IMemoryCache>()))
        {
            context.Fail("The session this token was issued for has ended.");
        }
    }

    /// <summary>Whether <paramref name="principal"/>'s token carries its user's current session
    /// version. False for a user who no longer exists.</summary>
    public static async Task<bool> IsCurrentAsync(ClaimsPrincipal? principal, AppDbContext db, IMemoryCache cache)
    {
        // No user in it: nothing to look up, and every controller answers that with 401.
        if (!principal.TryGetUserId(out var userId)) return true;

        var stored = await cache.GetOrCreateAsync(Key(userId), entry =>
        {
            entry.AbsoluteExpirationRelativeToNow = CacheFor;
            return ReadAsync(db, userId);
        });
        var carried = principal.SessionVersion();
        // A token newer than this instance's copy was issued after a bump this instance
        // hasn't heard of (the user's own new pair, from another instance). A signed token
        // can't carry a number the database never had, so read again rather than refuse it.
        if (stored is { } known && carried > known)
        {
            stored = await ReadAsync(db, userId);
            Remember(cache, userId, stored);
        }
        return stored == carried;
    }

    private static Task<int?> ReadAsync(AppDbContext db, Guid userId) =>
        db.Users.Where(u => u.Id == userId).Select(u => (int?)u.SessionVersion).FirstOrDefaultAsync();

    /// <summary>Tells this instance the user's new version (null: the account is gone)
    /// without waiting for its copy to run out.</summary>
    public static void Remember(IMemoryCache? cache, Guid userId, int? version) =>
        cache?.Set(Key(userId), version, CacheFor);

    private static string Key(Guid userId) => $"session-version:{userId}";
}
