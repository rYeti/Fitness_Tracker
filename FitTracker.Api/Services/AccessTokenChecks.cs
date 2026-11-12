using Microsoft.AspNetCore.Authentication.JwtBearer;

namespace FitTracker.Api.Services;

/// <summary>
/// What every signed, unexpired token still has to pass, as <c>JwtBearerEvents.OnTokenValidated</c>
/// (Program.cs). One method, so the tests run the exact checks the API runs.
/// </summary>
public static class AccessTokenChecks
{
    public static async Task ValidateAsync(TokenValidatedContext context)
    {
        // FF-SEC-010: a hub ticket, which is what belongs in the hub's URL, opens the hub only.
        if (!HubTicket.MayBeUsedOn(context.Principal, context.HttpContext.Request.Path))
        {
            context.Fail("A hub ticket is only good for the hub.");
            return;
        }
        // FF-SEC-014: a token from before a password reset or an account deletion is refused.
        await SessionVersions.ValidateAsync(context);
    }
}
