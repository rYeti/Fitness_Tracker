using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories.Interfaces;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.IdentityModel.Tokens;
using FitTracker.Api.Models;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>JWT-based implementation of <see cref="IAuthService"/>.</summary>
public class AuthService : IAuthService
{

    private readonly IUserRepository _userRepository;
    private readonly IConfiguration _configuration;
    private readonly AppDbContext _db;
    private readonly IEmailService _emailService;
    private readonly ITrainerLicenceRepository _licences;
    private readonly IChatAttachmentStore _chatAttachmentStore;
    private readonly ILogger<AuthService> _logger;
    private readonly IProgressPhotoService _progressPhotos;
    private readonly ISubscriptionCanceller _subscriptions;
    private readonly IHttpContextAccessor? _http;
    private readonly IMemoryCache? _cache;
    // Optional like _http: only account deletion uses it, to end the account's chats' groups.
    private readonly LiveUpdateNotifier? _liveUpdates;

    /// <summary>How long a browser's refresh token lives, renewed by every refresh, so an
    /// open console stays signed in and one left alone for a day does not.</summary>
    public static readonly TimeSpan BrowserRefreshLifetime = TimeSpan.FromHours(24);

    public AuthService(IUserRepository userRepository, IConfiguration configuration, AppDbContext db, IEmailService emailService, ITrainerLicenceRepository licences, IChatAttachmentStore chatAttachmentStore, ILogger<AuthService> logger, IProgressPhotoService progressPhotos, ISubscriptionCanceller subscriptions, IHttpContextAccessor? http = null, IMemoryCache? cache = null, LiveUpdateNotifier? liveUpdates = null)
    {
        _cache = cache;
        _liveUpdates = liveUpdates;
        _http = http;
        _subscriptions = subscriptions;
        _progressPhotos = progressPhotos;
        _userRepository = userRepository;
        _configuration = configuration;
        _db = db;
        _emailService = emailService;
        _licences = licences;
        _chatAttachmentStore = chatAttachmentStore;
        _logger = logger;
    }

    // Security events (FF-SEC-017). Each line starts with its event name, which is what a
    // log-based metric filters on, and names the account by id only: never a password, a
    // token, a link, a username or an email address. docs/security-low-findings-auth.md.

    /// <summary>What an unknown username's password is checked against: a hash at the work
    /// factor every real one is made with, matching nothing anyone will type.</summary>
    private static readonly string UnknownUserHash =
        BCrypt.Net.BCrypt.HashPassword(Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)));

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> LoginAsync(string username, string password)
    {
        var user = await _userRepository.GetUserByUsernameAsync(username);
        if (user == null)
        {
            // The same work as a wrong password, so the time to answer doesn't say which
            // usernames exist (FF-SEC-011).
            BCrypt.Net.BCrypt.Verify(password, UnknownUserHash);
            // Never the name that was typed: it is personal data, and now and then a password.
            _logger.LogWarning("auth.login_failed for an unknown username");
            return null;
        }

        var passwordValid = BCrypt.Net.BCrypt.Verify(password, user.PasswordHash);
        if (!passwordValid)
        {
            _logger.LogWarning("auth.login_failed for {UserId}", user.Id);
            return null; // Return null if password is invalid
        }

        return await IssueTokensAsync(user);
    }

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> RegisterAsync(string username, string email, string password, string firstName, string lastName, DateTime dateOfBirth, string? healthConsentVersion, AccountType accountType = AccountType.Trainee, string? verifyBaseUrl = null)
    {
        // Health data may be processed only on explicit consent (Art. 9(2)(a) GDPR), so an
        // account is never created without it, whatever the client screen did.
        if (healthConsentVersion != ConsentVersions.Health)
        {
            return null;
        }

        if (!MinimumAge.IsMet(dateOfBirth, DateOnly.FromDateTime(DateTime.UtcNow)))
        {
            return null;
        }

        if (string.IsNullOrEmpty(username) || string.IsNullOrEmpty(email) || string.IsNullOrEmpty(password))
        {
            return null; // Return null if any of the required fields are missing
        }

        var existingUser = await _userRepository.GetUserByUsernameAsync(username);
        if (existingUser != null)
        {
            return null; // Return null if a user with the same username already exists
        }

        // One spelling per mailbox, so the unique index sees Anna@x.de and anna@x.de as the
        // same address (FF-SEC-020).
        email = NormalizeEmail(email);
        var userPassword = await _userRepository.GetUserByEmailAsync(email);
        if (userPassword != null)
        {
            return null; // Return null if a user with the same email already exists
        }

        var hashedPassword = BCrypt.Net.BCrypt.HashPassword(password);

        var newUser = new User
        {
            Id = Guid.NewGuid(),
            UserName = username,
            Email = email,
            PasswordHash = hashedPassword,
            FirstName = firstName,
            LastName = lastName,
            DateOfBirth = DateTime.SpecifyKind(dateOfBirth, DateTimeKind.Utc),
            HealthConsentAt = DateTime.UtcNow,
            HealthConsentVersion = healthConsentVersion,
        };

        await _userRepository.CreateUserAsync(newUser);

        // Registration is the only moment a licence is created, and holding one
        // is what makes someone a trainer. Nothing converts an account later, so
        // an ordinary user can't drift into the Trainer Console.
        if (accountType == AccountType.Trainer)
        {
            await _licences.CreateFreeAsync(newUser.Id);
        }

        // A trainer gets the same mail. A failed send never fails the registration: the account
        // exists, and the app's banner offers a resend (SendConfirmationLinkAsync logs it).
        if (verifyBaseUrl != null) await SendConfirmationLinkAsync(newUser, verifyBaseUrl);

        return await IssueTokensAsync(newUser);
    }

    /// <summary>How long an address-confirmation link works. At least
    /// <see cref="ConfirmationBudgetWindow"/>: the rows are the resend budget, and the sweeper
    /// deletes expired ones.</summary>
    public static readonly TimeSpan ConfirmationLinkLifetime = TimeSpan.FromDays(7);

    /// <summary>Links a user may be sent per <see cref="ConfirmationBudgetWindow"/>, the
    /// registration's included. Counted from the table, so it holds across instances and restarts.</summary>
    public const int ConfirmationLinksPerDay = 5;

    private static readonly TimeSpan ConfirmationBudgetWindow = TimeSpan.FromDays(1);

    /// <inheritdoc/>
    public async Task<EmailConfirmationResendResult> ResendEmailConfirmationAsync(Guid userId, string verifyBaseUrl)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return EmailConfirmationResendResult.UserNotFound;
        if (user.EmailConfirmedAt != null) return EmailConfirmationResendResult.AlreadyConfirmed;

        // The address may be a stranger's (a typo at registration), so a signed-in caller must
        // not be able to fill their inbox.
        var since = DateTime.UtcNow - ConfirmationBudgetWindow;
        if (await _db.EmailConfirmationTokens.CountAsync(t => t.UserId == userId && t.CreatedAt > since) >= ConfirmationLinksPerDay)
            return EmailConfirmationResendResult.TooMany;

        return await SendConfirmationLinkAsync(user, verifyBaseUrl)
            ? EmailConfirmationResendResult.Sent
            : EmailConfirmationResendResult.NotSent;
    }

    /// <summary>Mints a link for the user's current address and mails it. False when the mail
    /// could not be sent; the link is then dropped, so it neither lingers nor uses the budget.</summary>
    private async Task<bool> SendConfirmationLinkAsync(User user, string verifyBaseUrl)
    {
        // Everything inside the try, the token's own save included: registration calls this
        // after the account is committed, so nothing here may fail it (a 500 there made the
        // retry answer "email taken" for an account that existed).
        EmailConfirmationToken? row = null;
        try
        {
            var rawToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
            row = new EmailConfirmationToken
            {
                Id = Guid.NewGuid(),
                UserId = user.Id,
                Token = HashToken(rawToken),
                ExpiresAt = DateTime.UtcNow + ConfirmationLinkLifetime,
            };
            _db.EmailConfirmationTokens.Add(row);
            await _db.SaveChangesAsync();

            var link = $"{verifyBaseUrl}?token={Uri.EscapeDataString(rawToken)}";
            await _emailService.SendTextAsync(user.Email, "Confirm your ForgeForm email address / Bestätige deine E-Mail-Adresse",
                "Open this link to confirm that this address belongs to your ForgeForm account. It works for 7 days.\n" +
                "Öffne diesen Link, um zu bestätigen, dass diese Adresse zu deinem ForgeForm-Konto gehört. Er gilt 7 Tage.\n\n" +
                $"{link}\n\n" +
                "If you didn't create a ForgeForm account, ignore this email.\n" +
                "Hast du kein ForgeForm-Konto angelegt, ignoriere diese E-Mail.\n\nForgeForm");
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Could not send the address confirmation for {UserId}.", user.Id);
            if (row != null)
            {
                // Drop the link, so it neither lingers nor uses the budget. Best effort: a
                // second failure here is logged, never thrown.
                try
                {
                    _db.EmailConfirmationTokens.Remove(row);
                    await _db.SaveChangesAsync();
                }
                catch (Exception cleanup)
                {
                    _logger.LogWarning(cleanup, "Could not drop the unsent confirmation link for {UserId}.", user.Id);
                }
            }
            return false;
        }
        _logger.LogInformation("auth.email_confirmation_sent for {UserId}", user.Id);
        return true;
    }

    /// <summary>Marks every other confirmation link of <paramref name="userId"/> for deletion, so
    /// a link mailed earlier can never confirm the address the account has later. Saved by the
    /// caller.</summary>
    private async Task ForgetOtherConfirmationLinksAsync(Guid userId, Guid? keep = null)
    {
        _db.EmailConfirmationTokens.RemoveRange(await _db.EmailConfirmationTokens
            .Where(t => t.UserId == userId && t.Id != keep).ToListAsync());
    }

    /// <inheritdoc/>
    public async Task<bool> ConfirmEmailAsync(string token)
    {
        if (string.IsNullOrEmpty(token)) return false;
        var tokenHash = HashToken(token);
        var row = await _db.EmailConfirmationTokens.Include(t => t.User).FirstOrDefaultAsync(t => t.Token == tokenHash);
        if (row == null || row.UsedAt != null || row.ExpiresAt <= DateTime.UtcNow) return false;

        var now = DateTime.UtcNow;
        row.UsedAt = now;
        // A second link of the same user confirms nothing new; the first proof's time stays.
        row.User.EmailConfirmedAt ??= now;
        await ForgetOtherConfirmationLinksAsync(row.UserId, keep: row.Id);
        await _db.SaveChangesAsync();
        _logger.LogInformation("auth.email_confirmed for {UserId}", row.UserId);
        return true;
    }

    /// <inheritdoc/>
    public async Task<bool> RecordHealthConsentAsync(Guid userId, string? version)
    {
        if (version != ConsentVersions.Health) return false;

        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return false;

        user.HealthConsentAt = DateTime.UtcNow;
        user.HealthConsentVersion = version;
        await _userRepository.UpdateUserAsync(user);
        return true;
    }

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> UpdateProfileAsync(Guid userId, string firstName, string lastName, string email, DateTime dateOfBirth, string? profileImageUrl)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return null;

        // The address resets the password, so it is a credential: it changes only with the
        // password and a confirmation from the new mailbox (RequestEmailChangeAsync).
        if (!SameAddress(email, user.Email)) throw new EmailChangeNeedsConfirmationException();

        // The registration rule, on the one other write of the date (FF-SEC-020). Only when
        // the date changes: the app sends the stored one back with every edit of a name, and
        // an account from before the rule must still be able to make that edit.
        if (dateOfBirth.Date != user.DateOfBirth.Date &&
            !MinimumAge.IsMet(dateOfBirth, DateOnly.FromDateTime(DateTime.UtcNow)))
        {
            throw new TooYoungException();
        }

        user.FirstName = firstName;
        user.LastName = lastName;
        user.DateOfBirth = DateTime.SpecifyKind(dateOfBirth, DateTimeKind.Utc);
        user.ProfileImageUrl = profileImageUrl;

        await _userRepository.UpdateUserAsync(user);

        return await IssueTokensAsync(user);
    }

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> ChangePasswordAsync(Guid userId, string currentPassword, string newPassword)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return null;

        if (!BCrypt.Net.BCrypt.Verify(currentPassword, user.PasswordHash))
        {
            _logger.LogWarning("auth.password_check_failed for {UserId} (password change)", userId);
            return null;
        }

        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(newPassword);
        await _userRepository.UpdateUserAsync(user);
        _logger.LogInformation("auth.password_changed for {UserId}", userId);

        // Every other session goes; the caller gets a fresh pair so this device stays in.
        await RevokeRefreshTokensAsync(userId);
        await CancelEmailChangesAsync(userId);
        return await IssueTokensAsync(user);
    }

    /// <inheritdoc/>
    public async Task<EmailChangeRequestResult> RequestEmailChangeAsync(Guid userId, string currentPassword, string newEmail, string confirmBaseUrl)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return EmailChangeRequestResult.UserNotFound;
        if (!BCrypt.Net.BCrypt.Verify(currentPassword, user.PasswordHash))
        {
            _logger.LogWarning("auth.password_check_failed for {UserId} (email change)", userId);
            return EmailChangeRequestResult.WrongPassword;
        }

        newEmail = NormalizeEmail(newEmail);
        if (SameAddress(newEmail, user.Email)) return EmailChangeRequestResult.SameEmail;
        if (await _userRepository.GetUserByEmailAsync(newEmail) != null) return EmailChangeRequestResult.EmailTaken;

        // One pending change at a time: asking again replaces the last link.
        await CancelEmailChangesAsync(userId);
        var rawToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        _db.EmailChangeTokens.Add(new EmailChangeToken
        {
            Id = Guid.NewGuid(),
            UserId = userId,
            NewEmail = newEmail,
            Token = HashToken(rawToken),
            ExpiresAt = DateTime.UtcNow.AddHours(24),
        });
        await _db.SaveChangesAsync();

        var link = $"{confirmBaseUrl}?token={Uri.EscapeDataString(rawToken)}";
        try
        {
            await _emailService.SendTextAsync(newEmail, "Confirm your new ForgeForm email address / Bestätige deine neue E-Mail-Adresse",
                "Open this link to make this your ForgeForm sign-in address. It works for 24 hours.\n" +
                "Öffne diesen Link, um diese Adresse für dein ForgeForm-Konto zu verwenden. Er gilt 24 Stunden.\n\n" +
                $"{link}\n\n" +
                "If you didn't ask for this, ignore this email; nothing changes.\n" +
                "Hast du das nicht angefordert, ignoriere diese E-Mail; es ändert sich nichts.\n\nForgeForm");
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Could not send the email-change confirmation for {UserId}.", userId);
            await CancelEmailChangesAsync(userId);
            return EmailChangeRequestResult.NotSent;
        }
        _logger.LogInformation("auth.email_change_requested for {UserId}", userId);

        try
        {
            await _emailService.SendTextAsync(user.Email, "Your ForgeForm email address is being changed / Deine E-Mail-Adresse wird geändert",
                $"Someone signed in to your ForgeForm account asked to change its email address to {newEmail}. " +
                "It changes only once that address confirms it.\n" +
                $"In deinem ForgeForm-Konto wurde beantragt, die E-Mail-Adresse auf {newEmail} zu ändern. " +
                "Sie ändert sich erst, wenn diese Adresse es bestätigt.\n\n" +
                "If that wasn't you, change your password now: that cancels the change and signs everyone out.\n" +
                "Warst du das nicht, ändere jetzt dein Passwort: Das bricht die Änderung ab und meldet alle Geräte ab.\n\nForgeForm");
        }
        catch (Exception ex)
        {
            // The new address still has to confirm; a lost notice is logged, not fatal.
            _logger.LogError(ex, "Could not send the email-change notice to the old address of {UserId}.", userId);
        }
        return EmailChangeRequestResult.Sent;
    }

    /// <inheritdoc/>
    public async Task<EmailChangeConfirmResult> ConfirmEmailChangeAsync(string token)
    {
        if (string.IsNullOrEmpty(token)) return EmailChangeConfirmResult.Invalid;
        var tokenHash = HashToken(token);
        var change = await _db.EmailChangeTokens.Include(t => t.User).FirstOrDefaultAsync(t => t.Token == tokenHash);
        if (change == null || change.UsedAt != null || change.ExpiresAt <= DateTime.UtcNow) return EmailChangeConfirmResult.Invalid;

        // Someone may have registered with the address since the link was sent.
        if (await _userRepository.GetUserByEmailAsync(change.NewEmail) != null) return EmailChangeConfirmResult.EmailTaken;

        change.User.Email = change.NewEmail;
        change.UsedAt = DateTime.UtcNow;
        // The new mailbox just proved it reaches the owner: that is a confirmation (issue #200).
        // Every way the address changes goes through here, so a link mailed to an earlier
        // address can never be what confirms the current one.
        change.User.EmailConfirmedAt = change.UsedAt;
        await ForgetOtherConfirmationLinksAsync(change.UserId);
        try
        {
            await _db.SaveChangesAsync();
        }
        catch (DbUpdateException)
        {
            // The unique index on Email: taken between the check above and this save.
            return EmailChangeConfirmResult.EmailTaken;
        }

        _logger.LogInformation("auth.email_changed for {UserId}", change.UserId);
        // Whoever held a session held it under the old address; every device signs in again.
        await RevokeRefreshTokensAsync(change.UserId);
        return EmailChangeConfirmResult.Changed;
    }

    /// <summary>Drops the user's unused email-change links: on a new request, a failed send,
    /// and a password change or reset, which is how the owner stops a change they didn't ask for.</summary>
    private async Task CancelEmailChangesAsync(Guid userId)
    {
        var pending = await _db.EmailChangeTokens.Where(t => t.UserId == userId && t.UsedAt == null).ToListAsync();
        if (pending.Count == 0) return;
        _db.EmailChangeTokens.RemoveRange(pending);
        await _db.SaveChangesAsync();
    }

    /// <summary>The spelling an address is stored in.</summary>
    private static string NormalizeEmail(string email) => email.Trim().ToLowerInvariant();

    private static bool SameAddress(string a, string b) =>
        string.Equals(a.Trim(), b.Trim(), StringComparison.OrdinalIgnoreCase);

    /// <inheritdoc/>
    public async Task<bool> DeleteAccountAsync(Guid userId, string password)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return false;

        if (!BCrypt.Net.BCrypt.Verify(password, user.PasswordHash))
        {
            _logger.LogWarning("auth.password_check_failed for {UserId} (account deletion)", userId);
            return false;
        }

        // First, and allowed to throw: a subscription that outlives its account keeps billing
        // someone who can no longer sign in to cancel it. docs/legal-compliance-eu-de.md §8d.
        await _subscriptions.CancelAllAsync(userId);

        // The user's cascade removes the photo rows and knows nothing of the bucket. Before the user
        // goes, so a process that dies between the two leaves an account that can be deleted again
        // rather than blobs nobody can name. It never throws: docs/trainer-progress-photos.md.
        await _progressPhotos.DeleteAllAsync(userId);
        // The profile picture is a column on the user and an object the cascade knows nothing of.
        await AvatarService.DeleteAllAsync(_chatAttachmentStore, userId, _logger);
        // Deleting the user cascades through their relationships to the
        // ChatAttachment rows, and a foreign-key cascade has no idea a bucket
        // exists. Read the keys first, while the rows are still there: nothing
        // afterwards can say which blobs were theirs. Either side of a
        // relationship counts, because deleting it removes the other party's
        // messages and attachments too.
        // A trainer's demo videos go the same way: the rows cascade with the user, the objects
        // do not.
        var blobKeys = new List<string>();
        if (_chatAttachmentStore.IsConfigured)
        {
            blobKeys.AddRange(await _db.ChatAttachments
                .Where(a => a.TrainerClient.TrainerId == userId || a.TrainerClient.ClientId == userId)
                .Select(a => a.ObjectKey)
                .ToListAsync());
            blobKeys.AddRange(await _db.TrainerExerciseMedia
                .Where(m => m.TrainerId == userId)
                .Select(m => m.ObjectKey)
                .ToListAsync());
        }

        // The relationships go with the user, and their chats' groups must not keep either
        // side's open socket (FF-SEC-019). Read now: afterwards nothing says who they were with.
        var chats = await _db.TrainerClients
            .Where(t => (t.TrainerId == userId || t.ClientId == userId) && t.ClientId != null)
            .Select(t => new { t.TrainerId, ClientId = t.ClientId!.Value })
            .ToListAsync();

        await _userRepository.DeleteUserAsync(userId);
        // Its access tokens stop here, not when they run out (FF-SEC-014).
        SessionVersions.Remember(_cache, userId, null);
        _logger.LogInformation("auth.account_deleted for {UserId}", userId);

        if (_liveUpdates != null)
        {
            foreach (var chat in chats) await _liveUpdates.ConversationEndedAsync(chat.TrainerId, chat.ClientId);
        }

        // After the commit, and never allowed to fail the deletion: the account
        // is already gone. A blob left behind here is exactly what the weekly
        // reconciliation pass still collects.
        if (blobKeys.Count > 0)
        {
            try
            {
                await _chatAttachmentStore.DeleteManyAsync(blobKeys);
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex,
                    "Deleted account {UserId} but could not delete its {Count} chat attachment object(s); reconciliation will collect them.",
                    userId, blobKeys.Count);
            }
        }

        return true;
    }

    /// <inheritdoc/>
    public async Task<bool> ForgotPasswordAsync(string email, string resetBaseUrl)
    {
        var user = await _userRepository.GetUserByEmailAsync(email);
        if (user == null) return true; // return true to avoid user enumeration

        // Invalidate any existing unused tokens for this user
        var existing = await _db.PasswordResetTokens
            .Where(t => t.UserId == user.Id && t.UsedAt == null && t.ExpiresAt > DateTime.UtcNow)
            .ToListAsync();
        _db.PasswordResetTokens.RemoveRange(existing);

        var rawToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        var resetToken = new PasswordResetToken
        {
            Id = Guid.NewGuid(),
            UserId = user.Id,
            // Only the hash is stored, like a refresh token: a read-only leak of the
            // table must not be a way into every account with a pending reset.
            Token = HashToken(rawToken),
            ExpiresAt = DateTime.UtcNow.AddMinutes(15),
        };

        _db.PasswordResetTokens.Add(resetToken);
        await _db.SaveChangesAsync();

        // In the fragment: a browser never sends it, so no request log holds the token (FF-SEC-003).
        var resetLink = $"{resetBaseUrl}#token={Uri.EscapeDataString(rawToken)}";
        try
        {
            await _emailService.SendPasswordResetEmailAsync(user.Email, resetLink);
        }
        catch (Exception ex)
        {
            // Don't let a transient email-provider failure surface as a 500 to the
            // caller — that would also leak account-existence via response status.
            _logger.LogError(ex, "Failed to send password reset email to {UserId}", user.Id);
        }
        _logger.LogInformation("auth.password_reset_requested for {UserId}", user.Id);

        return true;
    }

    /// <inheritdoc/>
    public async Task<bool> ResetPasswordAsync(string token, string newPassword)
    {
        if (string.IsNullOrEmpty(token)) return false;

        var tokenHash = HashToken(token);
        var resetToken = await _db.PasswordResetTokens
            .Include(t => t.User)
            .FirstOrDefaultAsync(t => t.Token == tokenHash);

        if (resetToken == null) return false;
        if (resetToken.UsedAt != null) return false;
        if (resetToken.ExpiresAt <= DateTime.UtcNow) return false;

        resetToken.User.PasswordHash = BCrypt.Net.BCrypt.HashPassword(newPassword);
        resetToken.UsedAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();
        _logger.LogInformation("auth.password_reset for {UserId}", resetToken.UserId);

        // A reset is often "someone else is in my account": end every session.
        await RevokeRefreshTokensAsync(resetToken.UserId);
        await CancelEmailChangesAsync(resetToken.UserId);
        return true;
    }

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> RefreshAsync(string refreshToken)
    {
        if (string.IsNullOrEmpty(refreshToken)) return null;

        var tokenHash = HashToken(refreshToken);
        var existing = await _db.RefreshTokens
            .Include(t => t.User)
            .FirstOrDefaultAsync(t => t.TokenHash == tokenHash);

        if (existing == null) return null;

        if (existing.RevokedAt != null)
        {
            // A previously-rotated-out token was presented again — treat as a
            // compromise signal and revoke the whole chain for this user.
            _logger.LogWarning("auth.refresh_reuse for {UserId}: a spent refresh token was presented; every session ended", existing.UserId);
            await RevokeRefreshTokensAsync(existing.UserId);
            return null;
        }

        if (existing.ExpiresAt <= DateTime.UtcNow) return null;

        // The read above is not a claim: two requests holding the same token both pass it
        // (FF-SEC-022). The token is spent by an update that names what it expects to find,
        // so the database lets exactly one of them through; the other has presented a token
        // that was already used, which is what reuse detection is for. In one transaction
        // with the new pair, so a failure to issue it leaves the token unspent.
        await using var transaction = await _db.Database.BeginTransactionAsync();
        var now = DateTime.UtcNow;
        var claimed = await _db.RefreshTokens
            .Where(t => t.Id == existing.Id && t.RevokedAt == null)
            .ExecuteUpdateAsync(set => set.SetProperty(t => t.RevokedAt, now));
        if (claimed == 0)
        {
            await transaction.RollbackAsync();
            _logger.LogWarning("auth.refresh_reuse for {UserId}: a refresh token was presented twice at once; every session ended", existing.UserId);
            await RevokeRefreshTokensAsync(existing.UserId);
            return null;
        }

        var (response, newToken) = await IssueTokensInternalAsync(existing.User, existing.Browser);

        existing.RevokedAt = now;
        existing.ReplacedByTokenId = newToken.Id;
        await _db.SaveChangesAsync();
        await transaction.CommitAsync();

        return response;
    }

    /// <inheritdoc/>
    public async Task LogoutAsync(string refreshToken)
    {
        if (string.IsNullOrEmpty(refreshToken)) return;

        var tokenHash = HashToken(refreshToken);
        var existing = await _db.RefreshTokens.FirstOrDefaultAsync(t => t.TokenHash == tokenHash);
        if (existing == null || existing.RevokedAt != null) return;

        existing.RevokedAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();
    }

    /// <summary>Ends every session of the user: revokes every live refresh token and, in the
    /// same save, moves the session version on, so the access tokens already issued are
    /// refused too instead of working until they run out (FF-SEC-014).</summary>
    private async Task RevokeRefreshTokensAsync(Guid userId)
    {
        var active = await _db.RefreshTokens
            .Where(t => t.UserId == userId && t.RevokedAt == null)
            .ToListAsync();
        foreach (var t in active) t.RevokedAt = DateTime.UtcNow;
        // The tracked user, so a pair issued after this (change-password's) carries the new one.
        var user = await _db.Users.FindAsync(userId);
        if (user != null) user.SessionVersion++;
        await _db.SaveChangesAsync();
        if (user != null) SessionVersions.Remember(_cache, userId, user.SessionVersion);
    }

    /// <summary>Mints a fresh access token + refresh token pair for the given user and persists the refresh token.</summary>
    private async Task<AuthResponseDto> IssueTokensAsync(User user)
    {
        var (response, _) = await IssueTokensInternalAsync(user);
        return response;
    }

    /// <summary>Same as <see cref="IssueTokensAsync"/> but also returns the persisted <see cref="RefreshToken"/> entity, needed by <see cref="RefreshAsync"/> to link the rotation chain.</summary>
    private async Task<(AuthResponseDto Response, RefreshToken Token)> IssueTokensInternalAsync(User user, bool? browser = null)
    {
        // A browser sends Origin on every call to the API (another origin); the app doesn't.
        // A client that sends one anyway only shortens its own session.
        var fromBrowser = browser ?? !string.IsNullOrEmpty(_http?.HttpContext?.Request.Headers.Origin);
        var accessMinutes = int.TryParse(_configuration["Jwt:AccessTokenMinutes"], out var m) ? m : 60;
        var refreshDays = int.TryParse(_configuration["Jwt:RefreshTokenDays"], out var d) ? d : 30;

        var accessToken = GenerateJwtToken(user, accessMinutes);
        var rawRefreshToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

        var newToken = new RefreshToken
        {
            Id = Guid.NewGuid(),
            UserId = user.Id,
            TokenHash = HashToken(rawRefreshToken),
            ExpiresAt = fromBrowser ? DateTime.UtcNow + BrowserRefreshLifetime : DateTime.UtcNow.AddDays(refreshDays),
            Browser = fromBrowser,
        };
        _db.RefreshTokens.Add(newToken);
        await _db.SaveChangesAsync();

        var response = new AuthResponseDto
        {
            Id = user.Id,
            Token = accessToken,
            Expiration = DateTime.UtcNow.AddMinutes(accessMinutes),
            RefreshToken = rawRefreshToken,
            Username = user.UserName,
            Email = user.Email,
            FirstName = user.FirstName,
            LastName = user.LastName,
            DateOfBirth = user.DateOfBirth,
            ProfileImageUrl = user.ProfileImageUrl,
        };

        return (response, newToken);
    }

    private static string HashToken(string raw) =>
        Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(raw)));

    private string GenerateJwtToken(User user, int expireMinutes = 60)
    {
        var jwtKey = _configuration["Jwt:Key"] ?? throw new InvalidOperationException("Jwt:Key configuration is missing.");
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey));
        var credentials = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.UniqueName, user.UserName),
            new Claim(JwtRegisteredClaimNames.Email, user.Email),
            new Claim(SessionVersions.Claim, user.SessionVersion.ToString(), ClaimValueTypes.Integer32)
        };

        var token = new JwtSecurityToken(
            issuer: _configuration["Jwt:Issuer"],
            audience: _configuration["Jwt:Audience"],
            claims: claims,
            expires: DateTime.UtcNow.AddMinutes(expireMinutes),
            signingCredentials: credentials
        );

        return new JwtSecurityTokenHandler().WriteToken(token);
    }
}