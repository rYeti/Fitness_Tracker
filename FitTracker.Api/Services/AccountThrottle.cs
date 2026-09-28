using System.Security.Cryptography;
using System.Text;
using FitTracker.Api.Data;
using FitTracker.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Services;

/// <summary>
/// The limits keyed on an account rather than an address: what stops a caller who spreads
/// requests across many addresses, which the per-address limits cannot see.
/// </summary>
/// <remarks>
/// Counted in Postgres (<see cref="AuthThrottleEvent"/>) so each is exact across every Cloud
/// Run instance and survives a deploy. Each method answers with how long to wait, or null when
/// the attempt may go ahead. Check-then-insert, not serialised: attempts racing each other can
/// slip a few past a limit, which the per-address limit bounds and which is not worth a lock on
/// every login.
/// <para>
/// The cost of an account limit is that someone who knows a username can lock its owner out of
/// password login for <see cref="LoginWindow"/> by failing on purpose. Only failures count and
/// the window is short, so it is a nuisance rather than a lockout that has to be lifted, and
/// the owner can still reset their password. See docs/rate-limiting.md.
/// </para>
/// </remarks>
public class AccountThrottle(AppDbContext db, TimeProvider clock)
{
    public const int LoginFailureLimit = 10;
    public static readonly TimeSpan LoginWindow = TimeSpan.FromMinutes(15);

    public const int PasswordResetLimit = 3;
    public static readonly TimeSpan PasswordResetWindow = TimeSpan.FromHours(1);

    public const int PasswordCheckFailureLimit = 5;
    public static readonly TimeSpan PasswordCheckWindow = TimeSpan.FromMinutes(15);

    /// <summary>The longest window above: nothing older than this is ever counted.</summary>
    public static readonly TimeSpan LongestWindow = PasswordResetWindow;

    private readonly AppDbContext _db = db;
    private readonly TimeProvider _clock = clock;

    private DateTime Now => _clock.GetUtcNow().UtcDateTime;

    /// <summary>How long a login for <paramref name="username"/> is refused, or null.</summary>
    /// <remarks>Keyed on the name as typed whether or not an account has it, so the answer
    /// tells a caller nothing about which accounts exist.</remarks>
    public Task<TimeSpan?> LoginBlockedForAsync(string username) =>
        BlockedForAsync(AuthThrottleKinds.LoginFailure, username, LoginFailureLimit, LoginWindow);

    public Task RecordLoginFailureAsync(string username) =>
        RecordAsync(AuthThrottleKinds.LoginFailure, username);

    /// <summary>
    /// Counts a password-reset request for <paramref name="email"/> and returns null, or, when
    /// it already has <see cref="PasswordResetLimit"/> in the window, how long to wait and
    /// counts nothing. Counted whether or not the address has an account.
    /// </summary>
    public async Task<TimeSpan?> TryRecordPasswordResetAsync(string email)
    {
        var blocked = await BlockedForAsync(AuthThrottleKinds.PasswordReset, email, PasswordResetLimit, PasswordResetWindow);
        if (blocked != null) return blocked;
        await RecordAsync(AuthThrottleKinds.PasswordReset, email);
        return null;
    }

    /// <summary>How long a signed-in endpoint that checks the password is refused for this user,
    /// or null. Change-password and delete-account share one budget.</summary>
    public Task<TimeSpan?> PasswordCheckBlockedForAsync(Guid userId) =>
        BlockedForAsync(AuthThrottleKinds.PasswordCheckFailure, userId.ToString("N"), PasswordCheckFailureLimit, PasswordCheckWindow);

    public Task RecordPasswordCheckFailureAsync(Guid userId) =>
        RecordAsync(AuthThrottleKinds.PasswordCheckFailure, userId.ToString("N"));

    /// <summary>Deletes every attempt too old to count. Returns how many.</summary>
    public Task<int> PruneAsync(CancellationToken cancellationToken = default)
    {
        var cutoff = Now - LongestWindow;
        return _db.AuthThrottleEvents.Where(e => e.At < cutoff).ExecuteDeleteAsync(cancellationToken);
    }

    private async Task<TimeSpan?> BlockedForAsync(string kind, string identifier, int limit, TimeSpan window)
    {
        var key = KeyFor(identifier);
        var now = Now;
        var since = now - window;

        var attempts = await _db.AuthThrottleEvents
            .Where(e => e.Kind == kind && e.Key == key && e.At > since)
            .OrderBy(e => e.At)
            .Select(e => e.At)
            .ToListAsync();
        if (attempts.Count < limit) return null;

        // Blocked until enough of the counted attempts have aged out to get under the limit.
        var expiring = attempts[attempts.Count - limit];
        var wait = expiring + window - now;
        return wait > TimeSpan.Zero ? wait : TimeSpan.FromSeconds(1);
    }

    private async Task RecordAsync(string kind, string identifier)
    {
        _db.AuthThrottleEvents.Add(new AuthThrottleEvent { Kind = kind, Key = KeyFor(identifier), At = Now });
        await _db.SaveChangesAsync();
    }

    /// <summary>The hashed, normalised key: case and surrounding spaces don't make a new bucket.</summary>
    public static string KeyFor(string? identifier) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes((identifier ?? "").Trim().ToLowerInvariant())));
}
