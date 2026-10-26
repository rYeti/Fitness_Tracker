using FitTracker.Api.DTOs;

namespace FitTracker.Api.Models;

/// <summary>Why a profile update did or didn't happen.</summary>
public enum UpdateProfileStatus
{
    Updated,
    NotFound,

    /// <summary>The access token's session has no live refresh token behind it any more
    /// (signed out, reset, password changed, reuse detected), or the token predates sessions.
    /// Nothing was changed and no token was issued.</summary>
    SessionEnded,

    /// <summary>The email was to change and the current password was missing or wrong.
    /// Nothing was changed.</summary>
    PasswordRequired,
}

/// <summary>Outcome of a profile update. <see cref="Response"/> is set only when
/// <see cref="Status"/> is <see cref="UpdateProfileStatus.Updated"/>.</summary>
public readonly record struct UpdateProfileResult(
    UpdateProfileStatus Status,
    AuthResponseDto? Response = null);
