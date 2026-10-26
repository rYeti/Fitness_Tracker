using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for user authentication and account management.</summary>
public interface IAuthService
{
    /// <summary>
    /// Registers a new user with the provided username, email, and password.
    /// </summary>
    /// <param name="accountType">
    /// Registering as <see cref="AccountType.Trainer"/> provisions a Free licence
    /// for the new user, which is what makes them a trainer. This is the only
    /// place a licence is ever created — there is no way to convert an account
    /// afterwards.
    /// </param>
    /// <param name="healthConsentVersion">The consent wording the user ticked. Anything
    /// but <see cref="ConsentVersions.Health"/> refuses the registration (null).</param>
    Task<AuthResponseDto?> RegisterAsync(string username, string email, string password, string firstName, string lastName, DateTime dateOfBirth, string? healthConsentVersion, AccountType accountType = AccountType.Trainee);

    /// <summary>Records the caller's explicit consent to the processing of their health
    /// data, for an account made before registration asked for it. False when
    /// <paramref name="version"/> isn't <see cref="ConsentVersions.Health"/> or the user
    /// doesn't exist.</summary>
    Task<bool> RecordHealthConsentAsync(Guid userId, string? version);

    /// <summary>
    /// Authenticates a user with the provided username and password.
    /// </summary>
    /// <param name="username"></param>
    /// <param name="password"></param>
    /// <returns></returns>
    Task<AuthResponseDto?> LoginAsync(string username, string password);

    /// <summary>
    /// Updates the profile fields of an existing user and rotates the caller's session
    /// (<paramref name="sessionId"/>, the access token's <c>sid</c>) to a fresh token pair.
    /// Refused, changing nothing, when that session has no live refresh token, or when the
    /// email changes and <paramref name="currentPassword"/> is not the account's password.
    /// </summary>
    Task<UpdateProfileResult> UpdateProfileAsync(Guid userId, Guid? sessionId, string? currentPassword, string firstName, string lastName, string email, DateTime dateOfBirth, string? profileImageUrl);

    /// <summary>
    /// True when <paramref name="sessionId"/> (an access token's <c>sid</c>) names an unrevoked,
    /// unexpired refresh token of <paramref name="userId"/>: the session could still refresh.
    /// What registering a push token checks first, so an access token that outlived a reset
    /// cannot put a device back. docs/security-revocation-reach.md.
    /// </summary>
    Task<bool> IsSessionLiveAsync(Guid userId, Guid? sessionId);

    /// <summary>
    /// Changes the password for the given user after verifying the current password,
    /// and signs out every session: all refresh tokens are revoked, every push token and
    /// chat device key of the account is removed, and a fresh pair is returned for the
    /// device that asked (which registers its push token and chat key again). Null if the
    /// current password is wrong.
    /// </summary>
    Task<AuthResponseDto?> ChangePasswordAsync(Guid userId, string currentPassword, string newPassword);

    /// <summary>
    /// Deletes the account after verifying the password.
    /// Returns true on success, false if the password is wrong or user not found.
    /// </summary>
    Task<bool> DeleteAccountAsync(Guid userId, string password);

    /// <summary>
    /// Generates a password reset token for the user with the given email and triggers
    /// the email send. Always returns true to avoid user enumeration.
    /// </summary>
    Task<bool> ForgotPasswordAsync(string email, string resetBaseUrl);

    /// <summary>
    /// Validates the reset token, updates the user's password and revokes every refresh
    /// token, since a reset often means someone else is in the account. Returns true on success, false if the token is invalid, expired, or already used.
    /// </summary>
    Task<bool> ResetPasswordAsync(string token, string newPassword);

    /// <summary>
    /// Exchanges a valid, unexpired refresh token for a new access token + refresh token pair
    /// (rotation — the presented refresh token is revoked). Returns null if the token is
    /// invalid, expired, or already revoked (reuse of a revoked token also revokes the
    /// user's entire refresh-token chain as a compromise signal).
    /// </summary>
    Task<AuthResponseDto?> RefreshAsync(string refreshToken);

    /// <summary>
    /// Revokes the given refresh token so it can no longer be used to obtain new access tokens.
    /// Best-effort — a no-op if the token doesn't exist or is already revoked.
    /// </summary>
    Task LogoutAsync(string refreshToken);
}