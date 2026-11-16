using FitTracker.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Services;

/// <summary>
/// Deletes what has outlived its purpose (Art. 5(1)(e) GDPR): expired sign-in and reset
/// tokens, and push tokens of devices that stopped checking in. The periods are the ones the
/// privacy policy states; see docs/legal-compliance-eu-de.md §9 and §19.
/// </summary>
/// <remarks>
/// shortcut: chat after a relationship ends and inactive accounts are not swept, because their
/// periods are a decision nobody has made yet (§9); add them here once they are.
/// </remarks>
public class RetentionSweeper(IServiceScopeFactory scopeFactory, ILogger<RetentionSweeper> logger) : BackgroundService
{
    /// <summary>A device registers its push token on every start, so one unseen this long
    /// has been uninstalled or signed out without telling us.</summary>
    public static readonly TimeSpan DeviceTokenUnseenFor = TimeSpan.FromDays(90);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromHours(24));
        // Once at start, like ChatAttachmentReaper: Cloud Run instances rarely live a day.
        do
        {
            try
            {
                using var scope = scopeFactory.CreateScope();
                var removed = await SweepAsync(scope.ServiceProvider.GetRequiredService<AppDbContext>(), DateTime.UtcNow, stoppingToken);
                if (removed > 0) logger.LogInformation("Retention sweep removed {Count} row(s).", removed);
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Retention sweep failed.");
            }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    /// <summary>One pass. None of these tables is synced, so a bulk delete needs no tombstone.
    /// An expired refresh token is refused whether or not its row exists, so dropping it costs
    /// reuse detection nothing; a revoked one still inside its lifetime is kept for exactly that.</summary>
    public static async Task<int> SweepAsync(AppDbContext db, DateTime now, CancellationToken ct = default)
    {
        var deviceCutoff = now - DeviceTokenUnseenFor;
        return await db.RefreshTokens.Where(t => t.ExpiresAt < now).ExecuteDeleteAsync(ct)
             + await db.PasswordResetTokens.Where(t => t.ExpiresAt < now).ExecuteDeleteAsync(ct)
             + await db.EmailChangeTokens.Where(t => t.ExpiresAt < now).ExecuteDeleteAsync(ct)
             + await db.EmailConfirmationTokens.Where(t => t.ExpiresAt < now).ExecuteDeleteAsync(ct)
             + await db.DeviceTokens.Where(t => t.LastSeenAt < deviceCutoff).ExecuteDeleteAsync(ct);
    }
}
