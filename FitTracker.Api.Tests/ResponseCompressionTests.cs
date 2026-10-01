using System.Net;
using System.Net.Http.Headers;
using System.Text;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The API compressed nothing, so every changes answer and every copy of the exercise
/// catalogue went to phones as plain JSON — the 770 KB catalogue is about 150 KB gzipped.
/// See docs/mobile-data-usage.md.
/// </summary>
/// <remarks>
/// A real pipeline in a test server, holding only what <see cref="ApiResponseCompression"/>
/// adds: compression is middleware, and whether it applies depends on the request's
/// headers and path, which a controller test never sees.
/// </remarks>
public class ResponseCompressionTests : IAsyncLifetime
{
    private static readonly string Json = BuildJson();

    private IHost _host = null!;
    private HttpClient _client = null!;

    /// <summary>A few hundred exercises, as repetitive as the real catalogue.</summary>
    private static string BuildJson()
    {
        var json = new StringBuilder("[");
        for (var i = 0; i < 400; i++)
        {
            if (i > 0) json.Append(',');
            json.Append($"{{\"id\":\"{Guid.NewGuid()}\",\"name\":\"Barbell Back Squat {i}\",")
                .Append("\"description\":\"Stand with the bar across your upper back and sit down between your heels.\"}");
        }
        return json.Append(']').ToString();
    }

    public async Task InitializeAsync()
    {
        _host = await new HostBuilder()
            .ConfigureWebHost(web => web
                .UseTestServer()
                .ConfigureServices(services => services.AddApiResponseCompression())
                .Configure(app =>
                {
                    app.UseApiResponseCompression();
                    app.Run(async context =>
                    {
                        context.Response.ContentType = "application/json";
                        await context.Response.WriteAsync(Json);
                    });
                }))
            .StartAsync();
        _client = _host.GetTestClient();
    }

    public async Task DisposeAsync()
    {
        _client.Dispose();
        await _host.StopAsync();
        _host.Dispose();
    }

    private Task<HttpResponseMessage> Get(string path, string? acceptEncoding)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, path);
        if (acceptEncoding != null)
            request.Headers.AcceptEncoding.Add(new StringWithQualityHeaderValue(acceptEncoding));
        return _client.SendAsync(request);
    }

    [Theory]
    [InlineData("br")]
    [InlineData("gzip")]
    public async Task A_json_answer_is_compressed_when_the_client_accepts_it(string encoding)
    {
        var response = await Get("/api/Exercise/AllExercises", encoding);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(encoding, Assert.Single(response.Content.Headers.ContentEncoding));
        // Under half, not a tighter bound: each exercise's id is a random GUID, which
        // hardly compresses, and the level is Fastest.
        var sent = (await response.Content.ReadAsByteArrayAsync()).Length;
        Assert.True(
            sent < Encoding.UTF8.GetByteCount(Json) / 2,
            $"{sent} bytes sent for {Encoding.UTF8.GetByteCount(Json)} bytes of JSON");
    }

    [Fact]
    public async Task A_client_that_accepts_no_encoding_gets_plain_json()
    {
        var response = await Get("/api/Sync/changes", acceptEncoding: null);

        Assert.Empty(response.Content.Headers.ContentEncoding);
        Assert.Equal(Json, await response.Content.ReadAsStringAsync());
    }

    /// <summary>
    /// Compressing a secret beside text an attacker can influence leaks the secret through
    /// the compressed length (BREACH). The auth answers carry tokens and are small, so they
    /// are left alone; the route is <c>api/[controller]</c>, so the match ignores case.
    /// </summary>
    [Theory]
    [InlineData("/api/Auth/login")]
    [InlineData("/api/auth/refresh")]
    [InlineData("/API/AUTH/register")]
    public async Task An_auth_answer_is_never_compressed(string path)
    {
        var response = await Get(path, "br");

        Assert.Empty(response.Content.Headers.ContentEncoding);
        Assert.Equal(Json, await response.Content.ReadAsStringAsync());
    }
}
