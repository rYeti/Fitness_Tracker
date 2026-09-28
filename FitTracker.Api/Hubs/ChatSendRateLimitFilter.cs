using System.Threading.RateLimiting;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.SignalR;

namespace FitTracker.Api.Hubs;

/// <summary>
/// A ceiling on how fast one user can send chat messages.
/// </summary>
/// <remarks>
/// The rate limiter is HTTP middleware and sees a hub connection once, at its negotiate, never
/// the invocations inside it, so a signed-in caller could send without limit. A token bucket
/// per user: the burst is sized so that an offline outbox replayed on reconnect (one message
/// at a time, stopping at the first failure) never reaches it, and the refill is far above
/// anything typed. A refused send throws a <see cref="HubException"/> the client already treats
/// like any failed send: the message stays pending in its outbox and is replayed later, with
/// the same id, so nothing is lost. Held per instance, in memory; see docs/rate-limiting.md.
/// </remarks>
public sealed class ChatSendRateLimitFilter : IHubFilter, IDisposable
{
    public const string Error = "rate_limited";

    private static readonly HashSet<string> Limited = [nameof(ChatHub.SendMessage), nameof(ChatHub.SendMessageV2)];

    private readonly PartitionedRateLimiter<Guid> _limiter;

    public ChatSendRateLimitFilter() : this(burst: 100, refillEvery: TimeSpan.FromSeconds(1)) { }

    public ChatSendRateLimitFilter(int burst, TimeSpan refillEvery)
    {
        _limiter = PartitionedRateLimiter.Create<Guid, Guid>(userId =>
            RateLimitPartition.GetTokenBucketLimiter(userId, _ => new TokenBucketRateLimiterOptions
            {
                TokenLimit = burst,
                TokensPerPeriod = 1,
                ReplenishmentPeriod = refillEvery,
                QueueLimit = 0,
                AutoReplenishment = true,
            }));
    }

    public async ValueTask<object?> InvokeMethodAsync(
        HubInvocationContext invocationContext,
        Func<HubInvocationContext, ValueTask<object?>> next)
    {
        // A caller whose id can't be read isn't ours to limit: the hub method refuses it itself.
        if (Limited.Contains(invocationContext.HubMethodName)
            && invocationContext.Context.User.TryGetUserId(out var userId))
        {
            using var lease = _limiter.AttemptAcquire(userId);
            if (!lease.IsAcquired) throw new HubException(Error);
        }

        return await next(invocationContext);
    }

    public void Dispose() => _limiter.Dispose();
}
