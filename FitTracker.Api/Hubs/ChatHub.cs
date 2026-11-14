using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.Extensions.Caching.Memory;

namespace FitTracker.Api.Hubs;

[Authorize]
public class ChatHub(
    ITrainerClientService trainerClientService,
    IChatService chatService,
    IChatPushDispatcher pushDispatcher,
    IChatAttachmentService attachmentService,
    ITrainerLicenceRepository licences,
    IMemoryCache cache,
    ChatSendLimiter sends,
    ChatConnections connections,
    ILogger<ChatHub> logger) : Hub
{
    private ITrainerClientService TrainerClientService { get; } = trainerClientService;
    private IChatService ChatService { get; } = chatService;
    private IChatPushDispatcher PushDispatcher { get; } = pushDispatcher;
    private IChatAttachmentService AttachmentService { get; } = attachmentService;
    private ITrainerLicenceRepository Licences { get; } = licences;
    private IMemoryCache Cache { get; } = cache;
    private ChatSendLimiter Sends { get; } = sends;
    private ILogger<ChatHub> Logger { get; } = logger;
    private ChatConnections Connections { get; } = connections;

    /// <summary>The group of one trainer's chat with one client. Named by the two user ids, so
    /// only a send made while that pair is Active reaches it (<see cref="SendMessageV2"/>).</summary>
    public static string GroupName(Guid trainerId, Guid clientId) => $"chat:{trainerId}:{clientId}";

    /// <summary>Remembers the connection under its user, so a relationship that ends can take
    /// it out of the conversation's group (<see cref="LiveUpdateNotifier.ConversationEndedAsync"/>).
    /// Nothing is joined and nothing is read here.</summary>
    public override Task OnConnectedAsync()
    {
        if (Context.User.TryGetUserId(out var userId)) Connections.Add(userId, Context.ConnectionId);
        return base.OnConnectedAsync();
    }

    public override Task OnDisconnectedAsync(Exception? exception)
    {
        if (Context.User.TryGetUserId(out var userId)) Connections.Remove(userId, Context.ConnectionId);
        return base.OnDisconnectedAsync(exception);
    }

    /// <summary>The group a trainer's console connections join (<see cref="JoinTrainerGroup"/>),
    /// which <c>ClientDataChanged</c> is sent to. See docs/sync-architecture.md, part four.</summary>
    public static string TrainerGroup(Guid trainerId) => $"trainer:{trainerId}";

    /// <summary>
    /// Puts the calling connection in its user's own group, <see cref="TrainerGroup"/>, where
    /// the live updates about their clients' data arrive — if its user holds a trainer licence.
    /// For anyone else it does nothing.
    /// </summary>
    /// <remarks>
    /// <para>
    /// Live updates ride the socket the console already holds for chat, rather than a second
    /// hub: a second socket would be a second connection holding a Cloud Run instance awake
    /// for as long as the console is open.
    /// </para>
    /// <para>
    /// The Trainer Console calls this after every connect and every reconnect. A reconnect is
    /// a new connection, and SignalR forgets a connection's groups with it. Nothing joins at
    /// connect: that cost a licence query on every connection and every automatic reconnect,
    /// including every trainee's coach-chat socket, which could never match. It also put a
    /// trainer's own trainee-app socket in the group, so their phone received every event about
    /// their clients and ignored it. The console is the only reader of these events, so only
    /// the console joins.
    /// </para>
    /// <para>
    /// Holding a licence is what makes someone a trainer (docs/trainer-licensing.md), so that
    /// is the check, not having clients and not any role claim. The group says nothing about
    /// which clients. That is decided per event, against the client's Active relationships at
    /// the moment it is sent (<c>LiveUpdateNotifier</c>). The group is an address, not a
    /// permission, and a connection in it can only be the trainer's own, because the id comes
    /// from their token. CLAUDE.md records this as the one exception to tying group membership
    /// to Active relationships.
    /// </para>
    /// <para>
    /// How it ends tells the console what to do next. A normal return means there is nothing
    /// more to do: the connection joined, or its user holds no licence and has nothing to
    /// join, or its id can't be read, which asking again won't change. A
    /// <see cref="HubException"/> means the join failed because the licence read or the group
    /// add threw, and the console asks again, with backoff. This used to log the failure and
    /// return normally, which the console read as a join, so a transient database error as it
    /// connected left it outside the group for the life of the connection: hours, for a
    /// console left open. The exception says only that the join failed. What went wrong is
    /// logged here and never sent to the caller. Chat on the same socket doesn't depend on
    /// this call, whichever way it ends.
    /// </para>
    /// <para>
    /// Chat doesn't wait for this call, but a send can wait behind it: SignalR runs one call
    /// per connection at a time, so a send made while the licence is being read waits for the
    /// read. So a licence, once found, is remembered (<see cref="HoldsLicenceAsync"/>), and the
    /// same trainer's joins after the first on this instance read nothing.
    /// </para>
    /// </remarks>
    /// <exception cref="HubException">The join failed and should be asked for again.</exception>
    public async Task JoinTrainerGroup()
    {
        if (!Context.User.TryGetUserId(out var userId)) return;
        try
        {
            if (!await HoldsLicenceAsync(userId)) return;
            await Groups.AddToGroupAsync(Context.ConnectionId, TrainerGroup(userId));
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Could not add trainer {UserId}'s connection to their group.", userId);
            throw new HubException("Could not join live updates. Try again.");
        }
    }

    /// <summary>How long this instance remembers that a user holds a trainer licence.</summary>
    /// <remarks>It isn't a freshness bound: a licence is never taken away. It bounds the memory,
    /// to the trainers whose consoles joined in the last hour.</remarks>
    private static readonly TimeSpan LicenceRemembered = TimeSpan.FromHours(1);

    /// <summary>
    /// Whether <paramref name="userId"/> holds a trainer licence. A licence found is remembered
    /// on this instance for <see cref="LicenceRemembered"/>, so a console joining again after a
    /// reconnect reads nothing.
    /// </summary>
    /// <remarks>
    /// <para>
    /// Remembering a yes is safe because nothing takes a licence away. It is created at
    /// registration and nowhere else. A lapsed one is kept, read-only
    /// (docs/trainer-licensing.md), and still joins. The one way a licence goes is with its
    /// account, and the account's relationships go with it, so a join the cache still lets
    /// through in the hour after that is to a group nothing is sent to.
    /// </para>
    /// <para>
    /// A no is not remembered. Only the console calls <see cref="JoinTrainerGroup"/>, and its
    /// gate lets only a trainer in, so a no is rare and remembering it saves next to nothing,
    /// while it would give every signed-in user who asks a place in this cache. A read that
    /// throws is not remembered either, and the next join reads again.
    /// </para>
    /// </remarks>
    private async Task<bool> HoldsLicenceAsync(Guid userId)
    {
        var key = (nameof(HoldsLicenceAsync), userId);
        if (Cache.TryGetValue(key, out _)) return true;
        if (await Licences.GetByTrainerAsync(userId) == null) return false;

        Cache.Set(key, true, LicenceRemembered);
        return true;
    }

    /// <summary>
    /// Adds the caller's connection to the SignalR group for their chat with
    /// <paramref name="clientId"/>. Callable by either the trainer or the
    /// client side of the pair — <see cref="ITrainerClientService.ResolvePairAsync"/>
    /// figures out which one the caller is.
    /// </summary>
    /// <remarks>
    /// Kept as it is for the apps already shipped, which call it by this name and arity. It can
    /// only refuse by throwing, which a caller can't tell from a failed lookup;
    /// <see cref="JoinConversations"/> answers a refusal instead, for any number of
    /// conversations at once.
    /// </remarks>
    public async Task JoinClientGroup(Guid clientId)
    {
        var userId = GetUserId();
        var (trainerId, actualClientId, ok) = await TrainerClientService.ResolvePairAsync(userId, clientId);

        if (!ok) throw new HubException("Not authorized for this chat.");

        await Groups.AddToGroupAsync(Context.ConnectionId, GroupName(trainerId, actualClientId));
    }

    /// <summary>
    /// The most conversations one <see cref="JoinConversations"/> call may name, after
    /// duplicates are removed.
    /// </summary>
    /// <remarks>
    /// A trainer's conversations are bounded by their seats: the largest tier has 100
    /// (<see cref="LicencePlanCatalog"/>), and a licence can be comped above its tier by hand.
    /// A trainee adds their own trainer, and a client may still hold a conversation whose
    /// relationship ended, until the first refusal tells it to let go. 500 is five times the
    /// largest tier. It also fits one SignalR message: an id is 39 bytes of JSON, so 500 are
    /// about 20 KB, inside the default 32 KB this hub keeps. A message over that limit closes
    /// the connection instead of failing the call, so the cap has to bite first. Only a broken
    /// or hostile client reaches it.
    /// </remarks>
    public const int MaxConversationsPerJoin = 500;

    /// <summary>
    /// Adds the calling connection to the group of each conversation in
    /// <paramref name="otherPartyIds"/> it may join, and names the ones it may not.
    /// </summary>
    /// <remarks>
    /// <para>
    /// A group belongs to a connection id, and every connect is a new one, so a client joins
    /// every conversation again after each connect and reconnect. It used to call
    /// <see cref="JoinClientGroup"/> once per conversation, at one or two queries each, one
    /// after another, and a chat send on the same connection waited behind all of them,
    /// because SignalR runs one call per connection at a time. This is one call and one query,
    /// whatever the number (<see cref="ITrainerClientService.ResolvePairsAsync"/>). Each
    /// conversation's group is the one <see cref="JoinClientGroup"/> joins, and the caller may
    /// be on either side of the pair.
    /// </para>
    /// <para>
    /// How it ends tells the client what to do next. It returns the ids it refused, because the
    /// caller has no Active relationship with that user on either side, as lower-case,
    /// hyphenated GUIDs, each once, in the order asked; an empty array means every one was
    /// joined. A refusal is an
    /// answer, not a failure: asking again would get the same one, so the client stops asking.
    /// <see cref="JoinClientGroup"/> could only refuse by throwing, which the client couldn't tell
    /// from a database error, so a conversation whose relationship had ended was asked about
    /// every minute, a query and a server exception each time, for as long as the console stayed
    /// open. A <see cref="HubException"/> now means only that the lookup or a group add failed,
    /// and the client asks again for the whole batch. Its message says nothing more; the cause
    /// is logged here.
    /// </para>
    /// <para>
    /// An empty batch returns at once and asks nothing. A batch of more than
    /// <see cref="MaxConversationsPerJoin"/> is refused with a <see cref="HubException"/> before
    /// anything is asked. A caller whose id can't be read has no relationship with anyone, and
    /// every id is refused.
    /// </para>
    /// </remarks>
    /// <exception cref="HubException">The batch is too large, or the lookup or a group add
    /// failed and the batch should be asked for again.</exception>
    public async Task<string[]> JoinConversations(Guid[] otherPartyIds)
    {
        if (otherPartyIds is not { Length: > 0 }) return [];

        var asked = otherPartyIds.Distinct().ToArray();
        if (asked.Length > MaxConversationsPerJoin)
        {
            throw new HubException($"Join at most {MaxConversationsPerJoin} conversations at once.");
        }

        if (!Context.User.TryGetUserId(out var userId)) return [.. asked.Select(WireId)];

        IReadOnlyDictionary<Guid, (Guid trainerId, Guid clientId)> pairs;
        try
        {
            pairs = await TrainerClientService.ResolvePairsAsync(userId, asked);
            foreach (var (trainerId, clientId) in pairs.Values)
            {
                await Groups.AddToGroupAsync(Context.ConnectionId, GroupName(trainerId, clientId));
            }
        }
        catch (Exception ex)
        {
            Logger.LogWarning(ex, "Could not join user {UserId}'s connection to {Count} conversations.", userId, asked.Length);
            throw new HubException("Could not join conversations. Try again.");
        }

        return [.. asked.Where(id => !pairs.ContainsKey(id)).Select(WireId)];
    }

    /// <summary>An id as the console's endpoints and <c>ClientDataChanged</c> write it.</summary>
    private static string WireId(Guid id) => id.ToString("D");

    /// <summary>
    /// Persists a message via <see cref="IChatService"/>, broadcasts it to every
    /// connection in the pair's group (including the sender), and returns it to
    /// the caller as the acknowledgement.
    /// </summary>
    /// <returns>
    /// The persisted message. **The return value is load-bearing, not a
    /// convenience.** The client generates the message id and keeps a local
    /// outbox row pending until an ack comes back; a `Task`-returning hub method
    /// completes the invocation with no result, which the client can only read as
    /// "no ack" — so it retries a message that was in fact delivered and
    /// eventually shows the sender a failure for it. Anything that changes this
    /// signature breaks sending outright. See docs/chat-architecture.md §12.
    /// </returns>
    /// <param name="body">
    /// The AES-256-GCM ciphertext, base64. This hub never sees the plaintext and
    /// has nothing it could do with it if it did — see docs/chat-encryption.md.
    /// </param>
    /// <param name="iv">The base64 IV <paramref name="body"/> was encrypted under.</param>
    /// <param name="encryptionVersion">
    /// 1 for anything a current client sends. Passed rather than inferred from
    /// "is there an IV?", so the day a second scheme exists nothing has to guess
    /// which one an old row used.
    /// </param>
    public Task<ChatMessageDto> SendMessage(
        Guid clientId,
        string body,
        Guid messageId,
        string? iv,
        int encryptionVersion) =>
        // SignalR binds hub method arguments by position AND by arity, and does
        // not fill a missing trailing argument with a default — so adding a
        // sixth parameter directly to SendMessage would not degrade for an
        // already-shipped five-argument caller, it would fail the invocation
        // outright. Nor can SendMessage be overloaded; SignalR hub methods
        // cannot be. SendMessageV2 is the only way to add attachmentIds without
        // breaking every existing client's ability to send at all. See
        // docs/chat-attachments.md §A.4.
        SendMessageV2(clientId, body, messageId, iv, encryptionVersion, attachmentIds: null);

    /// <param name="attachmentIds">
    /// Attachments this message references, each already uploaded via
    /// <c>ChatAttachmentController</c>'s mint endpoint. Committing them is
    /// best-effort and never allowed to fail the send — see
    /// <see cref="IChatAttachmentService.CommitAsync"/>.
    /// </param>
    public async Task<ChatMessageDto> SendMessageV2(
        Guid clientId,
        string body,
        Guid messageId,
        string? iv,
        int encryptionVersion,
        IReadOnlyList<Guid>? attachmentIds)
    {
        var userId = GetUserId();
        // Before any work: each send stores a row and queues a push (FF-SEC-008).
        if (!Sends.TryAcquire(userId.ToString())) throw new HubException("rate_limited");
        var (trainerId, actualClientId, ok) = await TrainerClientService.ResolvePairAsync(userId, clientId);
        if (!ok) throw new HubException("Not authorized for this chat.");

        var encrypted = new EncryptedChatBody(body, iv, encryptionVersion);

        var message = await ChatService.SendMessageAsync(trainerId, actualClientId, senderId: userId, messageId: messageId, encrypted);

        if (attachmentIds is { Count: > 0 })
        {
            var relationship = await TrainerClientService.GetActiveRelationshipAsync(trainerId, actualClientId);
            if (relationship != null)
            {
                await AttachmentService.CommitAsync(relationship.Id, uploaderId: userId, messageId: messageId, attachmentIds);
            }
        }

        await Clients.Group(GroupName(trainerId, actualClientId)).SendAsync("ReceiveMessage", message);

        // The pair is (trainerId, actualClientId) and the sender is userId, so
        // the recipient is simply the one that isn't. The hub has never needed to
        // name that party before — every other operation is symmetric.
        var recipientId = trainerId == userId ? actualClientId : trainerId;

        // Queued, never awaited: this returns before anything touches Google.
        // The return value below is what the client blocks on and what it reads
        // as proof of delivery, so nothing slow or third-party may sit in front
        // of it. See IChatPushDispatcher.
        //
        // The ciphertext goes out as-is. Google is handed a blob and the
        // recipient's own device decrypts it to draw the notification, which is
        // the only arrangement under which a lock-screen preview and an
        // unreadable database can both be true.
        PushDispatcher.Queue(recipientId, senderId: userId, messageId: messageId, body: encrypted);

        return message;
    }

    /// <summary>
    /// Removes the caller's connection from the SignalR group for their chat
    /// with <paramref name="clientId"/>.
    /// </summary>
    public async Task LeaveClientChat(Guid clientId)
    {
        var userId = GetUserId();
        var (trainerId, actualClientId, ok) = await TrainerClientService.ResolvePairAsync(userId, clientId);
        if (!ok) throw new HubException("Not authorized for this chat.");

        await Groups.RemoveFromGroupAsync(Context.ConnectionId, GroupName(trainerId, actualClientId));
    }

    // The same reading of the caller as every controller (ClaimsPrincipalExtensions), `sub`
    // included: reading only NameIdentifier once left the hub throwing on a token the
    // controllers accepted.
    private Guid GetUserId() =>
        // A HubException reaches the client as a readable message; the parse failure it
        // replaces surfaced as an opaque "an unexpected error occurred".
        Context.User.TryGetUserId(out var userId) ? userId : throw new HubException("Not authorized for this chat.");
}
