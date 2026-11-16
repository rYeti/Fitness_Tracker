using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The persistence rules the client's retry logic leans on. The outbox resends a
/// message with its original id whenever it never saw an ack, so this layer's
/// dedup is the only thing standing between a flaky connection and duplicated
/// messages.
/// </summary>
public class ChatRepositoryTests
{
    private static IChatRepository NewRepository(ChatScenario ctx) => new ChatRepository(ctx.Db);

    [Fact]
    public async Task An_id_belonging_to_another_pair_is_never_returned()
    {
        using var ctx = new ChatScenario();
        var otherClient = ctx.AddUser("Lena", "Fischer");
        var otherRelationship = ctx.AddRelationship(ctx.TrainerId, otherClient.Id);
        var repo = NewRepository(ctx);
        var id = Guid.NewGuid();

        await repo.AddMessageAsync(new ChatMessage
        {
            Id = id,
            TrainerClientId = ctx.Relationship.Id,
            SenderId = ctx.TrainerId,
            Body = "private to robert",
        });

        // Same id presented for a different thread. Matching on id alone would
        // hand back the other pair's message body as if it were this caller's own.
        await Assert.ThrowsAnyAsync<Exception>(() => repo.AddMessageAsync(new ChatMessage
        {
            Id = id,
            TrainerClientId = otherRelationship.Id,
            SenderId = ctx.TrainerId,
            Body = "different message",
        }));

        var stored = Assert.Single(await ctx.Db.ChatMessages.ToListAsync());
        Assert.Equal(ctx.Relationship.Id, stored.TrainerClientId);
    }

}
