using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Exercises the controller with a signed-in user, because one of the two defects
/// this suite was written for lives in the call it makes rather than in anything
/// below it: the service takes <c>(trainerId, clientId, range)</c> and the
/// controller passed the first two the other way round. Both are <see cref="Guid"/>,
/// so nothing but a test that reads real rows back can catch it.
/// </summary>
public class ChatControllerTests
{
    private static ChatController NewController(ChatScenario ctx, Guid callerId)
    {
        var trainerClientRepo = new TrainerClientRepository(ctx.Db);
        var controller = new ChatController(
            new ChatService(trainerClientRepo, new ChatRepository(ctx.Db)),
            // Licensing gates invites and seats, not chat; the real repository is
            // passed rather than a stub so this stays honest if that changes.
            new TrainerClientService(
                trainerClientRepo, new TrainerLicenceRepository(ctx.Db), new TrainerNutrientPinRepository(ctx.Db),
                new UserNutrientPinRepository(ctx.Db), new RevenueCatSubscriptionRepository(ctx.Db)),
            HubTicketTests.Jwt)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity(
                        [new Claim(ClaimTypes.NameIdentifier, callerId.ToString())],
                        authenticationType: "Test")),
                },
            },
        };
        return controller;
    }

    private static T OkValue<T>(IActionResult result)
    {
        var ok = Assert.IsType<OkObjectResult>(result);
        return Assert.IsAssignableFrom<T>(ok.Value!);
    }

    [Fact]
    public async Task History_for_a_pair_the_caller_is_not_part_of_is_unauthorized()
    {
        using var ctx = new ChatScenario();
        var stranger = ctx.AddUser("Ivy", "Stone");
        var controller = NewController(ctx, ctx.TrainerId);

        Assert.IsType<UnauthorizedResult>(await controller.chatHistory(stranger.Id, 50));
    }

}
