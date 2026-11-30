using System.Security.Claims;
using FitTracker.Api.Controllers;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Xunit;

namespace FitTracker.Api.Tests;

public class TrainerConsoleDateRequiredTests
{
    private static TrainerConsoleController SignedIn() =>
        new(null!, null!, null!, null!, null!)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity(
                        [new Claim(ClaimTypes.NameIdentifier, Guid.NewGuid().ToString())], "Test")),
                },
            },
        };

    // A missing date used to bind to 0001-01-01 and throw inside the service: a 500 that
    // told the caller nothing. It is the caller's mistake, so it is answered as one.
    [Fact]
    public async Task NutritionSummaryWithoutADateIsRefusedNotAServerError()
    {
        var answer = await SignedIn().GetClientNutritionSummary(Guid.NewGuid(), null);

        Assert.IsType<BadRequestObjectResult>(answer);
    }

    [Fact]
    public async Task WorkoutHistoryWithoutADateIsRefusedNotAServerError()
    {
        var answer = await SignedIn().GetClientWorkoutHistory(Guid.NewGuid(), null);

        Assert.IsType<BadRequestObjectResult>(answer);
    }
}
