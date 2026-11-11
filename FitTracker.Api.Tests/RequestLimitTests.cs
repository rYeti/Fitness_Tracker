using System.Collections;
using System.Reflection;
using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// FF-SEC-008 (docs/security-medium-findings.md): what one signed-in caller may ask of the API.
/// A test that calls a controller method directly runs no filter and no limiter, so every
/// controller test in this suite would have passed a 200,000-item batch.
/// </summary>
public class RequestLimitTests
{
    private static ActionExecutingContext Executing(object argument) => new(
        new ActionContext(new DefaultHttpContext(), new RouteData(), new ActionDescriptor()),
        [], new Dictionary<string, object?> { ["items"] = argument }, controller: null!);

    [Fact]
    public void A_batch_one_over_the_cap_is_refused_before_the_action_runs()
    {
        var context = Executing(Enumerable.Repeat(Guid.Empty, BatchLimitAttribute.MaxItems + 1).ToList());

        new BatchLimitAttribute().OnActionExecuting(context);

        Assert.Equal(400, Assert.IsType<BadRequestObjectResult>(context.Result).StatusCode);
    }

    [Fact]
    public void A_batch_at_the_cap_runs()
    {
        var context = Executing(Enumerable.Repeat(Guid.Empty, BatchLimitAttribute.MaxItems).ToList());

        new BatchLimitAttribute().OnActionExecuting(context);

        Assert.Null(context.Result);
    }

    /// <summary>The cap is per action, so a new list-bodied endpoint has to opt in. This is
    /// what tells whoever adds one.</summary>
    [Fact]
    public void Every_action_that_takes_a_list_body_carries_the_batch_limit()
    {
        var unguarded =
            from controller in typeof(BatchLimitAttribute).Assembly.GetTypes()
            where typeof(ControllerBase).IsAssignableFrom(controller) && !controller.IsAbstract
            from action in controller.GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly)
            where action.GetParameters().Any(p =>
                p.GetCustomAttribute<FromBodyAttribute>() != null &&
                typeof(IEnumerable).IsAssignableFrom(p.ParameterType) && p.ParameterType != typeof(string))
            where action.GetCustomAttribute<BatchLimitAttribute>() == null
            select $"{controller.Name}.{action.Name}";

        Assert.Empty(unguarded);
    }

    /// <summary>The global limiter as Program.cs builds it, with a stand-in for authentication
    /// that signs a request in as the user named in its X-User header.</summary>
    private static async Task<IHost> Host() => await new HostBuilder()
        .ConfigureWebHost(web => web
            .UseTestServer()
            .ConfigureServices(services => services.AddRouting().AddRateLimiter(options =>
            {
                options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
                options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(RequestLimits.PerUser);
            }))
            .Configure(app =>
            {
                app.Use((context, next) =>
                {
                    if (context.Request.Headers.TryGetValue("X-User", out var user))
                        context.User = new ClaimsPrincipal(new ClaimsIdentity(
                            [new Claim(ClaimTypes.NameIdentifier, user.ToString())], "test"));
                    return next();
                });
                app.UseRouting();
                app.UseRateLimiter();
                app.UseEndpoints(e => e.MapGet("/", () => "ok"));
            }))
        .StartAsync();

    private static async Task<int> Get(IHost host, Guid? user)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, "http://localhost/");
        if (user != null) request.Headers.Add("X-User", user.ToString());
        return (int)(await host.GetTestClient().SendAsync(request)).StatusCode;
    }

    [Fact]
    public async Task A_signed_in_user_is_limited_and_nobody_else_is_affected()
    {
        using var host = await Host();
        var busy = Guid.NewGuid();

        for (var i = 0; i < RequestLimits.RequestsPerUserPerMinute; i++) Assert.Equal(200, await Get(host, busy));

        Assert.Equal(429, await Get(host, busy));
        Assert.Equal(200, await Get(host, Guid.NewGuid()));
        Assert.Equal(200, await Get(host, user: null)); // anonymous routes have their own per-IP policies
    }
}
