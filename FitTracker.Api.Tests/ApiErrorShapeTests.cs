using System.ComponentModel.DataAnnotations;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using System.Threading.RateLimiting;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Issue #19 (docs/api-error-shapes.md): every JSON error carries <c>status</c>,
/// <c>message</c> and <c>errors</c>, beside the fields shipped apps already read. Through a
/// real pipeline, because a controller test runs no filter, no status-code page and no
/// exception handler, so every one of these would pass against an API that has none.
/// </summary>
public class ApiErrorShapeTests
{
    /// <summary>The middleware and MVC setup Program.cs uses, in its order, outside
    /// Development.</summary>
    private static async Task<IHost> Host(string environment = "Production") => await new HostBuilder()
        .UseEnvironment(environment)
        .ConfigureWebHost(web => web
            .UseTestServer()
            .ConfigureServices(services =>
            {
                services.AddControllers(options =>
                    {
                        options.Filters.Add<FitTracker.Api.Filters.ClientIdConflictFilter>();
                        options.Filters.Add<FitTracker.Api.Filters.ClientIdGoneFilter>();
                    })
                    .AddApplicationPart(typeof(ApiErrorShapeTests).Assembly)
                    .AddApplicationPart(typeof(ApiErrorShape).Assembly);
                services.AddValidationFailureLogging();
                services.AddApiErrorShapes();
                services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(o =>
                    o.TokenValidationParameters = new TokenValidationParameters
                    {
                        IssuerSigningKey = new SymmetricSecurityKey(
                            Encoding.UTF8.GetBytes("test-signing-key-that-is-long-enough-for-hs256")),
                        ValidateIssuer = false,
                        ValidateAudience = false,
                    });
                services.AddAuthorization();
                services.AddRateLimiter(options =>
                {
                    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
                    options.AddPolicy("one", _ => RateLimitPartition.GetFixedWindowLimiter("x",
                        _ => new FixedWindowRateLimiterOptions { PermitLimit = 1, Window = TimeSpan.FromHours(1) }));
                    options.AddPolicy("cancellation", _ => RateLimitPartition.GetNoLimiter("x"));
                });
                services.AddSingleton<IEmailService, NoEmail>();
                services.AddSingleton<CancellationConfirmationLimiter>();
            })
            .Configure((context, app) =>
            {
                app.UseApiErrorShapes(context.HostingEnvironment);
                app.UseRouting();
                app.UseAuthentication();
                app.UseAuthorization();
                app.UseRateLimiter();
                app.UseEndpoints(e => e.MapControllers());
            }))
        .StartAsync();

    private static async Task<(HttpResponseMessage Response, JsonElement Body)> Send(
        IHost host, HttpMethod method, string path, HttpContent? content = null)
    {
        var response = await host.GetTestClient().SendAsync(new HttpRequestMessage(method, path) { Content = content });
        var text = await response.Content.ReadAsStringAsync();
        return (response, text.Length == 0 ? default : JsonDocument.Parse(text).RootElement.Clone());
    }

    private static void AssertShape(JsonElement body, int status)
    {
        Assert.Equal(status, body.GetProperty("status").GetInt32());
        Assert.False(string.IsNullOrWhiteSpace(body.GetProperty("message").GetString()));
        Assert.Equal(JsonValueKind.Object, body.GetProperty("errors").ValueKind);
    }

    [Fact]
    public async Task A_validation_400_names_each_field_that_failed()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Post, "/test/validate",
            JsonContent.Create(new { name = "", gramm = 0 }));

        Assert.Equal(400, (int)response.StatusCode);
        AssertShape(body, 400);
        var errors = body.GetProperty("errors");
        Assert.Contains("required", errors.GetProperty("Name")[0].GetString());
        Assert.Contains("between 1 and 100000", errors.GetProperty("Gramm")[0].GetString());
        Assert.Equal("One or more validation errors occurred.", body.GetProperty("title").GetString()); // as before
        Assert.False(body.TryGetProperty("unknownExerciseIds", out _)); // the console's one converted 400
    }

    [Fact]
    public async Task An_unknown_route_answers_404_in_the_shape()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/api/no-such-thing");

        Assert.Equal(404, (int)response.StatusCode);
        AssertShape(body, 404);
        Assert.Equal("Not Found", body.GetProperty("message").GetString());
    }

    [Fact]
    public async Task A_bodiless_NotFound_from_a_controller_answers_in_the_shape()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/missing");

        Assert.Equal(404, (int)response.StatusCode);
        AssertShape(body, 404);
    }

    [Fact]
    public async Task An_unhandled_exception_is_a_generic_500_with_nothing_of_the_exception_in_it()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/throw");
        var text = body.GetRawText();

        Assert.Equal(500, (int)response.StatusCode);
        AssertShape(body, 500);
        Assert.Equal("An error occurred while processing your request.", body.GetProperty("message").GetString());
        Assert.DoesNotContain("sam@example.com", text);
        Assert.DoesNotContain(nameof(InvalidOperationException), text);
        Assert.DoesNotContain("ErrorShapeTestController", text); // no stack frame
    }

    [Fact]
    public async Task A_request_Kestrel_refuses_keeps_its_own_status_rather_than_becoming_a_500()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/too-large");

        Assert.Equal(413, (int)response.StatusCode);
        AssertShape(body, 413);
    }

    [Fact]
    public async Task A_deleted_id_keeps_every_field_the_sync_reads()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/gone");

        Assert.Equal(410, (int)response.StatusCode);
        Assert.Equal("id_deleted", body.GetProperty("error").GetString());
        Assert.Equal(Gone[0].ToString(), body.GetProperty("id").GetString());
        Assert.Equal([Gone[0].ToString(), Gone[1].ToString()],
            body.GetProperty("ids").EnumerateArray().Select(e => e.GetString()));
        AssertShape(body, 410);
    }

    [Fact]
    public async Task An_id_in_use_keeps_its_code_and_id()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/conflict");

        Assert.Equal(409, (int)response.StatusCode);
        Assert.Equal("id_in_use", body.GetProperty("error").GetString());
        Assert.Equal(Gone[0].ToString(), body.GetProperty("id").GetString());
        AssertShape(body, 409);
    }

    [Fact]
    public async Task A_batch_over_the_limit_keeps_its_code_and_cap()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Post, "/test/batch",
            JsonContent.Create(Enumerable.Repeat(Guid.Empty, BatchLimitAttribute.MaxItems + 1)));

        Assert.Equal(400, (int)response.StatusCode);
        Assert.Equal("batch_too_large", body.GetProperty("error").GetString());
        Assert.Equal(BatchLimitAttribute.MaxItems, body.GetProperty("maxItems").GetInt32());
        AssertShape(body, 400);
    }

    [Fact]
    public async Task A_body_with_its_own_message_keeps_it()
    {
        using var host = await Host();

        var (_, body) = await Send(host, HttpMethod.Get, "/test/coded");

        Assert.Equal("seat_limit_reached", body.GetProperty("error").GetString());
        Assert.Equal("Your plan is full.", body.GetProperty("message").GetString());
        Assert.Equal(5, body.GetProperty("seatsUsed").GetInt32());
        AssertShape(body, 409);
    }

    [Fact]
    public async Task The_unknown_exercise_400_still_carries_its_ids()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/unknown-exercise");

        Assert.Equal(400, (int)response.StatusCode);
        Assert.Equal(Gone[0].ToString(), body.GetProperty("unknownExerciseIds")[0].GetString());
        AssertShape(body, 400);
    }

    /// <summary>The documented exception: <c>NotFound("…")</c> answers text/plain, which a
    /// client reads as a string; an object in its place would change its type.</summary>
    [Fact]
    public async Task A_string_body_stays_plain_text()
    {
        using var host = await Host();

        var response = await host.GetTestClient().GetAsync("/test/missing-string");

        Assert.Equal(404, (int)response.StatusCode);
        Assert.Equal("text/plain", response.Content.Headers.ContentType?.MediaType);
        Assert.Equal("User not found.", await response.Content.ReadAsStringAsync());
    }

    /// <summary>docs/auth-session-expiry.md: the header, never the body, says the session
    /// ended. The challenge keeps it; a controller's own 401 still has none; neither body
    /// carries a code a client could mistake for a verdict.</summary>
    [Fact]
    public async Task Only_the_Bearer_challenge_carries_WWW_Authenticate()
    {
        using var host = await Host();

        var (challenge, challengeBody) = await Send(host, HttpMethod.Get, "/test/signed-in");
        var (bare, bareBody) = await Send(host, HttpMethod.Get, "/test/bare-401");

        Assert.Equal(401, (int)challenge.StatusCode);
        Assert.StartsWith("Bearer", challenge.Headers.WwwAuthenticate.Single().Scheme);
        Assert.Equal(401, (int)bare.StatusCode);
        Assert.Empty(bare.Headers.WwwAuthenticate);
        AssertShape(challengeBody, 401);
        AssertShape(bareBody, 401);
        Assert.False(challengeBody.TryGetProperty("error", out _));
        Assert.False(bareBody.TryGetProperty("error", out _));
    }

    [Fact]
    public async Task The_rate_limiter_429_answers_in_the_shape()
    {
        using var host = await Host();
        await Send(host, HttpMethod.Get, "/test/limited");

        var (response, body) = await Send(host, HttpMethod.Get, "/test/limited");

        Assert.Equal(429, (int)response.StatusCode);
        AssertShape(body, 429);
    }

    [Fact]
    public async Task A_success_is_unchanged()
    {
        using var host = await Host();

        var (response, body) = await Send(host, HttpMethod.Get, "/test/ok");

        Assert.Equal(200, (int)response.StatusCode);
        Assert.Equal("""{"a":1}""", body.GetRawText());
    }

    /// <summary>docs/legal-compliance-eu-de.md §20: the cancellation form answers a browser.</summary>
    [Fact]
    public async Task The_cancellation_page_answers_HTML_and_its_bodiless_415_stays_bodiless()
    {
        using var host = await Host();
        var client = host.GetTestClient();

        var page = await client.PostAsync("/api/cancellation",
            new FormUrlEncodedContent(new Dictionary<string, string> { ["name"] = "" }));
        var json = await client.PostAsync("/api/cancellation", JsonContent.Create(new { name = "x" }));

        Assert.Equal(400, (int)page.StatusCode);
        Assert.Equal("text/html", page.Content.Headers.ContentType?.MediaType);
        Assert.StartsWith("<!doctype html>", (await page.Content.ReadAsStringAsync()).TrimStart());
        Assert.Equal(415, (int)json.StatusCode);
        Assert.Equal("", await json.Content.ReadAsStringAsync());
    }

    /// <summary>A form a browser posts gets the browser's own error page for a bodiless
    /// 415 or 429, never a raw JSON body: every action that takes a form opts out of the
    /// status-code pages (review of #19).</summary>
    [Fact]
    public void Every_action_a_browser_form_posts_to_skips_the_status_code_pages()
    {
        var formActions = typeof(ApiErrorShape).Assembly.GetTypes()
            .Where(t => typeof(Microsoft.AspNetCore.Mvc.ControllerBase).IsAssignableFrom(t))
            .SelectMany(t => t.GetMethods().Select(m => (Controller: t, Action: m)))
            .Where(x => x.Action.GetCustomAttributes(typeof(Microsoft.AspNetCore.Mvc.ConsumesAttribute), true)
                .Cast<Microsoft.AspNetCore.Mvc.ConsumesAttribute>()
                .Any(c => c.ContentTypes.Contains("application/x-www-form-urlencoded")))
            .ToList();

        Assert.NotEmpty(formActions);
        var missing = formActions
            .Where(x => !x.Action.IsDefined(typeof(Microsoft.AspNetCore.Mvc.SkipStatusCodePagesAttribute), true)
                && !x.Controller.IsDefined(typeof(Microsoft.AspNetCore.Mvc.SkipStatusCodePagesAttribute), true))
            .Select(x => $"{x.Controller.Name}.{x.Action.Name}");
        Assert.Empty(missing);
    }

    /// <summary>Development keeps ASP.NET's own exception page; the generic 500 is for
    /// everyone else.</summary>
    [Fact]
    public async Task Development_installs_no_exception_handler()
    {
        using var host = await Host("Development");

        await Assert.ThrowsAsync<InvalidOperationException>(() => host.GetTestClient().GetAsync("/test/throw"));
    }

    internal static readonly Guid[] Gone = [Guid.Parse("11111111-1111-1111-1111-111111111111"), Guid.Parse("22222222-2222-2222-2222-222222222222")];

    private sealed class NoEmail : IEmailService
    {
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
        public Task SendTextAsync(string toEmail, string subject, string body) => Task.CompletedTask;
    }
}

public sealed class ErrorShapeFood
{
    [Required] public string? Name { get; set; }
    [Range(1, 100000)] public int Gramm { get; set; }
}

/// <summary>Each action answers the way a real API path does; the 409/410 and the batch
/// limit go through the API's own filters.</summary>
[ApiController]
[Route("test")]
public sealed class ErrorShapeTestController : ControllerBase
{
    [HttpPost("validate")] public IActionResult Validate(ErrorShapeFood food) => Ok();
    [HttpGet("missing")] public IActionResult Missing() => NotFound();
    [HttpGet("missing-string")] public IActionResult MissingString() => NotFound("User not found.");
    [HttpGet("throw")] public IActionResult Throw() => throw new InvalidOperationException("No settings for sam@example.com");
    [HttpGet("too-large")] public IActionResult TooLarge() => throw new BadHttpRequestException("Request body too large.", 413);
    [HttpGet("gone")] public IActionResult Gone() => throw new ClientIdGoneException(ApiErrorShapeTests.Gone);
    [HttpGet("conflict")] public IActionResult InUse() => throw new ClientIdConflictException(ApiErrorShapeTests.Gone[0]);
    [HttpPost("batch"), BatchLimit] public IActionResult Batch([FromBody] List<Guid> items) => Ok();
    [HttpGet("coded")]
    public IActionResult Coded() => Conflict(new { error = "seat_limit_reached", message = "Your plan is full.", seatsUsed = 5, seatLimit = 5 });
    [HttpGet("unknown-exercise")]
    public IActionResult UnknownExercise() => BadRequest(new { unknownExerciseIds = new[] { ApiErrorShapeTests.Gone[0] } });
    [HttpGet("bare-401")] public IActionResult Bare401() => Unauthorized();
    [HttpGet("signed-in"), Authorize] public IActionResult SignedIn() => Ok();
    [HttpGet("limited"), EnableRateLimiting("one")] public IActionResult Limited() => Ok();
    [HttpGet("ok")] public IActionResult Fine() => Ok(new { a = 1 });
}
