using System.Collections;
using System.Threading.RateLimiting;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace FitTracker.Api;

/// <summary>
/// How much one signed-in caller may ask of the API (FF-SEC-008,
/// docs/security-medium-findings.md). The anonymous routes have their own per-IP policies in
/// Program.cs; these bound what an account can do once it has a token.
/// </summary>
public static class RequestLimits
{
    /// <summary>JSON bodies. A 500-item set batch is about 100 KB; Kestrel's default was 30 MB.</summary>
    public const long MaxBodyBytes = 1024 * 1024;

    /// <summary>The local attachment store's PUT, the one route that takes a file's bytes.
    /// Above the largest file any store accepts (the 40 MB exercise demo).</summary>
    public const long MaxLocalUploadBytes = 64L * 1024 * 1024;

    /// <summary>Requests per signed-in user per minute, across every route. A sync is a few
    /// dozen; a phone back from a week offline pushes more, and a 429 only leaves its rows
    /// dirty for the next run.</summary>
    public const int RequestsPerUserPerMinute = 600;

    /// <summary>The global limiter's partition: per user id when signed in, none otherwise.</summary>
    public static RateLimitPartition<string> PerUser(HttpContext context) =>
        context.User.TryGetUserId(out var userId)
            ? RateLimitPartition.GetFixedWindowLimiter(userId.ToString(), _ => new FixedWindowRateLimiterOptions
            {
                PermitLimit = RequestsPerUserPerMinute,
                Window = TimeSpan.FromMinutes(1),
                QueueLimit = 0,
            })
            : RateLimitPartition.GetNoLimiter("anonymous");
}

/// <summary>
/// Refuses a list body longer than <see cref="MaxItems"/> with 400 <c>batch_too_large</c>
/// before the action runs, which would otherwise make a query and an insert per item.
/// Every action that binds a collection from the body carries it;
/// <c>BatchLimitTests</c> fails for one that doesn't.
/// </summary>
[AttributeUsage(AttributeTargets.Method)]
public sealed class BatchLimitAttribute : ActionFilterAttribute
{
    /// <summary>Far above what the app sends (a session's sets, a meal's foods, a plan's
    /// workouts are tens), because a dirty row the API refuses never leaves the phone.</summary>
    public const int MaxItems = 500;

    public override void OnActionExecuting(ActionExecutingContext context)
    {
        if (context.ActionArguments.Values.Any(v => v is ICollection { Count: > MaxItems }))
        {
            context.Result = new BadRequestObjectResult(new { error = "batch_too_large", maxItems = MaxItems });
        }
    }
}

/// <summary>Chat sends per user per minute (<c>ChatHub.SendMessageV2</c>), so a script can't
/// flood a phone with pushes. A human sends a few a minute; an outbox replayed after time
/// offline that goes over is refused, stays queued and is sent again on the next retry.</summary>
/// <remarks>shortcut: in memory per instance, like <see cref="LoginAttemptLimiter"/>.</remarks>
public sealed class ChatSendLimiter() : KeyedBudget(60, TimeSpan.FromMinutes(1));
