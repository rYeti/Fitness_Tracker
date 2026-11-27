using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using FitTracker.Api.Services;
using Microsoft.Extensions.Configuration;
using Microsoft.IdentityModel.Tokens;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-010: the token in the hub's URL ends up in the request log. A ticket there must be
/// worth a minute on the hub, not an hour on everything.
/// </summary>
public class HubTicketTests
{
    public static readonly IConfiguration Jwt = new ConfigurationBuilder()
        .AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:Key"] = "test-signing-key-that-is-long-enough-for-hs256",
            ["Jwt:Issuer"] = "forgeform-tests",
            ["Jwt:Audience"] = "forgeform-tests",
        })
        .Build();

    /// <summary>Validates as Program.cs does: issuer, audience, lifetime and signature, with
    /// no clock skew.</summary>
    public static ClaimsPrincipal Validate(string token, DateTime? now = null) =>
        new JwtSecurityTokenHandler().ValidateToken(token, new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = Jwt["Jwt:Issuer"],
            ValidAudience = Jwt["Jwt:Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(Jwt["Jwt:Key"]!)),
            ClockSkew = TimeSpan.Zero,
            LifetimeValidator = now is null
                ? null
                : (_, expires, _, _) => expires > now,
        }, out _);

    [Fact]
    public void A_ticket_names_its_user_and_opens_the_hub_only()
    {
        var userId = Guid.NewGuid();

        var caller = Validate(HubTicket.Mint(Jwt, userId, 0));

        Assert.True(caller.TryGetUserId(out var read));
        Assert.Equal(userId, read);
        Assert.True(caller.IsHubTicket());
        // The negotiate request and the socket itself.
        Assert.True(HubTicket.MayBeUsedOn(caller, "/hubs/chat/negotiate"));
        Assert.True(HubTicket.MayBeUsedOn(caller, "/hubs/chat"));
        // Nothing else: not data, not a new ticket, not a path that only starts the same.
        Assert.False(HubTicket.MayBeUsedOn(caller, "/api/Meal"));
        Assert.False(HubTicket.MayBeUsedOn(caller, "/api/Chat/hub-ticket"));
        Assert.False(HubTicket.MayBeUsedOn(caller, "/hubs/chatter"));
    }

    [Fact]
    public void A_ticket_is_refused_a_minute_later()
    {
        var ticket = HubTicket.Mint(Jwt, Guid.NewGuid(), 0);

        Validate(ticket, DateTime.UtcNow.AddSeconds(55));
        Assert.Throws<SecurityTokenInvalidLifetimeException>(() => Validate(ticket, DateTime.UtcNow.AddSeconds(61)));
    }

    [Fact]
    public void An_access_token_is_not_a_ticket_and_is_good_everywhere()
    {
        // What shipped apps still put in the hub's URL, and what every endpoint takes.
        var caller = new ClaimsPrincipal(new ClaimsIdentity(
            [new Claim(ClaimTypes.NameIdentifier, Guid.NewGuid().ToString())], authenticationType: "Test"));

        Assert.False(caller.IsHubTicket());
        Assert.True(HubTicket.MayBeUsedOn(caller, "/api/Meal"));
        Assert.True(HubTicket.MayBeUsedOn(caller, "/hubs/chat"));
        Assert.True(HubTicket.MayBeUsedOn(null, "/api/Meal"));
    }
}
