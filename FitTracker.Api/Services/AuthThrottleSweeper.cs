using Microsoft.Extensions.Hosting;

namespace FitTracker.Api.Services;

/// <summary>
/// Deletes per-account attempts once they are older than any window that counts them, so a
/// username sprayed once doesn't leave a row behind forever. Same shape as
/// <see cref="ChatAttachmentReaper"/>: hourly, on a scope of its own, never allowed to throw.
/// </summary>
public class AuthThrottleSweeper(IServiceScopeFactory scopeFactory, ILogger<AuthThrottleSweeper> logger) : BackgroundService
{
    private static readonly TimeSpan Interval = TimeSpan.FromHours(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(Interval);
        do
        {
            try
            {
                using var scope = scopeFactory.CreateScope();
                var pruned = await scope.ServiceProvider.GetRequiredService<AccountThrottle>().PruneAsync(stoppingToken);
                if (pruned > 0) logger.LogInformation("Auth throttle: pruned {Count} expired attempt(s).", pruned);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                return;
            }
            catch (Exception ex)
            {
                logger.LogError(ex, "Auth throttle sweep failed; will retry next interval.");
            }
        }
        while (await WaitAsync(timer, stoppingToken));
    }

    private static async Task<bool> WaitAsync(PeriodicTimer timer, CancellationToken stoppingToken)
    {
        try { return await timer.WaitForNextTickAsync(stoppingToken); }
        catch (OperationCanceledException) { return false; }
    }
}
