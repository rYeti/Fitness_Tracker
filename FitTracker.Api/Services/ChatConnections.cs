namespace FitTracker.Api.Services;

/// <summary>
/// Which chat connections this instance holds for each user, so a relationship that ends can
/// take both users' connections out of its conversation group (FF-SEC-019).
/// </summary>
/// <remarks>
/// SignalR removes a connection from a group only by its connection id, and keeps no list of
/// a user's connections, so the hub keeps one: added when a connection opens, removed when it
/// closes. It reads nothing and joins nothing. It is this instance's memory only; see
/// docs/security-low-findings-data-chat-platform.md §3 for what that does and doesn't cover.
/// </remarks>
public sealed class ChatConnections
{
    private readonly Dictionary<Guid, HashSet<string>> _byUser = [];

    public void Add(Guid userId, string connectionId)
    {
        lock (_byUser)
        {
            if (!_byUser.TryGetValue(userId, out var held)) _byUser[userId] = held = [];
            held.Add(connectionId);
        }
    }

    public void Remove(Guid userId, string connectionId)
    {
        lock (_byUser)
        {
            if (_byUser.TryGetValue(userId, out var held) && held.Remove(connectionId) && held.Count == 0)
            {
                _byUser.Remove(userId);
            }
        }
    }

    /// <summary>The ids of <paramref name="userId"/>'s open connections on this instance.</summary>
    public string[] Of(Guid userId)
    {
        lock (_byUser)
        {
            return _byUser.TryGetValue(userId, out var held) ? [.. held] : [];
        }
    }
}
