namespace FitTracker.Api.Services.Interfaces;

public interface IEmailService
{
    Task SendPasswordResetEmailAsync(string toEmail, string resetLink);

    /// <summary>Sends a plain-text email. Throws if it could not be sent: a caller whose
    /// message records a legal declaration (the cancellation page) must know.</summary>
    Task SendTextAsync(string toEmail, string subject, string body);
}
