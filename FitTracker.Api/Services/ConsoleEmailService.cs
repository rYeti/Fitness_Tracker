using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

public class ConsoleEmailService : IEmailService
{
    public Task SendPasswordResetEmailAsync(string toEmail, string resetLink)
    {
        Console.WriteLine($"[PASSWORD RESET] To: {toEmail} | Link: {resetLink}");
        return Task.CompletedTask;
    }

    public Task SendTextAsync(string toEmail, string subject, string body)
    {
        Console.WriteLine($"[EMAIL] To: {toEmail} | {subject}\n{body}");
        return Task.CompletedTask;
    }
}
