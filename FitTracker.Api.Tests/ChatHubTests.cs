using System.Data.Common;
using System.Security.Claims;
using FitTracker.Api.Data;
using FitTracker.Api.DTOs;
using FitTracker.Api.Hubs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Pins the hub's <em>return value</em>, which is the part of its contract the
/// C# compiler cannot see and the Flutter client cannot do without.
/// </summary>
/// <remarks>
/// <para>
/// <see cref="ChatHub.SendMessage"/> shipped as <c>Task</c> rather than
/// <c>Task&lt;ChatMessageDto&gt;</c>. It compiled, it persisted the message, it
/// broadcast the message — and every send from the app failed anyway, because a
/// hub method with no return value completes the invocation with no result and
/// the client reads that as "no acknowledgement". The message was delivered and
/// the sender was shown a failure for it.
/// </para>
/// <para>
/// Nothing in the existing suite could catch that: the controller tests never
/// touch the hub, and the Flutter fake returns an ack unconditionally because it
/// was written against the same roadmap the hub was supposed to implement. A
/// test has to assert on what the hub hands <em>back</em>, not just on what ends
/// up in the table.
/// </para>
/// </remarks>
public class ChatHubTests
{
    private static ChatHub NewHub(ChatScenario ctx, Guid? callerId, out RecordingClients clients) =>
        NewHub(ctx, callerId, out clients, out _);

    private static ChatHub NewHub(
        ChatScenario ctx,
        Guid? callerId,
        out RecordingClients clients,
        out RecordingPushDispatcher pushes,
        ITrainerLicenceRepository? licences = null,
        ITrainerClientService? relationships = null,
        IMemoryCache? cache = null,
        ChatSendLimiter? sends = null,
        ChatConnections? connections = null,
        string connectionId = "test-connection")
    {
        var trainerClientRepo = new TrainerClientRepository(ctx.Db);
        var trainerClientService = relationships ?? RelationshipsIn(ctx.Db);
        clients = new RecordingClients();
        pushes = new RecordingPushDispatcher();

        return new ChatHub(
            trainerClientService,
            new ChatService(trainerClientRepo, new ChatRepository(ctx.Db)),
            pushes,
            NewAttachmentService(ctx, trainerClientService),
            licences ?? new TrainerLicenceRepository(ctx.Db),
            cache ?? NewCache(),
            sends ?? new ChatSendLimiter(),
            connections ?? new ChatConnections(),
            NullLogger<ChatHub>.Instance)
        {
            Context = new FakeHubCallerContext(callerId, connectionId: connectionId),
            Clients = clients,
            Groups = new RecordingGroups(),
        };
    }

    /// <summary>A cache of its own for each hub, unless a test shares one, as the instance's
    /// hubs do.</summary>
    private static MemoryCache NewCache() => new(new MemoryCacheOptions());

    private static TrainerClientService RelationshipsIn(AppDbContext db) =>
        new(new TrainerClientRepository(db), new TrainerLicenceRepository(db), new TrainerNutrientPinRepository(db),
            new UserNutrientPinRepository(db), new RevenueCatSubscriptionRepository(db));

    private static ChatAttachmentService NewAttachmentService(ChatScenario ctx, ITrainerClientService trainerClientService) =>
        new(
            new InMemoryChatAttachmentStore(),
            new ChatAttachmentRepository(ctx.Db),
            trainerClientService,
            new ConfigurationBuilder().Build(),
            NullLogger<ChatAttachmentService>.Instance);

    [Fact]
    public async Task SendMessage_returns_the_persisted_message_as_the_ack()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        var messageId = Guid.NewGuid();

        ChatMessageDto ack = await hub.SendMessage(ctx.ClientId, "how did the last set feel?", messageId, iv: "iv-1", encryptionVersion: 1);

        // The id is the client's, unchanged: it is what lets a resend after a
        // dropped ack be recognised as the same message rather than a new one.
        Assert.Equal(messageId, ack.Id);
        Assert.Equal("how did the last set feel?", ack.Body);
        Assert.Equal(ctx.TrainerId, ack.SenderId);
        Assert.Equal(ctx.TrainerId, ack.TrainerId);
        Assert.Equal(ctx.ClientId, ack.ClientId);
        Assert.NotEqual(default, ack.SentAt);
    }

    [Fact]
    public async Task SendMessage_returns_an_ack_when_the_client_is_the_sender()
    {
        using var ctx = new ChatScenario();
        // The trainee passes their trainer's id as "the other party" — the hub
        // resolves which side is which, so both roles must get an ack back.
        var hub = NewHub(ctx, ctx.ClientId, out _);
        var messageId = Guid.NewGuid();

        var ack = await hub.SendMessage(ctx.TrainerId, "sore but good", messageId, iv: "iv-1", encryptionVersion: 1);

        Assert.Equal(messageId, ack.Id);
        Assert.Equal(ctx.ClientId, ack.SenderId);
        Assert.Equal(ctx.TrainerId, ack.TrainerId);
        Assert.Equal(ctx.ClientId, ack.ClientId);
    }

    [Fact]
    public async Task SendMessage_broadcasts_to_the_pairs_group()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out var clients);

        await hub.SendMessage(ctx.ClientId, "hello robert", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        var (group, method, args) = Assert.Single(clients.Sent);
        Assert.Equal($"chat:{ctx.TrainerId}:{ctx.ClientId}", group);
        Assert.Equal("ReceiveMessage", method);
        // The broadcast payload is the same DTO the caller gets, which is what
        // lets the client dedupe the two copies by id.
        Assert.Equal("hello robert", Assert.IsType<ChatMessageDto>(Assert.Single(args)).Body);
    }

    [Fact]
    public async Task A_resend_with_the_same_id_acks_the_original_row()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        var messageId = Guid.NewGuid();

        var first = await hub.SendMessage(ctx.ClientId, "did you see my form?", messageId, iv: "iv-1", encryptionVersion: 1);
        // What the outbox does after a dropped ack: same id, same body, again.
        var second = await hub.SendMessage(ctx.ClientId, "did you see my form?", messageId, iv: "iv-1", encryptionVersion: 1);

        Assert.Equal(first.Id, second.Id);
        Assert.Equal(first.SentAt, second.SentAt);
        Assert.Single(ctx.Db.ChatMessages.Where(m => m.Id == messageId));
    }

    [Fact]
    public async Task A_user_sending_more_than_the_minute_allows_is_refused_and_nothing_is_stored()
    {
        // FF-SEC-008: each send stores a row and queues a push, so a script could flood a phone.
        using var ctx = new ChatScenario();
        var sends = new ChatSendLimiter();
        var hub = NewHub(ctx, ctx.TrainerId, out _, out var pushes, sends: sends);
        for (var i = 0; i < 60; i++)
            await hub.SendMessage(ctx.ClientId, $"set {i}", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        var refused = await Assert.ThrowsAsync<HubException>(
            () => hub.SendMessage(ctx.ClientId, "one more", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1));

        Assert.Equal("rate_limited", refused.Message);
        Assert.Equal(60, ctx.Db.ChatMessages.Count());
        // The client it was sent to has its own budget.
        var reply = NewHub(ctx, ctx.ClientId, out _, out _, sends: sends);
        await reply.SendMessage(ctx.TrainerId, "got them", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);
    }

    [Fact]
    public async Task A_user_outside_the_relationship_is_refused()
    {
        using var ctx = new ChatScenario();
        var stranger = ctx.AddUser("Mara", "Vogel");
        var hub = NewHub(ctx, stranger.Id, out _);

        await Assert.ThrowsAsync<HubException>(
            () => hub.SendMessage(ctx.ClientId, "let me in", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1));
        Assert.Empty(ctx.Db.ChatMessages);
    }

    [Fact]
    public async Task A_token_carrying_only_sub_is_accepted()
    {
        using var ctx = new ChatScenario();
        var trainerClientRepo = new TrainerClientRepository(ctx.Db);
        var trainerClientService = new TrainerClientService(
            trainerClientRepo, new TrainerLicenceRepository(ctx.Db), new TrainerNutrientPinRepository(ctx.Db),
            new UserNutrientPinRepository(ctx.Db), new RevenueCatSubscriptionRepository(ctx.Db));
        var hub = new ChatHub(
            trainerClientService,
            new ChatService(trainerClientRepo, new ChatRepository(ctx.Db)),
            new RecordingPushDispatcher(),
            NewAttachmentService(ctx, trainerClientService),
            new TrainerLicenceRepository(ctx.Db),
            NewCache(),
            new ChatSendLimiter(),
            new ChatConnections(),
            NullLogger<ChatHub>.Instance)
        {
            // ChatController already falls back to "sub"; the hub read only
            // NameIdentifier and threw on exactly the tokens the controller
            // served happily, so one entry point worked and the other didn't for
            // the same signed-in user.
            Context = new FakeHubCallerContext(ctx.TrainerId, claimType: "sub"),
            Clients = new RecordingClients(),
            Groups = new RecordingGroups(),
        };

        var ack = await hub.SendMessage(ctx.ClientId, "still here", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        Assert.Equal(ctx.TrainerId, ack.SenderId);
    }

    [Fact]
    public async Task An_unauthenticated_caller_gets_a_hub_exception_not_a_crash()
    {
        using var ctx = new ChatScenario();
        var trainerClientRepo = new TrainerClientRepository(ctx.Db);
        var trainerClientService = new TrainerClientService(
            trainerClientRepo, new TrainerLicenceRepository(ctx.Db), new TrainerNutrientPinRepository(ctx.Db),
            new UserNutrientPinRepository(ctx.Db), new RevenueCatSubscriptionRepository(ctx.Db));
        var hub = new ChatHub(
            trainerClientService,
            new ChatService(trainerClientRepo, new ChatRepository(ctx.Db)),
            new RecordingPushDispatcher(),
            NewAttachmentService(ctx, trainerClientService),
            new TrainerLicenceRepository(ctx.Db),
            NewCache(),
            new ChatSendLimiter(),
            new ChatConnections(),
            NullLogger<ChatHub>.Instance)
        {
            Context = new FakeHubCallerContext(userId: null),
            Clients = new RecordingClients(),
            Groups = new RecordingGroups(),
        };

        // A HubException reaches the client as a readable message. The
        // NullReferenceException it replaces arrived as an opaque
        // "an unexpected error occurred".
        await Assert.ThrowsAsync<HubException>(
            () => hub.SendMessage(ctx.ClientId, "who am i", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1));
    }

    [Fact]
    public async Task JoinClientGroup_puts_both_sides_in_the_same_group()
    {
        using var ctx = new ChatScenario();
        var trainerGroups = new RecordingGroups();
        var clientGroups = new RecordingGroups();
        var trainerClientRepo = new TrainerClientRepository(ctx.Db);
        var trainerClientService = new TrainerClientService(
            trainerClientRepo, new TrainerLicenceRepository(ctx.Db), new TrainerNutrientPinRepository(ctx.Db),
            new UserNutrientPinRepository(ctx.Db), new RevenueCatSubscriptionRepository(ctx.Db));

        ChatHub HubFor(Guid callerId, RecordingGroups groups) => new(
            trainerClientService,
            new ChatService(trainerClientRepo, new ChatRepository(ctx.Db)),
            new RecordingPushDispatcher(),
            NewAttachmentService(ctx, trainerClientService),
            new TrainerLicenceRepository(ctx.Db),
            NewCache(),
            new ChatSendLimiter(),
            new ChatConnections(),
            NullLogger<ChatHub>.Instance)
        {
            Context = new FakeHubCallerContext(callerId),
            Clients = new RecordingClients(),
            Groups = groups,
        };

        await HubFor(ctx.TrainerId, trainerGroups).JoinClientGroup(ctx.ClientId);
        await HubFor(ctx.ClientId, clientGroups).JoinClientGroup(ctx.TrainerId);

        // Each side passes the *other* party's id and they still land in one
        // group — that symmetry is the whole reason one hub serves both roles.
        Assert.Equal(trainerGroups.Added, clientGroups.Added);
        Assert.Equal($"chat:{ctx.TrainerId}:{ctx.ClientId}", Assert.Single(trainerGroups.Added).groupName);
    }


    [Fact]
    public async Task SendMessage_pushes_to_the_recipient_and_not_the_sender()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _, out var pushes);

        await hub.SendMessage(ctx.ClientId, "how did the last set feel?", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        // The hub had never needed to name a recipient before — every other
        // operation on it is symmetric between the two parties.
        var push = Assert.Single(pushes.Queued);
        Assert.Equal(ctx.ClientId, push.recipientId);
        Assert.Equal(ctx.TrainerId, push.senderId);
        // The ciphertext, not the message. This assertion is the one that would
        // catch a well-meaning change putting a readable preview back into the
        // push payload.
        Assert.Equal("how did the last set feel?", push.body.Ciphertext);
        Assert.Equal("iv-1", push.body.Iv);
        Assert.Equal(1, push.body.EncryptionVersion);
    }

    [Fact]
    public async Task The_recipient_is_the_trainer_when_the_client_sends()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.ClientId, out _, out var pushes);

        await hub.SendMessage(ctx.TrainerId, "sore but good", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        var push = Assert.Single(pushes.Queued);
        Assert.Equal(ctx.TrainerId, push.recipientId);
        Assert.Equal(ctx.ClientId, push.senderId);
    }

    [Fact]
    public async Task A_refused_send_pushes_nothing()
    {
        using var ctx = new ChatScenario();
        var stranger = ctx.AddUser("Mara", "Vogel");
        var hub = NewHub(ctx, stranger.Id, out _, out var pushes);

        await Assert.ThrowsAsync<HubException>(
            () => hub.SendMessage(ctx.ClientId, "let me in", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1));

        // Authorisation is checked before anything is persisted or queued, so a
        // stranger cannot make someone else's phone buzz.
        Assert.Empty(pushes.Queued);
    }

    [Fact]
    public async Task SendMessageV2_commits_attachments_belonging_to_the_pair()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        var attachment = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        var messageId = Guid.NewGuid();

        await hub.SendMessageV2(
            ctx.ClientId, "check this out", messageId, iv: "iv-1", encryptionVersion: 1,
            attachmentIds: [attachment.Id]);

        var committed = ctx.Db.ChatAttachments.Single(a => a.Id == attachment.Id);
        Assert.Equal(messageId, committed.MessageId);
        Assert.NotNull(committed.CommittedAt);
    }

    [Fact]
    public async Task SendMessageV2_skips_an_attachment_from_another_pair_without_failing_the_send()
    {
        using var ctx = new ChatScenario();
        var otherClient = ctx.AddUser("Petra", "Voss");
        var otherRelationship = ctx.AddRelationship(ctx.TrainerId, otherClient.Id);
        var foreignAttachment = ctx.AddAttachment(otherRelationship.Id, ctx.TrainerId);
        var hub = NewHub(ctx, ctx.TrainerId, out _);

        var ack = await hub.SendMessageV2(
            ctx.ClientId, "check this out", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1,
            attachmentIds: [foreignAttachment.Id]);

        // The send still succeeds — bookkeeping must never cost the message.
        Assert.NotEqual(default, ack.SentAt);
        var stillUncommitted = ctx.Db.ChatAttachments.Single(a => a.Id == foreignAttachment.Id);
        Assert.Null(stillUncommitted.CommittedAt);
        Assert.Null(stillUncommitted.MessageId);
    }

    [Fact]
    public async Task A_replayed_SendMessageV2_does_not_recommit_an_already_committed_attachment()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        var attachment = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        var messageId = Guid.NewGuid();

        await hub.SendMessageV2(
            ctx.ClientId, "check this out", messageId, iv: "iv-1", encryptionVersion: 1,
            attachmentIds: [attachment.Id]);
        var firstCommittedAt = ctx.Db.ChatAttachments.Single(a => a.Id == attachment.Id).CommittedAt;

        // The outbox always resends on a lost ack, same messageId, same attachmentIds.
        await hub.SendMessageV2(
            ctx.ClientId, "check this out", messageId, iv: "iv-1", encryptionVersion: 1,
            attachmentIds: [attachment.Id]);

        var row = ctx.Db.ChatAttachments.Single(a => a.Id == attachment.Id);
        Assert.Equal(firstCommittedAt, row.CommittedAt);
        Assert.Equal(messageId, row.MessageId);
    }

    [Fact]
    public async Task The_five_argument_SendMessage_still_works_after_SendMessageV2_was_added()
    {
        // The regression that matters: SignalR binds by position and arity, so
        // adding attachmentIds directly to SendMessage would have broken every
        // already-shipped client outright rather than merely ignoring the new
        // argument. This is why SendMessage delegates to SendMessageV2 instead
        // of growing a parameter.
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);

        var ack = await hub.SendMessage(ctx.ClientId, "still five args", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1);

        Assert.Equal("still five args", ack.Body);
    }

    [Fact]
    public async Task A_trainer_who_asks_joins_their_trainer_group()
    {
        // Live updates (docs/sync-architecture.md, part four) ride the socket the console
        // already holds for chat. The console asks to join after every connect and reconnect;
        // the licence is what the hub checks.
        using var ctx = new ChatScenario();
        ctx.Db.TrainerLicences.Add(new TrainerLicence { TrainerId = ctx.TrainerId });
        ctx.Db.SaveChanges();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;

        // Returns normally, which the console reads as done.
        await hub.JoinTrainerGroup();

        Assert.Equal([("test-connection", $"trainer:{ctx.TrainerId}")], groups.Added);
    }

    [Fact]
    public async Task Connecting_joins_no_group_and_reads_nothing()
    {
        // A licensed trainer, so a join made at connect would show here. It used to be made
        // there, for every connection: a licence query on each connect and reconnect of every
        // trainee's coach chat, and a trainer's own trainee-app socket in the group, receiving
        // every event about their clients. Only the console asks.
        using var ctx = new ChatScenario();
        ctx.Db.TrainerLicences.Add(new TrainerLicence { TrainerId = ctx.TrainerId });
        ctx.Db.SaveChanges();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;
        ctx.Queries.Reset();

        await hub.OnConnectedAsync();

        Assert.Empty(groups.Added);
        Assert.Equal(0, ctx.Queries.Count);
    }

    // ── FF-SEC-019: a relationship that ends takes its chat's group with it ──

    /// <summary>The hub context a controller or service reaches the groups through.</summary>
    private sealed class HubContext(IGroupManager groups) : IHubContext<ChatHub>
    {
        public IHubClients Clients => throw new NotSupportedException();
        public IGroupManager Groups => groups;
    }

    private static LiveUpdateNotifier NotifierOver(ChatScenario ctx, ChatConnections connections, IGroupManager groups) =>
        new(ctx.Db, new HubContext(groups), null!, connections, NullLogger<LiveUpdateNotifier>.Instance);

    [Fact]
    public async Task Ending_a_relationship_takes_both_sides_open_connections_out_of_its_group()
    {
        // Joined while Active, as only an Active pair can. Nothing took a connection out
        // again, so the group outlived the relationship for as long as the socket stayed open.
        using var ctx = new ChatScenario();
        var connections = new ChatConnections();
        var trainer = NewHub(ctx, ctx.TrainerId, out _, out _, connections: connections, connectionId: "trainer-console");
        var client = NewHub(ctx, ctx.ClientId, out _, out _, connections: connections, connectionId: "client-phone");
        var bystander = NewHub(ctx, ctx.AddUser("Bea", "Stander").Id, out _, out _, connections: connections, connectionId: "someone-else");
        foreach (var hub in new[] { trainer, client, bystander }) await hub.OnConnectedAsync();
        var groups = new RecordingGroups();

        await NotifierOver(ctx, connections, groups).ConversationEndedAsync(ctx.TrainerId, ctx.ClientId);

        var group = ChatHub.GroupName(ctx.TrainerId, ctx.ClientId);
        Assert.Equal([("trainer-console", group), ("client-phone", group)], groups.Removed);
    }

    [Fact]
    public async Task A_second_code_from_the_same_trainer_leaves_their_chat_group_alone()
    {
        // The join replaced the client's relationship with that same trainer by a new Active
        // one, so their chat carries on and its sockets must stay in the group.
        using var ctx = new ChatScenario();
        var connections = new ChatConnections();
        connections.Add(ctx.ClientId, "client-phone");
        connections.Add(ctx.TrainerId, "trainer-console");
        var groups = new RecordingGroups();
        var other = ctx.AddUser("Mara", "Lind").Id;
        var joins = JoinAnswering(new AcceptInviteOutcome
        {
            Status = AcceptInviteStatus.Ok,
            Relationship = new TrainerClientResponseDto { TrainerId = ctx.TrainerId, ClientId = ctx.ClientId },
            ReplacedTrainerIds = [ctx.TrainerId, other],
        });
        var controller = new FitTracker.Api.Controllers.TrainerClientController(
            joins, null!, NotifierOver(ctx, connections, groups), new ConfigurationBuilder().Build())
        {
            ControllerContext = new Microsoft.AspNetCore.Mvc.ControllerContext
            {
                HttpContext = new Microsoft.AspNetCore.Http.DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity([new Claim("sub", ctx.ClientId.ToString())], "test")),
                },
            },
        };

        await controller.JoinTrainer("ABCD2345", null);

        // Only the trainer the join ended loses the chat.
        Assert.Equal([("client-phone", ChatHub.GroupName(other, ctx.ClientId))], groups.Removed);
    }

    private static ITrainerClientService JoinAnswering(AcceptInviteOutcome outcome)
    {
        var service = System.Reflection.DispatchProxy.Create<ITrainerClientService, JoinStub>();
        ((JoinStub)(object)service).Outcome = outcome;
        return service;
    }

    /// <summary>An <see cref="ITrainerClientService"/> that only answers a join.</summary>
    public class JoinStub : System.Reflection.DispatchProxy
    {
        public AcceptInviteOutcome Outcome { get; set; } = new();

        protected override object? Invoke(System.Reflection.MethodInfo? method, object?[]? args) =>
            method?.Name == nameof(ITrainerClientService.AcceptInviteAsync)
                ? Task.FromResult(Outcome)
                : throw new NotSupportedException(method?.Name);
    }

    [Fact]
    public async Task A_connection_that_closed_is_forgotten()
    {
        using var ctx = new ChatScenario();
        var connections = new ChatConnections();
        var hub = NewHub(ctx, ctx.ClientId, out _, out _, connections: connections);
        await hub.OnConnectedAsync();

        await hub.OnDisconnectedAsync(null);

        Assert.Empty(connections.Of(ctx.ClientId));
    }

    [Fact]
    public async Task A_group_store_that_fails_never_fails_the_removal()
    {
        using var ctx = new ChatScenario();
        var connections = new ChatConnections();
        connections.Add(ctx.ClientId, "client-phone");

        // RecordingHub-style: Groups throws. The relationship has already ended.
        var notifier = new LiveUpdateNotifier(
            ctx.Db, new HubContext(null!), null!, connections, NullLogger<LiveUpdateNotifier>.Instance);

        await notifier.ConversationEndedAsync(ctx.TrainerId, ctx.ClientId);
    }

    [Fact]
    public async Task After_a_removal_nothing_is_sent_into_the_pairs_group()
    {
        // The other half, and the one that holds across instances: the group is named by the
        // two user ids, and a send into it needs that pair to be Active when it is made.
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out var clients);
        await new TrainerClientRepository(ctx.Db).RemoveRelationshipAsync(ctx.Relationship.Id, ctx.ClientId);

        await Assert.ThrowsAsync<HubException>(() =>
            hub.SendMessage(ctx.ClientId, "ciphertext", Guid.NewGuid(), iv: "iv-1", encryptionVersion: 1));

        Assert.Empty(clients.Sent);
    }

    [Fact]
    public async Task A_non_trainer_who_asks_joins_no_group()
    {
        // The client has an Active trainer, and chats over the same hub; holding a licence is
        // what makes someone a trainer, not having a relationship.
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.ClientId, out _);
        hub.Groups = groups;

        // Returns normally: asking again would find no licence again, so there is nothing
        // for the console to retry.
        await hub.JoinTrainerGroup();

        Assert.Empty(groups.Added);
    }

    [Fact]
    public async Task A_trainer_without_a_licence_who_asks_joins_no_group()
    {
        // ChatScenario's trainer has a client and no licence: only a licence makes a trainer.
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;

        await hub.JoinTrainerGroup();

        Assert.Empty(groups.Added);
    }

    [Fact]
    public async Task A_join_whose_licence_read_fails_asks_to_be_retried()
    {
        // A transient database error as the console connects. The hub used to log it and
        // return normally, which the console took for a join, so it sat outside its group,
        // hearing no ClientDataChanged, for as long as that connection lived. A HubException is
        // what tells the console to ask again.
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _, out _, licences: new FailingLicences());
        hub.Groups = groups;

        var refused = await Assert.ThrowsAsync<HubException>(hub.JoinTrainerGroup);

        Assert.Empty(groups.Added);
        // What went wrong is logged; the caller is told only that the join failed.
        Assert.DoesNotContain(FailingLicences.Detail, refused.Message);
    }

    [Fact]
    public async Task A_join_whose_group_add_fails_asks_to_be_retried()
    {
        using var ctx = new ChatScenario();
        ctx.Db.TrainerLicences.Add(new TrainerLicence { TrainerId = ctx.TrainerId });
        ctx.Db.SaveChanges();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = new RecordingGroups { Fails = true };

        await Assert.ThrowsAsync<HubException>(hub.JoinTrainerGroup);
    }

    [Fact]
    public async Task A_trainers_second_join_reads_no_licence()
    {
        // A send on the same connection waits behind this call, since SignalR runs one call per
        // connection at a time, and the console joins after every connect and reconnect. Each
        // call gets a new hub, so what is remembered lives in the instance's cache.
        using var ctx = new ChatScenario();
        ctx.Db.TrainerLicences.Add(new TrainerLicence { TrainerId = ctx.TrainerId });
        ctx.Db.SaveChanges();
        using var cache = NewCache();
        var first = new RecordingGroups();
        var again = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _, out _, cache: cache);
        hub.Groups = first;
        await hub.JoinTrainerGroup();
        hub = NewHub(ctx, ctx.TrainerId, out _, out _, cache: cache);
        hub.Groups = again;
        ctx.Queries.Reset();

        await hub.JoinTrainerGroup();

        Assert.Equal(0, ctx.Queries.Count);
        Assert.Equal([("test-connection", $"trainer:{ctx.TrainerId}")], again.Added);
    }

    [Fact]
    public async Task Only_a_licence_found_is_remembered_and_only_for_its_holder()
    {
        // A no would give every signed-in user who asks a place in the cache, to save a read the
        // console's gate already makes rare. And the trainer's yes is theirs alone.
        using var ctx = new ChatScenario();
        ctx.Db.TrainerLicences.Add(new TrainerLicence { TrainerId = ctx.TrainerId });
        ctx.Db.SaveChanges();
        using var cache = NewCache();
        await NewHub(ctx, ctx.TrainerId, out _, out _, cache: cache).JoinTrainerGroup();

        foreach (var attempt in new[] { 1, 2 })
        {
            var groups = new RecordingGroups();
            var hub = NewHub(ctx, ctx.ClientId, out _, out _, cache: cache);
            hub.Groups = groups;
            ctx.Queries.Reset();

            await hub.JoinTrainerGroup();

            Assert.Empty(groups.Added);
            Assert.Equal(1, ctx.Queries.Count);
        }
    }

    [Fact]
    public async Task A_caller_whose_id_cant_be_read_is_not_asked_to_retry()
    {
        // Asking again would read the same token. A normal return is the console's "done".
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, callerId: null, out _);
        hub.Groups = groups;

        await hub.JoinTrainerGroup();

        Assert.Empty(groups.Added);
    }

    // ── JoinConversations ─────────────────────────────────────────────────────
    // What a client calls to join its conversations again after each connect. A refusal is an
    // answer, so the client stops asking; only a failure is an exception, and means ask again.

    [Fact]
    public async Task JoinConversations_joins_the_allowed_and_names_the_refused()
    {
        using var ctx = new ChatScenario();
        var second = ctx.AddUser("Petra", "Voss");
        ctx.AddRelationship(ctx.TrainerId, second.Id);
        // The relationship the review found retried every minute: it ended while the console
        // was open.
        var former = ctx.AddUser("Jonas", "Weber");
        ctx.AddRelationship(ctx.TrainerId, former.Id, TrainerClientStatus.Revoked);
        var stranger = ctx.AddUser("Mara", "Vogel");
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;

        // Returns, rather than throwing, for the ids it refuses.
        var refused = await hub.JoinConversations([ctx.ClientId, former.Id, second.Id, stranger.Id]);

        // Lower-case and hyphenated, as the console's endpoints write a client's id.
        Assert.Equal([former.Id.ToString("D"), stranger.Id.ToString("D")], refused);
        Assert.All(refused, id => Assert.Matches("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id));
        Assert.Equal(
            new[] { $"chat:{ctx.TrainerId}:{ctx.ClientId}", $"chat:{ctx.TrainerId}:{second.Id}" }.Order(),
            groups.Added.Select(added => added.groupName).Order());
        Assert.All(groups.Added, added => Assert.Equal("test-connection", added.connectionId));
    }

    [Fact]
    public async Task JoinConversations_asks_one_query_however_many_it_is_given()
    {
        // It replaces one JoinClientGroup per conversation, up to two queries each, run one after
        // another while a send on the same connection waited behind them.
        using var ctx = new ChatScenario();
        var others = Enumerable.Range(1, 6).Select(i => ctx.AddUser("Client", $"No{i}")).ToList();
        foreach (var client in others.Take(3)) ctx.AddRelationship(ctx.TrainerId, client.Id);
        var coach = ctx.AddUser("Lena", "Brandt");
        ctx.AddRelationship(coach.Id, ctx.TrainerId); // the trainer's own trainer, joined from the client side
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;
        ctx.Queries.Reset();

        var refused = await hub.JoinConversations([ctx.ClientId, coach.Id, .. others.Select(o => o.Id)]);

        Assert.Equal(1, ctx.Queries.Count);
        Assert.Equal(5, groups.Added.Count);
        Assert.Contains(("test-connection", $"chat:{coach.Id}:{ctx.TrainerId}"), groups.Added);
        Assert.Equal(3, refused.Length);
    }

    [Fact]
    public async Task JoinConversations_joins_from_either_side_of_the_pair()
    {
        // Each side names the other and both land in one group, as with JoinClientGroup.
        using var ctx = new ChatScenario();
        var trainerGroups = new RecordingGroups();
        var clientGroups = new RecordingGroups();
        var trainerHub = NewHub(ctx, ctx.TrainerId, out _);
        trainerHub.Groups = trainerGroups;
        var clientHub = NewHub(ctx, ctx.ClientId, out _);
        clientHub.Groups = clientGroups;

        Assert.Empty(await trainerHub.JoinConversations([ctx.ClientId]));
        Assert.Empty(await clientHub.JoinConversations([ctx.TrainerId]));

        Assert.Equal($"chat:{ctx.TrainerId}:{ctx.ClientId}", Assert.Single(trainerGroups.Added).groupName);
        Assert.Equal(trainerGroups.Added, clientGroups.Added);
    }

    [Fact]
    public async Task JoinConversations_joins_the_group_JoinClientGroup_joins()
    {
        // Two people who each train the other have two conversations. JoinClientGroup has always
        // taken the one where the caller is the trainer, and a join again after a reconnect has
        // to land where the first join did.
        using var ctx = new ChatScenario();
        ctx.AddRelationship(ctx.ClientId, ctx.TrainerId);
        var once = new RecordingGroups();
        var again = new RecordingGroups();
        var first = NewHub(ctx, ctx.ClientId, out _);
        first.Groups = once;
        var rejoin = NewHub(ctx, ctx.ClientId, out _);
        rejoin.Groups = again;

        await first.JoinClientGroup(ctx.TrainerId);
        await rejoin.JoinConversations([ctx.TrainerId]);

        Assert.Equal($"chat:{ctx.ClientId}:{ctx.TrainerId}", Assert.Single(once.Added).groupName);
        Assert.Equal(once.Added, again.Added);
    }

    [Fact]
    public async Task JoinConversations_whose_lookup_fails_asks_for_the_batch_again()
    {
        // A database error, not a refusal: the client can only tell the two apart by how the
        // call ends.
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _, out _, relationships: RelationshipsIn(ctx.NewContext(new FailingReads())));
        hub.Groups = groups;

        var failed = await Assert.ThrowsAsync<HubException>(() => hub.JoinConversations([ctx.ClientId]));

        Assert.Empty(groups.Added);
        // What went wrong is logged; the caller is told only that the join failed.
        Assert.DoesNotContain(FailingReads.Detail, failed.Message);
    }

    [Fact]
    public async Task JoinConversations_whose_group_add_fails_asks_for_the_batch_again()
    {
        using var ctx = new ChatScenario();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = new RecordingGroups { Fails = true };

        await Assert.ThrowsAsync<HubException>(() => hub.JoinConversations([ctx.ClientId]));
    }

    [Fact]
    public async Task JoinConversations_takes_each_conversation_once()
    {
        using var ctx = new ChatScenario();
        var stranger = ctx.AddUser("Mara", "Vogel");
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;

        var refused = await hub.JoinConversations([ctx.ClientId, stranger.Id, ctx.ClientId, stranger.Id]);

        Assert.Equal([stranger.Id.ToString("D")], refused);
        Assert.Single(groups.Added);
    }

    [Fact]
    public async Task JoinConversations_refuses_a_batch_over_the_cap_before_asking_anything()
    {
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;
        var atCap = Enumerable.Range(0, ChatHub.MaxConversationsPerJoin).Select(_ => Guid.NewGuid()).ToArray();

        // At the cap it answers: none of these is anyone, so each is refused.
        Assert.Equal(ChatHub.MaxConversationsPerJoin, (await hub.JoinConversations(atCap)).Length);
        // Duplicates are removed before counting.
        Assert.Equal(ChatHub.MaxConversationsPerJoin, (await hub.JoinConversations([.. atCap, atCap[0]])).Length);

        ctx.Queries.Reset();
        await Assert.ThrowsAsync<HubException>(() => hub.JoinConversations([.. atCap, Guid.NewGuid()]));
        Assert.Equal(0, ctx.Queries.Count);
        Assert.Empty(groups.Added);

        // A client reaching the cap could never join again, so it keeps its headroom over the
        // largest tier's seats. If a tier outgrows this, raise the cap: one SignalR message
        // holds about 800 ids.
        Assert.True(ChatHub.MaxConversationsPerJoin >= 2 * Enum.GetValues<LicenceTier>().Max(LicencePlanCatalog.SeatsFor));
    }

    [Fact]
    public async Task JoinConversations_with_nothing_to_join_asks_nothing()
    {
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, ctx.TrainerId, out _);
        hub.Groups = groups;
        ctx.Queries.Reset();

        Assert.Empty(await hub.JoinConversations([]));

        Assert.Equal(0, ctx.Queries.Count);
        Assert.Empty(groups.Added);
    }

    [Fact]
    public async Task JoinConversations_refuses_every_id_for_a_caller_whose_id_cant_be_read()
    {
        // Nobody has a relationship with them, and asking again would read the same token.
        using var ctx = new ChatScenario();
        var groups = new RecordingGroups();
        var hub = NewHub(ctx, callerId: null, out _);
        hub.Groups = groups;
        ctx.Queries.Reset();

        Assert.Equal([ctx.ClientId.ToString("D")], await hub.JoinConversations([ctx.ClientId]));

        Assert.Equal(0, ctx.Queries.Count);
        Assert.Empty(groups.Added);
    }

    // ── Minimal SignalR harness ───────────────────────────────────────────────
    // Hand-written rather than mocked: the project has no mocking library, and
    // these only need to record what the hub did with them.

    /// <summary>
    /// Stands in for the real dispatcher, which detaches a task and opens its own
    /// DI scope — untestable in-process, and not what these tests are about. What
    /// matters here is only that the hub queued the right push for the right
    /// person.
    /// </summary>
    private sealed class RecordingPushDispatcher : IChatPushDispatcher
    {
        public List<(Guid recipientId, Guid senderId, Guid messageId, EncryptedChatBody body)> Queued { get; } = [];

        public void Queue(Guid recipientId, Guid senderId, Guid messageId, EncryptedChatBody body) =>
            Queued.Add((recipientId, senderId, messageId, body));
    }

    /// <summary>A licence table that can't be read: the database connection dropped.</summary>
    private sealed class FailingLicences : ITrainerLicenceRepository
    {
        /// <summary>What went wrong, which must stay in the log and never reach the caller.</summary>
        public const string Detail = "connection to 10.20.0.3:5432 was reset by peer";

        private static Task<T> Fail<T>() => Task.FromException<T>(new InvalidOperationException(Detail));

        public Task<TrainerLicence?> GetByTrainerAsync(Guid trainerId) => Fail<TrainerLicence?>();
        public Task<TrainerLicence> CreateFreeAsync(Guid trainerId) => Fail<TrainerLicence>();
        public Task<TrainerLicence?> GetBySubscriptionAsync(string stripeSubscriptionId) => Fail<TrainerLicence?>();
        public Task<TrainerLicence?> GetByCustomerAsync(string stripeCustomerId) => Fail<TrainerLicence?>();
        public Task SaveAsync(TrainerLicence licence) => Fail<object?>();
    }

    /// <summary>A database whose every read fails, as one whose connection dropped would.</summary>
    private sealed class FailingReads : DbCommandInterceptor
    {
        /// <summary>What went wrong, which must stay in the log and never reach the caller.</summary>
        public const string Detail = "connection to 10.20.0.3:5432 was reset by peer";

        public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(
            DbCommand command, CommandEventData eventData, InterceptionResult<DbDataReader> result,
            CancellationToken cancellationToken = default) =>
            throw new InvalidOperationException(Detail);
    }

    private sealed class FakeHubCallerContext(
        Guid? userId, string? claimType = null, string connectionId = "test-connection") : HubCallerContext
    {
        private readonly ClaimsPrincipal _user = userId is null
            ? new ClaimsPrincipal(new ClaimsIdentity())
            : new ClaimsPrincipal(new ClaimsIdentity(
                [new Claim(claimType ?? ClaimTypes.NameIdentifier, userId.Value.ToString())],
                authenticationType: "Test"));

        public override string ConnectionId => connectionId;
        public override string? UserIdentifier => userId?.ToString();
        public override ClaimsPrincipal? User => _user;
        public override IDictionary<object, object?> Items { get; } = new Dictionary<object, object?>();
        public override IFeatureCollection Features { get; } = new FeatureCollection();
        public override CancellationToken ConnectionAborted => CancellationToken.None;
        public override void Abort() { }
    }

    private sealed class RecordingGroups : IGroupManager
    {
        public List<(string connectionId, string groupName)> Added { get; } = [];
        public List<(string connectionId, string groupName)> Removed { get; } = [];

        /// <summary>Makes every add throw, as a group store that can't be reached would.</summary>
        public bool Fails { get; init; }

        public Task AddToGroupAsync(string connectionId, string groupName, CancellationToken cancellationToken = default)
        {
            if (Fails) throw new InvalidOperationException("group store unavailable");
            Added.Add((connectionId, groupName));
            return Task.CompletedTask;
        }

        public Task RemoveFromGroupAsync(string connectionId, string groupName, CancellationToken cancellationToken = default)
        {
            Removed.Add((connectionId, groupName));
            return Task.CompletedTask;
        }
    }

    private sealed class RecordingClients : IHubCallerClients
    {
        public List<(string target, string method, object?[] args)> Sent { get; } = [];

        private IClientProxy Proxy(string target) => new RecordingProxy(target, Sent);

        public IClientProxy All => Proxy("all");
        public IClientProxy Caller => Proxy("caller");
        public IClientProxy Others => Proxy("others");

        public IClientProxy AllExcept(IReadOnlyList<string> excludedConnectionIds) => Proxy("all-except");
        public IClientProxy Client(string connectionId) => Proxy($"client:{connectionId}");
        public IClientProxy Clients(IReadOnlyList<string> connectionIds) => Proxy("clients");
        public IClientProxy Group(string groupName) => Proxy(groupName);
        public IClientProxy GroupExcept(string groupName, IReadOnlyList<string> excludedConnectionIds) => Proxy(groupName);
        public IClientProxy Groups(IReadOnlyList<string> groupNames) => Proxy("groups");
        public IClientProxy OthersInGroup(string groupName) => Proxy(groupName);
        public IClientProxy User(string userId) => Proxy($"user:{userId}");
        public IClientProxy Users(IReadOnlyList<string> userIds) => Proxy("users");

        private sealed class RecordingProxy(
            string target,
            List<(string target, string method, object?[] args)> sink) : IClientProxy
        {
            public Task SendCoreAsync(string method, object?[] args, CancellationToken cancellationToken = default)
            {
                sink.Add((target, method, args));
                return Task.CompletedTask;
            }
        }
    }
}
