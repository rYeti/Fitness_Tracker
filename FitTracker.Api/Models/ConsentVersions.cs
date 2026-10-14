namespace FitTracker.Api.Models;

/// <summary>Which wording of each consent text the app shows. A client sends the
/// version it showed and the API records it, because Art. 7(1) GDPR puts the burden
/// of proving consent on the operator. See docs/legal-compliance-eu-de.md §7 and §17.</summary>
/// <remarks>shortcut: only the current version is accepted; when a text changes, keep
/// accepting the old one until the builds that show it are gone.</remarks>
public static class ConsentVersions
{
    /// <summary>The health-data consent asked at registration (Art. 9(2)(a)).</summary>
    public const string Health = "1";

    /// <summary>The consent to share health data with a trainer, asked when an invite
    /// code is redeemed.</summary>
    public const string TrainerSharing = "1";
}
