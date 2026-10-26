using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories.Interfaces;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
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

    public AuthService(IUserRepository userRepository, IConfiguration configuration, AppDbContext db, IEmailService emailService, ITrainerLicenceRepository licences, IChatAttachmentStore chatAttachmentStore, ILogger<AuthService> logger, IProgressPhotoService progressPhotos, ISubscriptionCanceller subscriptions)
    {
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

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> LoginAsync(string username, string password)
    {
        var user = await _userRepository.GetUserByUsernameAsync(username);
        if (user == null)
        {
            return null; // Return null if user is not found
        }

        var passwordValid = BCrypt.Net.BCrypt.Verify(password, user.PasswordHash);
        if (!passwordValid)
        {
            return null; // Return null if password is invalid
        }

        return await IssueTokensAsync(user);
    }

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> RegisterAsync(string username, string email, string password, string firstName, string lastName, DateTime dateOfBirth, string? healthConsentVersion, AccountType accountType = AccountType.Trainee)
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

        return await IssueTokensAsync(newUser);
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
    public async Task<UpdateProfileResult> UpdateProfileAsync(Guid userId, Guid? sessionId, string? currentPassword, string firstName, string lastName, string email, DateTime dateOfBirth, string? profileImageUrl)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return new(UpdateProfileStatus.NotFound);

        // This answer carries a new refresh token, so it may only come from a session that
        // could still get one by refreshing: the refresh token minted beside the access token
        // must be live. Without this, an access token that outlived a reset or a password
        // change minted itself a fresh 30 days here. docs/security-profile-and-session.md.
        var session = await FindLiveSessionAsync(userId, sessionId);
        if (session == null) return new(UpdateProfileStatus.SessionEnded);

        // The email is where a reset link goes, so changing it changes who can recover the
        // account: it takes the password. An unchanged email (what older builds always resend)
        // does not.
        if (email != user.Email
            && (string.IsNullOrEmpty(currentPassword) || !BCrypt.Net.BCrypt.Verify(currentPassword, user.PasswordHash)))
            return new(UpdateProfileStatus.PasswordRequired);

        user.FirstName = firstName;
        user.LastName = lastName;
        user.Email = email;
        user.DateOfBirth = DateTime.SpecifyKind(dateOfBirth, DateTimeKind.Utc);
        user.ProfileImageUrl = profileImageUrl;

        await _userRepository.UpdateUserAsync(user);

        // Rotated like a refresh, so the session keeps one live token: if this was a stolen
        // access token, the owner's next refresh presents the old one and reuse detection ends both.
        var (response, newToken) = await IssueTokensInternalAsync(user);
        session.RevokedAt = DateTime.UtcNow;
        session.ReplacedByTokenId = newToken.Id;
        await _db.SaveChangesAsync();

        return new(UpdateProfileStatus.Updated, response);
    }

    /// <inheritdoc/>
    public async Task<bool> IsSessionLiveAsync(Guid userId, Guid? sessionId) =>
        await FindLiveSessionAsync(userId, sessionId) != null;

    private async Task<RefreshToken?> FindLiveSessionAsync(Guid userId, Guid? sessionId) =>
        sessionId == null
            ? null
            : await _db.RefreshTokens.FirstOrDefaultAsync(t =>
                t.Id == sessionId && t.UserId == userId && t.RevokedAt == null && t.ExpiresAt > DateTime.UtcNow);

    /// <inheritdoc/>
    public async Task<AuthResponseDto?> ChangePasswordAsync(Guid userId, string currentPassword, string newPassword)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return null;

        if (!BCrypt.Net.BCrypt.Verify(currentPassword, user.PasswordHash)) return null;

        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(newPassword);
        await _userRepository.UpdateUserAsync(user);

        // Every other session goes, with every push token and chat key; the caller gets a fresh
        // pair so this device stays in, and registers both again (auth_provider.changePassword).
        await EndEverySessionAsync(userId);
        return await IssueTokensAsync(user);
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteAccountAsync(Guid userId, string password)
    {
        var user = await _userRepository.GetUserByIdAsync(userId);
        if (user == null) return false;

        if (!BCrypt.Net.BCrypt.Verify(password, user.PasswordHash)) return false;

        // First, and allowed to throw: a subscription that outlives its account keeps billing
        // someone who can no longer sign in to cancel it. docs/legal-compliance-eu-de.md §8d.
        await _subscriptions.CancelAllAsync(userId);

        // The user's cascade removes the photo rows and knows nothing of the bucket. Before the user
        // goes, so a process that dies between the two leaves an account that can be deleted again
        // rather than blobs nobody can name. It never throws: docs/trainer-progress-photos.md.
        await _progressPhotos.DeleteAllAsync(userId);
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

        await _userRepository.DeleteUserAsync(userId);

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

        var resetLink = $"{resetBaseUrl}?token={Uri.EscapeDataString(rawToken)}";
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

        // A reset is often "someone else is in my account": end every session.
        await EndEverySessionAsync(resetToken.UserId);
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
            await EndEverySessionAsync(existing.UserId);
            return null;
        }

        if (existing.ExpiresAt <= DateTime.UtcNow) return null;

        var (response, newToken) = await IssueTokensInternalAsync(existing.User);

        existing.RevokedAt = DateTime.UtcNow;
        existing.ReplacedByTokenId = newToken.Id;
        await _db.SaveChangesAsync();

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

    /// <summary>Ends every session of the user: revokes each live refresh token, signing out
    /// all their devices once their access tokens (short-lived) run out, and forgets every push
    /// token and chat device key registered under the account.</summary>
    /// <remarks>The last two are what this exists for as much as the first. A push token keeps
    /// receiving the account's chat ciphertext, and a chat key keeps being wrapped for, with no
    /// session behind either, so an intruder's phone would read every new message long after the
    /// reset that was meant to throw them out. The owner's own devices put theirs back the next
    /// time they sign in or start (push on every launch, the chat key from
    /// <c>ChatKeyStore.ensureRegistered</c>), with the same key pair, so no history is lost.
    /// docs/security-revocation-reach.md.</remarks>
    private async Task EndEverySessionAsync(Guid userId)
    {
        var active = await _db.RefreshTokens
            .Where(t => t.UserId == userId && t.RevokedAt == null)
            .ToListAsync();
        foreach (var t in active) t.RevokedAt = DateTime.UtcNow;
        _db.DeviceTokens.RemoveRange(await _db.DeviceTokens.Where(d => d.UserId == userId).ToListAsync());
        _db.UserChatKeys.RemoveRange(await _db.UserChatKeys.Where(k => k.UserId == userId).ToListAsync());
        await _db.SaveChangesAsync();
    }

    /// <summary>Mints a fresh access token + refresh token pair for the given user and persists the refresh token.</summary>
    private async Task<AuthResponseDto> IssueTokensAsync(User user)
    {
        var (response, _) = await IssueTokensInternalAsync(user);
        return response;
    }

    /// <summary>Same as <see cref="IssueTokensAsync"/> but also returns the persisted <see cref="RefreshToken"/> entity, needed by <see cref="RefreshAsync"/> to link the rotation chain.</summary>
    private async Task<(AuthResponseDto Response, RefreshToken Token)> IssueTokensInternalAsync(User user)
    {
        var accessMinutes = int.TryParse(_configuration["Jwt:AccessTokenMinutes"], out var m) ? m : 60;
        var refreshDays = int.TryParse(_configuration["Jwt:RefreshTokenDays"], out var d) ? d : 30;

        var refreshTokenId = Guid.NewGuid();
        var accessToken = GenerateJwtToken(user, refreshTokenId, accessMinutes);
        var rawRefreshToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

        var newToken = new RefreshToken
        {
            Id = refreshTokenId,
            UserId = user.Id,
            TokenHash = HashToken(rawRefreshToken),
            ExpiresAt = DateTime.UtcNow.AddDays(refreshDays),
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

    private string GenerateJwtToken(User user, Guid sessionId, int expireMinutes = 60)
    {
        var jwtKey = _configuration["Jwt:Key"] ?? throw new InvalidOperationException("Jwt:Key configuration is missing.");
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey));
        var credentials = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new[]
        {
            new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
            new Claim(JwtRegisteredClaimNames.UniqueName, user.UserName),
            new Claim(JwtRegisteredClaimNames.Email, user.Email),
            // The refresh token minted with this access token: what lets an endpoint ask whether
            // the session behind a still-valid access token has ended (UpdateProfileAsync).
            new Claim(JwtRegisteredClaimNames.Sid, sessionId.ToString()),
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