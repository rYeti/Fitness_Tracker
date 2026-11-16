using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>Request payload for <c>POST api/Auth/email-change</c>.</summary>
public class EmailChangeRequestDto
{
    /// <summary>The user's current password: the address is a credential, like the password.</summary>
    [Required, MaxLength(128)]
    public string CurrentPassword { get; set; } = string.Empty;

    /// <summary>The address to change to, once it confirms.</summary>
    [Required, EmailAddress, MaxLength(254)]
    public string NewEmail { get; set; } = string.Empty;
}
