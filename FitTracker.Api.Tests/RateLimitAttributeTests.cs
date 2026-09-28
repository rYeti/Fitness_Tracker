using System.Reflection;
using FitTracker.Api.Controllers;
using FitTracker.Api.RateLimiting;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Routing;
using Microsoft.AspNetCore.RateLimiting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Which endpoint answers to which limit. Before this, nothing in the suite mentioned rate
/// limiting, so deleting an <c>[EnableRateLimiting]</c> would have failed nothing: the
/// endpoint would go on working, unlimited.
/// </summary>
public class RateLimitAttributeTests
{
    /// <summary>The policy an action is under: its own attribute, else its controller's.</summary>
    private static string? PolicyOf(Type controller, string action)
    {
        var method = controller.GetMethod(action)
            ?? throw new InvalidOperationException($"{controller.Name}.{action} no longer exists; update this table.");
        return (method.GetCustomAttribute<EnableRateLimitingAttribute>()
                ?? controller.GetCustomAttribute<EnableRateLimitingAttribute>())?.PolicyName;
    }

    public static TheoryData<Type, string, string> Expected => new()
    {
        { typeof(AuthController), nameof(AuthController.Login), RateLimitPolicies.Auth },
        { typeof(AuthController), nameof(AuthController.Register), RateLimitPolicies.Auth },
        { typeof(AuthController), nameof(AuthController.ForgotPassword), RateLimitPolicies.Auth },
        { typeof(AuthController), nameof(AuthController.ResetPassword), RateLimitPolicies.Auth },
        // These two check the password on every call, for whoever holds the access token.
        { typeof(AuthController), nameof(AuthController.ChangePassword), RateLimitPolicies.Auth },
        { typeof(AuthController), nameof(AuthController.DeleteAccount), RateLimitPolicies.Auth },
        { typeof(AuthController), nameof(AuthController.Refresh), RateLimitPolicies.Refresh },
        { typeof(AuthController), nameof(AuthController.Logout), RateLimitPolicies.Refresh },
        { typeof(TrainerClientController), nameof(TrainerClientController.JoinTrainer), RateLimitPolicies.Invite },
        { typeof(StripeWebhookController), "Handle", RateLimitPolicies.StripeWebhook },
        { typeof(RevenueCatWebhookController), "Handle", RateLimitPolicies.RevenueCatWebhook },
    };

    [Theory]
    [MemberData(nameof(Expected))]
    public void An_endpoint_is_under_the_limit_it_is_meant_to_be(Type controller, string action, string policy)
    {
        Assert.Equal(policy, PolicyOf(controller, action));
    }

    /// <summary>What has no sign-in is exempt only for a reason written here.</summary>
    private static readonly Dictionary<string, string> AnonymousExemptions = new()
    {
        [$"{nameof(AuthController)}.{nameof(AuthController.ResetPasswordRedirect)}"] =
            "Only redirects to the app's deep link; it reads nothing and writes nothing.",
        [$"{nameof(ChatAttachmentController)}.{nameof(ChatAttachmentController.PutLocal)}"] =
            "Dev/E2E only, and authorised by the HMAC in the URL; 404s unless the local store is registered.",
        [$"{nameof(ChatAttachmentController)}.{nameof(ChatAttachmentController.GetLocal)}"] =
            "Dev/E2E only, and authorised by the HMAC in the URL; 404s unless the local store is registered.",
    };

    [Fact]
    public void Every_action_that_needs_no_sign_in_is_limited_or_exempt_for_a_stated_reason()
    {
        // The ones a caller with nothing can reach are the ones to hammer. A new anonymous
        // endpoint fails here until it is given a policy or an entry above says why not.
        var unlimited = new List<string>();
        foreach (var controller in ControllerTypes())
        {
            foreach (var method in controller.GetMethods().Where(IsAction))
            {
                var name = $"{controller.Name}.{method.Name}";
                if (!IsAnonymous(controller, method)) continue;
                if (PolicyOf(controller, method.Name) != null) continue;
                if (AnonymousExemptions.ContainsKey(name)) continue;
                unlimited.Add(name);
            }
        }

        Assert.True(
            unlimited.Count == 0,
            "These endpoints need no sign-in and have no rate limit. Add [EnableRateLimiting] " +
            "or list them in AnonymousExemptions with a reason:\n" + string.Join("\n", unlimited));
    }

    [Fact]
    public void An_exemption_is_still_an_anonymous_unlimited_action()
    {
        // So the list can't collect entries for actions that were renamed, limited or locked.
        foreach (var name in AnonymousExemptions.Keys)
        {
            var parts = name.Split('.');
            var controller = ControllerTypes().Single(t => t.Name == parts[0]);
            var method = controller.GetMethod(parts[1]);
            Assert.NotNull(method);
            Assert.True(IsAnonymous(controller, method!), $"{name} needs a sign-in now; drop its exemption.");
            Assert.Null(PolicyOf(controller, parts[1]));
        }
    }

    [Fact]
    public void Every_policy_an_attribute_names_exists_as_a_constant()
    {
        // A typo in a policy name is a runtime InvalidOperationException on the first request.
        var known = typeof(RateLimitPolicies).GetFields(BindingFlags.Public | BindingFlags.Static)
            .Select(f => (string)f.GetRawConstantValue()!).ToHashSet();

        var named = ControllerTypes()
            .SelectMany(c => c.GetCustomAttributes<EnableRateLimitingAttribute>()
                .Concat(c.GetMethods().SelectMany(m => m.GetCustomAttributes<EnableRateLimitingAttribute>())))
            .Select(a => a.PolicyName)
            .Distinct();

        Assert.All(named, policy => Assert.Contains(policy!, known));
    }

    private static IEnumerable<Type> ControllerTypes() =>
        typeof(AuthController).Assembly.GetTypes().Where(t => t.IsClass && !t.IsAbstract && typeof(ControllerBase).IsAssignableFrom(t));

    private static bool IsAction(MethodInfo method) =>
        method.IsPublic && method.GetCustomAttributes<HttpMethodAttribute>(inherit: true).Any();

    private static bool IsAnonymous(Type controller, MethodInfo method)
    {
        if (method.GetCustomAttribute<AllowAnonymousAttribute>() != null) return true;
        return method.GetCustomAttribute<AuthorizeAttribute>() == null
               && controller.GetCustomAttribute<AuthorizeAttribute>() == null;
    }
}
