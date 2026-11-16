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
    /// <param name="verifyBaseUrl">Where the address-confirmation link points (the API's
    /// <c>verify-email</c> page). The controller always passes it; null mails nothing, which only
    /// callers outside a request (tests) do. A mail that fails is logged and the account is still
    /// made: the user can resend from the app.</param>
    Task<AuthResponseDto?> RegisterAsync(string username, string email, string password, string firstName, string lastName, DateTime dateOfBirth, string? healthConsentVersion, AccountType accountType = AccountType.Trainee, string? verifyBaseUrl = null);

    /// <summary>Mails the user a new link that confirms their address (issue #200), within a
    /// budget of <see cref="Services.AuthService.ConfirmationLinksPerDay"/> links a day.</summary>
    Task<EmailConfirmationResendResult> ResendEmailConfirmationAsync(Guid userId, string verifyBaseUrl);

    /// <summary>Records that the address the token was mailed to reaches its owner. Called only
    /// from the page's POST, never from the GET a mail scanner makes.</summary>
    Task<bool> ConfirmEmailAsync(string token);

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
    /// Updates the profile fields of an existing user. <paramref name="email"/> must be the
    /// current address: a different one throws <see cref="EmailChangeNeedsConfirmationException"/>,
    /// because the address changes only through <see cref="RequestEmailChangeAsync"/>.
    /// </summary>
    Task<AuthResponseDto?> UpdateProfileAsync(Guid userId, string firstName, string lastName, string email, DateTime dateOfBirth, string? profileImageUrl);

    /// <summary>
    /// Starts a change of the user's email address: checks the password, mails a confirmation
    /// link to the new address and a notice to the old one. The address changes only when the
    /// link is used (<see cref="ConfirmEmailChangeAsync"/>).
    /// </summary>
    Task<EmailChangeRequestResult> RequestEmailChangeAsync(Guid userId, string currentPassword, string newEmail, string confirmBaseUrl);

    /// <summary>
    /// Switches the address a confirmation token was minted for and signs out every session.
    /// </summary>
    Task<EmailChangeConfirmResult> ConfirmEmailChangeAsync(string token);

    /// <summary>
    /// Changes the password for the given user after verifying the current password,
    /// and signs out every session: all refresh tokens are revoked and a fresh pair is
    /// returned for the device that asked. Null if the current password is wrong.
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

/// <summary>The outcome of <see cref="IAuthService.RequestEmailChangeAsync"/>.</summary>
public enum EmailChangeRequestResult { Sent, UserNotFound, WrongPassword, SameEmail, EmailTaken, NotSent }

/// <summary>The outcome of <see cref="IAuthService.ConfirmEmailChangeAsync"/>.</summary>
public enum EmailChangeConfirmResult { Changed, Invalid, EmailTaken }

/// <summary>The outcome of <see cref="IAuthService.ResendEmailConfirmationAsync"/>.</summary>
public enum EmailConfirmationResendResult { Sent, AlreadyConfirmed, TooMany, NotSent, UserNotFound }

/// <summary>A profile update that tried to change the email address, which needs the password
/// and a confirmation from the new address (FF-SEC-005).</summary>
public sealed class EmailChangeNeedsConfirmationException() : Exception("The email address changes only through api/Auth/email-change.");

/// <summary>A profile update tried to move the date of birth under <see cref="FitTracker.Api.Models.MinimumAge"/>.</summary>
public sealed class TooYoungException() : Exception("The date of birth is under the minimum age.");
