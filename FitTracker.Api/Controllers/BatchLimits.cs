using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>How many items one list request from the sync may carry.</summary>
/// <remarks>
/// Every item costs the server a stored row, or a create with its own save, so without a
/// cap the body size was the only bound: a 30 MB body holds about two million minimal sets.
/// The cap sits far above anything the app builds — a list is one exercise's sets, one
/// workout's exercises, one meal's foods or one plan's workouts, and the console's own
/// ceilings are 60 exercises and 30 sets — so the app never chunks. It can't for the set
/// and set-template batches anyway: each is a replace, and a second chunk would delete the
/// first. See docs/security-batch-limits.md.
/// </remarks>
public static class BatchLimits
{
    public const int MaxItems = 500;

    /// <summary>The answer to a list longer than <see cref="MaxItems"/>.</summary>
    public static BadRequestObjectResult TooLarge() =>
        new(new { error = "batch_too_large", max = MaxItems });
}
