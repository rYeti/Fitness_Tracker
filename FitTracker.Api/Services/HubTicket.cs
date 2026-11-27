using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.IdentityModel.Tokens;

namespace FitTracker.Api.Services;

/// <summary>
/// A token that opens the chat hub and nothing else, for one minute (FF-SEC-010).
/// </summary>
/// <remarks>
/// <para>
/// A WebSocket handshake can't carry an Authorization header, so SignalR puts its token in the
/// URL (<c>?access_token=</c>), and a request log keeps URLs. The access token put there is
/// good for an hour on every endpoint. A ticket in its place is good for a minute, and only
/// for <c>/hubs/chat</c>: <see cref="MayBeUsedOn"/> refuses it anywhere else, including the
/// endpoint that mints one. A connection it opened stays open, as one opened with an access
/// token outlives that token.
/// </para>
/// <para>
/// It is a signed token and not a stored, single-use one, because the instance that mints it
/// is not the instance the socket lands on, and they share no memory. Single use would need a
/// database write on every connect and reconnect, which the hub is built to avoid. See
/// docs/security-low-findings-data-chat-platform.md §1.
/// </para>
/// </remarks>
public static class HubTicket
{
    /// <summary>The claim that marks a token as a ticket, and its value.</summary>
    public const string ClaimType = "use";
    public const string ClaimValue = "hub";

    public static readonly TimeSpan Lifetime = TimeSpan.FromSeconds(60);

    public const string HubPath = "/hubs/chat";

    /// <summary>A ticket for <paramref name="userId"/>, signed like an access token. It carries
    /// <paramref name="sessionVersion"/>, the version of the token it was asked for with: a
    /// ticket without one reads as 0 and would be refused for anyone whose sessions have ever
    /// been ended (<see cref="SessionVersions"/>).</summary>
    public static string Mint(IConfiguration configuration, Guid userId, int sessionVersion)
    {
        var key = configuration["Jwt:Key"] ?? throw new InvalidOperationException("Jwt:Key configuration is missing.");
        return new JwtSecurityTokenHandler().WriteToken(new JwtSecurityToken(
            issuer: configuration["Jwt:Issuer"],
            audience: configuration["Jwt:Audience"],
            claims:
            [
                new Claim(JwtRegisteredClaimNames.Sub, userId.ToString()),
                new Claim(ClaimType, ClaimValue),
                new Claim(SessionVersions.Claim, sessionVersion.ToString()),
            ],
            expires: DateTime.UtcNow.Add(Lifetime),
            signingCredentials: new SigningCredentials(
                new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)), SecurityAlgorithms.HmacSha256)));
    }

    /// <summary>Whether a request to <paramref name="path"/> may be made as
    /// <paramref name="caller"/>: always, unless the caller signed in with a ticket, which is
    /// good for the hub only.</summary>
    public static bool MayBeUsedOn(ClaimsPrincipal? caller, PathString path) =>
        !caller.IsHubTicket() || path.StartsWithSegments(HubPath);
}
