namespace FitTracker.Api.Models;

/// <summary>
/// One counted attempt against a per-account limit (<c>AccountThrottle</c>): a failed login, a
/// password-reset request, a wrong password on a signed-in endpoint. A row is only ever added
/// and, once past its window, swept away.
/// </summary>
/// <remarks>
/// In the database rather than in memory because these limits are the ones an attacker
/// spreading requests across many addresses runs into, and a count held per instance is
/// multiplied by the instance count and reset by every deploy. See docs/rate-limiting.md.
/// </remarks>
public class AuthThrottleEvent
{
    public long Id { get; set; }

    /// <summary>Which limit this attempt counts against, one of <see cref="AuthThrottleKinds"/>.</summary>
    public string Kind { get; set; } = null!;

    /// <summary>
    /// What the limit is keyed on, hashed: the SHA-256 of the trimmed, lower-cased identifier.
    /// Never the text itself, because people type their password into the username field and
    /// a failed login is exactly when they do.
    /// </summary>
    public string Key { get; set; } = null!;

    public DateTime At { get; set; }
}

public static class AuthThrottleKinds
{
    public const string LoginFailure = "login-failure";
    public const string PasswordReset = "password-reset";
    public const string PasswordCheckFailure = "password-check-failure";
}
