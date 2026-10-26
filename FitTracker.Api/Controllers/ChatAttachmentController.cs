using FitTracker.Api.DTOs;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Controllers;

/// <summary>
/// Mints presigned URLs for chat attachment blobs. Never touches a byte of the
/// attachment itself outside the <c>local</c> dev provider — see
/// docs/chat-attachments.md.
/// </summary>
[ApiController]
[Route("api/chat")]
[Authorize]
public class ChatAttachmentController(IChatAttachmentService attachmentService, IServiceProvider services) : ControllerBase
{
    private readonly IChatAttachmentService _attachmentService = attachmentService;
    private readonly IServiceProvider _services = services;

    /// <summary>Whether a client should show the attach affordance at all.</summary>
    [HttpGet("attachments/capabilities")]
    public IActionResult Capabilities() => Ok(_attachmentService.GetCapabilities());

    /// <param name="otherPartyId">The other side of the thread this attachment is for.</param>
    [HttpPost("{otherPartyId}/attachments")]
    public async Task<IActionResult> MintUpload(Guid otherPartyId, [FromBody] MintUploadRequestDto request)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();

        var result = await _attachmentService.MintUploadAsync(
            userId.Value, otherPartyId, request.AttachmentId, request.ByteLength, request.Kind);

        return result.Outcome switch
        {
            MintUploadOutcome.Ok => Ok(result.Response),
            // 403, not 401. The caller's session is fine — it is the *pair*
            // that isn't. ApiClient treats any non-auth 401 as "refresh the
            // token and retry", so a lapsed trainer-client relationship used to
            // make the app rotate its refresh token and then fail anyway.
            MintUploadOutcome.NotAuthorized => Forbid(),
            MintUploadOutcome.TooLarge => BadRequest(new { error = "attachment_too_large" }),
            MintUploadOutcome.IdBelongsElsewhere => Conflict(new { error = "attachment_id_in_use" }),
            MintUploadOutcome.TooManyPending => StatusCode(429, new { error = "too_many_pending_attachments" }),
            // 503 rather than 500: nothing is broken, the feature is simply not
            // configured on this deployment, and the client's own capabilities
            // check should already have stopped it asking. See
            // docs/chat-attachments.md.
            MintUploadOutcome.Disabled => StatusCode(503, new { error = "attachments_disabled" }),
            _ => StatusCode(500),
        };
    }

    [HttpGet("attachments/{attachmentId}/url")]
    public async Task<IActionResult> MintDownload(Guid attachmentId)
    {
        var userId = GetUserId();
        if (userId is null) return Unauthorized();

        var result = await _attachmentService.MintDownloadAsync(userId.Value, attachmentId);

        return result.Outcome switch
        {
            MintDownloadOutcome.Ok => Ok(result.Response),
            MintDownloadOutcome.NotAuthorized => Forbid(),
            MintDownloadOutcome.Missing => NotFound(new { error = "attachment_missing" }),
            MintDownloadOutcome.Rejected => StatusCode(410, new { error = "attachment_rejected" }),
            MintDownloadOutcome.Disabled => StatusCode(503, new { error = "attachments_disabled" }),
            _ => StatusCode(500),
        };
    }

    // ── Dev/E2E only, below this line ───────────────────────────────────────
    //
    // Only reachable when Attachments:Provider is "local" — LocalDiskChatAttachmentStore
    // is resolved from the service provider directly (rather than injected)
    // so an unregistered store 404s these two routes without breaking every
    // other action on this controller in production. See
    // LocalDiskChatAttachmentStore's own remarks for why "bytes never pass
    // through the API" is deliberately not true here.

    [HttpPut("attachments/local/{*objectKey}")]
    [AllowAnonymous] // authorized by the HMAC token in the URL, not the caller's session
    public async Task<IActionResult> PutLocal(string objectKey, [FromQuery] long exp, [FromQuery] string sig)
    {
        var localStore = _services.GetService<LocalDiskChatAttachmentStore>();
        if (localStore == null) return NotFound();

        // ASP.NET Core's catch-all route parameter does not decode a %2F in the
        // path back into "/" (by design — decoding it would make an encoded
        // slash indistinguishable from a real path separator during routing).
        // Sign() below HMACs the *raw* key ("chat/<id>/<id>"), so the bound
        // value here has to be decoded back to that same string before the
        // signature can ever match.
        var decodedKey = Uri.UnescapeDataString(objectKey);

        if (!localStore.ValidateToken(decodedKey, "PUT", exp, sig)) return Forbid();

        await localStore.WriteAsync(decodedKey, Request.Body);
        return Ok();
    }

    [HttpGet("attachments/local/{*objectKey}")]
    [AllowAnonymous]
    public IActionResult GetLocal(string objectKey, [FromQuery] long exp, [FromQuery] string sig)
    {
        var localStore = _services.GetService<LocalDiskChatAttachmentStore>();
        if (localStore == null) return NotFound();

        var decodedKey = Uri.UnescapeDataString(objectKey);

        if (!localStore.ValidateToken(decodedKey, "GET", exp, sig)) return Forbid();

        var stream = localStore.OpenRead(decodedKey);
        if (stream == null) return NotFound();

        // Range requests on, so a <video> in the dev/E2E setup can seek the way it does against R2
        // (whose presigned GET honours Range natively). Chat never sends a Range header, so for
        // chat this changes nothing.
        return File(stream, "application/octet-stream", enableRangeProcessing: true);
    }

    private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;
}
