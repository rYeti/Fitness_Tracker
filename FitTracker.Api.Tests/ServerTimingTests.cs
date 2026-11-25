using FitTracker.Api.Services;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>A response says how much of its time the database took, counting only its own
/// request's queries (docs/startup-performance.md).</summary>
public class ServerTimingTests
{
    [Fact]
    public async Task A_response_reports_the_queries_its_own_request_ran()
    {
        // Built outside any request, so its schema commands are nobody's.
        using var fixture = new DbFixture();
        using var host = await new HostBuilder()
            .ConfigureWebHost(web => web
                .UseTestServer()
                .Configure(app =>
                {
                    app.UseServerTiming();
                    app.Run(async context =>
                    {
                        await fixture.Db.Users.CountAsync();
                        await fixture.Db.Users.CountAsync();
                        await context.Response.WriteAsync("ok");
                    });
                }))
            .StartAsync();

        var first = await host.GetTestClient().GetAsync("/");
        var second = await host.GetTestClient().GetAsync("/");

        foreach (var response in new[] { first, second })
        {
            var timing = string.Join(",", response.Headers.GetValues("Server-Timing"));
            Assert.Matches(@"^app;dur=\d+\.\d, db;dur=\d+\.\d;desc=""2 queries""$", timing);
        }
    }
}
