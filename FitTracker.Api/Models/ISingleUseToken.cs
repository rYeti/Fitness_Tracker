using System.Linq.Expressions;

namespace FitTracker.Api.Models;

/// <summary>
/// A link mailed to a user that works once and for a while: a password reset, an email change,
/// an address confirmation. Refresh tokens are not one; they rotate and are spent by a
/// conditional update (docs/security-low-findings-auth.md §3).
/// </summary>
public interface ISingleUseToken
{
    DateTime ExpiresAt { get; }
    DateTime? UsedAt { get; }
}

public static class SingleUseTokens
{
    /// <summary>Never used and not yet expired; a token expiring this instant is spent. The one
    /// definition, for queries (EF translates it, <c>DateTime.UtcNow</c> included) and, through
    /// <see cref="IsRedeemable"/>, for a row already read.</summary>
    public static Expression<Func<T, bool>> Redeemable<T>() where T : ISingleUseToken =>
        t => t.UsedAt == null && t.ExpiresAt > DateTime.UtcNow;

    private static readonly Func<ISingleUseToken, bool> RedeemableNow = Redeemable<ISingleUseToken>().Compile();

    public static bool IsRedeemable(this ISingleUseToken token) => RedeemableNow(token);
}
