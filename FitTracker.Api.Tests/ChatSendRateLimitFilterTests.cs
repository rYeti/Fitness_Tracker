using System.Reflection;
using System.Security.Claims;
using FitTracker.Api.Hubs;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.SignalR;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The ceiling on chat sends. The rate limiter is HTTP middleware and never sees an
/// invocation inside a hub connection, so without this filter a signed-in caller could send
/// without limit.
/// </summary>
public class ChatSendRateLimitFilterTests
{
    private static readonly IServiceProvider Services = new ServiceCollection().BuildServiceProvider();

    private static ChatSendRateLimitFilter Filter(int burst) => new(burst, refillEvery: TimeSpan.FromHours(1));

    private static async Task<bool> InvokeAsync(ChatSendRateLimitFilter filter, string method, Guid? user)
    {
        var hub = new TestHub();
        var context = new HubInvocationContext(
            new TestContext(user), Services, hub, typeof(TestHub).GetMethod(method)!, []);
        var reached = false;
        await filter.InvokeMethodAsync(context, _ =>
        {
            reached = true;
            return ValueTask.FromResult<object?>(null);
        });
        return reached;
    }

    [Theory]
    [InlineData(nameof(ChatHub.SendMessage))]
    [InlineData(nameof(ChatHub.SendMessageV2))]
    public async Task A_send_past_the_burst_is_refused_with_a_hub_exception(string method)
    {
        using var filter = Filter(burst: 3);
        var user = Guid.NewGuid();

        for (var i = 0; i < 3; i++) Assert.True(await InvokeAsync(filter, method, user));

        var refused = await Assert.ThrowsAsync<HubException>(() => InvokeAsync(filter, method, user));
        Assert.Equal(ChatSendRateLimitFilter.Error, refused.Message);
    }

    [Fact]
    public async Task Both_send_methods_draw_on_one_budget()
    {
        using var filter = Filter(burst: 2);
        var user = Guid.NewGuid();

        await InvokeAsync(filter, nameof(ChatHub.SendMessage), user);
        await InvokeAsync(filter, nameof(ChatHub.SendMessageV2), user);

        await Assert.ThrowsAsync<HubException>(() => InvokeAsync(filter, nameof(ChatHub.SendMessageV2), user));
    }

    [Fact]
    public async Task Users_are_independent()
    {
        using var filter = Filter(burst: 1);
        var a = Guid.NewGuid();
        var b = Guid.NewGuid();

        Assert.True(await InvokeAsync(filter, nameof(ChatHub.SendMessage), a));
        await Assert.ThrowsAsync<HubException>(() => InvokeAsync(filter, nameof(ChatHub.SendMessage), a));

        Assert.True(await InvokeAsync(filter, nameof(ChatHub.SendMessage), b));
    }

    [Fact]
    public async Task Everything_else_the_hub_does_is_left_alone()
    {
        // Joins, leaves and the catch-up reads are not sends, and a reconnect makes several.
        using var filter = Filter(burst: 1);
        var user = Guid.NewGuid();

        for (var i = 0; i < 20; i++) Assert.True(await InvokeAsync(filter, nameof(TestHub.JoinTrainerGroup), user));
    }

    [Fact]
    public async Task A_caller_with_no_readable_id_is_passed_on_for_the_hub_to_refuse()
    {
        using var filter = Filter(burst: 1);

        for (var i = 0; i < 5; i++) Assert.True(await InvokeAsync(filter, nameof(ChatHub.SendMessage), user: null));
    }

    [Fact]
    public void The_methods_it_limits_are_the_hubs_real_send_methods()
    {
        // The filter matches on names. If a send is renamed or added, this is what says so.
        var sends = typeof(ChatHub).GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly)
            .Where(m => m.Name.StartsWith("Send", StringComparison.Ordinal))
            .Select(m => m.Name)
            .OrderBy(n => n);

        Assert.Equal([nameof(ChatHub.SendMessage), nameof(ChatHub.SendMessageV2)], sends);
    }

    // The names are what the filter matches on, so the methods here only need to exist.
    private sealed class TestHub : Hub
    {
        public Task SendMessage() => Task.CompletedTask;
        public Task SendMessageV2() => Task.CompletedTask;
        public Task JoinTrainerGroup() => Task.CompletedTask;
    }

    private sealed class TestContext(Guid? userId) : HubCallerContext
    {
        private readonly ClaimsPrincipal _user = userId is null
            ? new ClaimsPrincipal(new ClaimsIdentity())
            : new ClaimsPrincipal(new ClaimsIdentity(
                [new Claim(ClaimTypes.NameIdentifier, userId.Value.ToString())], authenticationType: "Test"));

        public override string ConnectionId => "test-connection";
        public override string? UserIdentifier => userId?.ToString();
        public override ClaimsPrincipal? User => _user;
        public override IDictionary<object, object?> Items { get; } = new Dictionary<object, object?>();
        public override IFeatureCollection Features { get; } = new FeatureCollection();
        public override CancellationToken ConnectionAborted => CancellationToken.None;
        public override void Abort() { }
    }
}
