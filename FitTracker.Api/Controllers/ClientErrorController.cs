using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.RateLimiting;

namespace FitTracker.Api.Controllers;

/// <summary>
/// Receives the app's uncaught Dart errors and writes each one to the log as a single
/// <c>client.error</c> line, read in Cloud Run's Logs Explorer. Nothing is stored.
/// Anonymous, because an app can fail before anyone signs in; a token is still read when
/// one is sent. See docs/error-reporting.md.
/// </summary>
[ApiController]
[Route("api/client-errors")]
[AllowAnonymous]
public class ClientErrorController(ILogger<ClientErrorController> logger) : ControllerBase
{
    public sealed record ClientErrorDto(
        [Required, StringLength(200)] string Type,
        [Required, StringLength(2000)] string Message,
        [StringLength(8000)] string? Stack,
        [StringLength(500)] string? Context,
        [Required, StringLength(32)] string Platform,
        [Required, StringLength(32)] string Version);

    [HttpPost]
    [EnableRateLimiting("client-errors")]
    public IActionResult Report(ClientErrorDto error)
    {
        var user = User.TryGetUserId(out var id) ? id.ToString() : "anonymous";
        // One log entry per error, and a client can't forge a second line (an "auth.*" one, say).
        static string OneLine(string? s) => s?.ReplaceLineEndings(" | ") ?? "";

        logger.LogError(
            "client.error {Platform} {Version} user={User} {Type}: {Message} context={Context} stack={Stack}",
            OneLine(error.Platform), OneLine(error.Version), user, OneLine(error.Type),
            OneLine(error.Message), OneLine(error.Context), OneLine(error.Stack));
        return NoContent();
    }
}
