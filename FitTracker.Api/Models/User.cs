namespace FitTracker.Api.Models;

/// <summary>Represents a registered user of the application.</summary>
public class User
{
    /// <summary>
    /// The unique identifier for the user.
    /// </summary>
    public Guid Id { get; set; }
    /// <summary>
    /// The first name of the user.
    /// </summary>
    public string FirstName { get; set; } = string.Empty;
    /// <summary>
    /// The last name of the user.
    /// </summary>
    public string LastName { get; set; } = string.Empty;

    /// <summary>
    /// The email address of the user.
    /// </summary>
    public string Email { get; set; } = string.Empty;

    /// <summary>
    /// The username of the user, which is used for authentication and identification purposes.
    /// </summary>
    public string UserName { get; set; } = string.Empty;

    /// <summary>
    /// The hashed password of the user, which is used for authentication purposes. It is important to store passwords securely by hashing them before saving to the database.
    /// </summary>
    public string PasswordHash { get; set; } = string.Empty;

    /// <summary>
    /// The date and time when the user account was created. This property is automatically set to
    /// the current UTC date and time when a new user is created, providing a timestamp for when the account was established.
    /// </summary>
    public DateTime Created { get; set; } = DateTime.UtcNow;

    /// <summary>
    /// The date of birth of the user, which can be used for age verification
    /// </summary>
    public DateTime DateOfBirth { get; set; }

    /// <summary>Optional URL of the user's profile image.</summary>
    public string? ProfileImageUrl { get; set; }

    /// <summary>The user's current profile picture, or null for none. The bytes are in the
    /// attachment store under <c>avatar/{Id:N}/{AvatarId:N}</c>; a new picture is a new id, so a key
    /// never changes what it holds and a device may keep a copy by it. Not <see cref="ProfileImageUrl"/>,
    /// which takes any address a client sends and is shown nowhere. docs/profile-pictures.md.</summary>
    public Guid? AvatarId { get; set; }

    /// <summary>When the user gave explicit consent to the processing of their health
    /// data (Art. 9(2)(a) GDPR). Null for an account that hasn't yet: the app asks
    /// once, and the status endpoint says so (<c>HealthConsentRequired</c>).</summary>
    public DateTime? HealthConsentAt { get; set; }

    /// <summary>Moved on whenever every session of the user is ended (password reset or change,
    /// email change, a refresh token presented twice). An access token carries the value it
    /// was issued under and is refused once they differ: see <c>SessionVersions</c>.</summary>
    public int SessionVersion { get; set; }

    /// <summary>When the user proved the address reaches them: the registration link's button,
    /// a confirmed email change, or (for accounts from before the check existed) the migration
    /// that introduced it. Null until then. Nothing is refused while it is null (the gentle rule,
    /// issue #200); the status answer tells the app to ask (<c>EmailUnconfirmed</c>).</summary>
    public DateTime? EmailConfirmedAt { get; set; }

    /// <summary>Which wording of the consent was accepted: a <see cref="ConsentVersions"/> value.</summary>
    public string? HealthConsentVersion { get; set; }
}