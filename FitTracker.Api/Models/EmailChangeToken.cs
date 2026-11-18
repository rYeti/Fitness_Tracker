namespace FitTracker.Api.Models;

/// <summary>
/// A requested change of a user's email address, waiting for the new address to confirm it.
/// The address is a credential (password reset mails it), so it changes only once the new
/// mailbox has proved it is reachable, and the old one has been told. Only the token's hash
/// is stored, as for <see cref="PasswordResetToken"/>. See docs/security-medium-findings.md
/// (FF-SEC-005).
/// </summary>
public class EmailChangeToken : ISingleUseToken
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public User User { get; set; } = null!;
    public string NewEmail { get; set; } = string.Empty;
    public string Token { get; set; } = string.Empty;
    public DateTime ExpiresAt { get; set; }
    public DateTime? UsedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
