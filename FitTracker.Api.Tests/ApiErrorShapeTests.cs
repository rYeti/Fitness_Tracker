using System.Text.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>Every error the API answers has one shape (issue #19, docs/api-error-shapes.md §9):
/// a refusal a controller writes as text reaches the client as JSON, its text the
/// <c>message</c>. A controller test calls the action directly and runs no filter, so this goes
/// through a real MVC pipeline.</summary>
public class ApiErrorShapeTests
{
    [Fact]
    public async Task A_text_refusal_answers_the_shared_shape_with_its_text_as_message()
    {
        using var host = await new HostBuilder()
            .UseEnvironment(Environments.Production)
            .ConfigureWebHost(web => web
                .UseTestServer()
                .ConfigureServices(services =>
                {
                    services.AddControllers().AddApplicationPart(typeof(ApiErrorShapeTests).Assembly);
                    services.AddApiErrorShapes();
                })
                .Configure((context, app) =>
                {
                    app.UseApiErrorShapes(context.HostingEnvironment);
                    app.UseRouting();
                    app.UseEndpoints(endpoints => endpoints.MapControllers());
                }))
            .StartAsync();

        var response = await host.GetTestClient().GetAsync("/shape");

        Assert.Equal(404, (int)response.StatusCode);
        Assert.Equal("application/json", response.Content.Headers.ContentType?.MediaType);
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        Assert.Equal(404, body.RootElement.GetProperty("status").GetInt32());
        Assert.Equal("Workout not found", body.RootElement.GetProperty("message").GetString());
        var errors = body.RootElement.GetProperty("errors");
        Assert.Equal(JsonValueKind.Object, errors.ValueKind);
        Assert.Empty(errors.EnumerateObject());
    }
}

/// <summary>A refusal written as text, as about fifty-five of the API's actions write theirs.</summary>
[ApiController, Route("shape")]
public sealed class TextRefusalController : ControllerBase
{
    [HttpGet] public IActionResult Get() => NotFound("Workout not found");
}
