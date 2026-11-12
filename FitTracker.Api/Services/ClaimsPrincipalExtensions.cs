using System.Security.Claims;

namespace FitTracker.Api.Services;

/// <summary>Reading the signed-in user from their claims.</summary>
public static class ClaimsPrincipalExtensions
{
    /// <summary>
    /// The signed-in user's id: the <see cref="ClaimTypes.NameIdentifier"/> claim, or the bare
    /// <c>sub</c> when there is none, parsed as a <see cref="Guid"/>.
    /// </summary>
    /// <remarks>
    /// The one reading of a caller's id, for every controller, filter, middleware and hub.
    /// Tokens minted by the OAuth path carry the id as a bare <c>sub</c>. The hub once read
    /// <c>NameIdentifier</c> alone and threw on a token the controllers accepted, one entry
    /// point working and another not for the same signed-in user, because the parse had been
    /// copied and one copy had drifted. The first claim found is the one parsed. A
    /// <c>NameIdentifier</c> that isn't a GUID is a failure, not a reason to try <c>sub</c>.
    /// <para>
    /// The all-zero GUID is a failure too. It names nobody: a user's id is minted with
    /// <see cref="Guid.NewGuid"/> when they register, so no token issued to a user carries
    /// it. Five controllers used to check for it themselves and answer 404, and the rest went
    /// on to read or write the data of a user who doesn't exist. Refused here, it is 401
    /// everywhere, like any other token without a user in it, and no caller needs a check of
    /// its own.
    /// </para>
    /// </remarks>
    /// <returns>False when <paramref name="user"/> is null, carries neither claim, its claim
    /// isn't a GUID, or that GUID is <see cref="Guid.Empty"/>.</returns>
    public static bool TryGetUserId(this ClaimsPrincipal? user, out Guid id)
    {
        var claim = user?.FindFirst(ClaimTypes.NameIdentifier) ?? user?.FindFirst("sub");
        return Guid.TryParse(claim?.Value, out id) && id != Guid.Empty;
    }

    /// <summary>The session version the caller's token was issued with
    /// (<see cref="SessionVersions"/>). A token from before the claim existed has none and
    /// reads as 0, which is what every account started at, so a deploy signs nobody out.</summary>
    public static int SessionVersion(this ClaimsPrincipal? user) =>
        int.TryParse(user?.FindFirst(SessionVersions.Claim)?.Value, out var version) ? version : 0;

    /// <summary>Whether the caller signed in with a <see cref="HubTicket"/> rather than an
    /// access token. Here because this file holds every read of a caller's claims.</summary>
    public static bool IsHubTicket(this ClaimsPrincipal? user) =>
        user?.HasClaim(HubTicket.ClaimType, HubTicket.ClaimValue) ?? false;
}
