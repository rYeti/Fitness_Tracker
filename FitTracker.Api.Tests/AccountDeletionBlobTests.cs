using Microsoft.AspNetCore.SignalR;
using FitTracker.Api.Hubs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Deleting an account removes its chat attachment rows by foreign-key cascade, which has no
/// idea a bucket exists. These pin that the blobs go with them, for either side of the
/// relationship, and that a bucket failure never fails the deletion.
/// </summary>
public class AccountDeletionBlobTests
{
    private const string Password = "correct-horse";

    private static AuthService Auth(ChatScenario ctx, IChatAttachmentStore store, LiveUpdateNotifier? liveUpdates = null) => new(
        new UserRepository(ctx.Db),
        new ConfigurationBuilder().Build(),
        ctx.Db,
        new NoopEmail(),
        new TrainerLicenceRepository(ctx.Db),
        store,
        NullLogger<AuthService>.Instance,
        new NoProgressPhotos(),
        new NoSubscriptions(),
        liveUpdates: liveUpdates);

    private static void GivePassword(ChatScenario ctx, User user)
    {
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(Password);
        ctx.Db.SaveChanges();
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Deleting_either_side_deletes_the_blobs_of_every_attachment_in_the_relationship(bool deleteTrainer)
    {
        using var ctx = new ChatScenario();
        var store = new InMemoryChatAttachmentStore();
        var fromTrainer = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        var fromClient = ctx.AddAttachment(ctx.Relationship.Id, ctx.ClientId);
        store.SeedObject(fromTrainer.ObjectKey, 1024);
        store.SeedObject(fromClient.ObjectKey, 1024);

        var other = ctx.AddRelationship(ctx.AddUser("Mara", "Vogel").Id, ctx.AddUser("Jon", "Berg").Id);
        var unrelated = ctx.AddAttachment(other.Id, other.TrainerId);
        store.SeedObject(unrelated.ObjectKey, 1024);

        var leaving = deleteTrainer ? ctx.Trainer : ctx.Client;
        GivePassword(ctx, leaving);

        Assert.True(await Auth(ctx, store).DeleteAccountAsync(leaving.Id, Password));

        Assert.Contains(fromTrainer.ObjectKey, store.DeletedKeys);
        Assert.Contains(fromClient.ObjectKey, store.DeletedKeys);
        Assert.DoesNotContain(unrelated.ObjectKey, store.DeletedKeys);
        Assert.Contains(unrelated.ObjectKey, store.Objects.Keys);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Deleting_either_side_takes_both_open_connections_out_of_the_chats_group(bool deleteTrainer)
    {
        // FF-SEC-019. The relationship row goes with the account, so the pair is read before
        // the delete; afterwards nothing says who the account chatted with.
        using var ctx = new ChatScenario();
        var connections = new ChatConnections();
        connections.Add(ctx.TrainerId, "trainer-console");
        connections.Add(ctx.ClientId, "client-phone");
        var groups = new RemovedGroups();
        var notifier = new LiveUpdateNotifier(
            ctx.Db, new HubContext(groups), null!, connections, NullLogger<LiveUpdateNotifier>.Instance);
        var leaving = deleteTrainer ? ctx.Trainer : ctx.Client;
        GivePassword(ctx, leaving);
        var group = ChatHub.GroupName(ctx.TrainerId, ctx.ClientId);

        Assert.True(await Auth(ctx, new InMemoryChatAttachmentStore(), notifier).DeleteAccountAsync(leaving.Id, Password));

        Assert.Equal([("trainer-console", group), ("client-phone", group)], groups.Removed);
    }

    private sealed class HubContext(IGroupManager groups) : IHubContext<ChatHub>
    {
        public IHubClients Clients => throw new NotSupportedException();
        public IGroupManager Groups => groups;
    }

    private sealed class RemovedGroups : IGroupManager
    {
        public List<(string connectionId, string groupName)> Removed { get; } = [];

        public Task AddToGroupAsync(string connectionId, string groupName, CancellationToken cancellationToken = default) =>
            throw new NotSupportedException();

        public Task RemoveFromGroupAsync(string connectionId, string groupName, CancellationToken cancellationToken = default)
        {
            Removed.Add((connectionId, groupName));
            return Task.CompletedTask;
        }
    }

    [Fact]
    public async Task A_bucket_failure_does_not_fail_the_deletion()
    {
        using var ctx = new ChatScenario();
        ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        GivePassword(ctx, ctx.Trainer);

        Assert.True(await Auth(ctx, new ThrowingStore()).DeleteAccountAsync(ctx.TrainerId, Password));
        Assert.Null(await ctx.Db.Users.FindAsync(ctx.TrainerId));
    }

    private sealed class ThrowingStore : IChatAttachmentStore
    {
        public bool IsConfigured => true;
        public Uri CreateUploadUrl(string objectKey, TimeSpan ttl, string? contentType = null) => throw new NotSupportedException();
        public Uri CreateDownloadUrl(string objectKey, TimeSpan ttl) => throw new NotSupportedException();
        public Task<long?> GetObjectLengthAsync(string objectKey, CancellationToken cancellationToken = default) => throw new NotSupportedException();
        public Task DeleteManyAsync(IReadOnlyList<string> objectKeys, CancellationToken cancellationToken = default) => throw new InvalidOperationException("bucket down");
        public Task<IReadOnlyList<string>> ListKeysAsync(string prefix, CancellationToken cancellationToken = default) => throw new NotSupportedException();
    }

    private sealed class NoopEmail : IEmailService
    {
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
    }
}
