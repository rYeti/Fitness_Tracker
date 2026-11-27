namespace FitTracker.Api.Models;

/// <summary>
/// A link mailed to a user's address to prove it reaches them (issue #200). Opening the link
/// shows a page; only its button's POST sets <see cref="User.EmailConfirmedAt"/>, because mail
/// scanners open links. Only the token's hash is stored, as for <see cref="EmailChangeToken"/>.
/// Several may be live at once (each resend mints one), and the rows are also the resend
/// budget. See docs/email-confirmation-and-app-links.md §1.
/// </summary>
public class EmailConfirmationToken : ISingleUseToken
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public User User { get; set; } = null!;
    public string Token { get; set; } = string.Empty;
    public DateTime ExpiresAt { get; set; }
    public DateTime? UsedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
