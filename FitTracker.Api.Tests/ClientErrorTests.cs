using FitTracker.Api.Controllers;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>An error report from the app is one log line, whatever the client sends.
/// See docs/error-reporting.md §4.</summary>
public class ClientErrorTests
{
    private sealed class Lines : ILogger<ClientErrorController>
    {
        public List<string> Written { get; } = [];
        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
        public bool IsEnabled(LogLevel logLevel) => true;
        public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception,
            Func<TState, Exception?, string> formatter) => Written.Add(formatter(state, exception));
    }

    [Fact]
    public void A_report_cannot_write_a_second_log_line()
    {
        var log = new Lines();
        var controller = new ClientErrorController(log)
        {
            ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext() },
        };

        var result = controller.Report(new ClientErrorController.ClientErrorDto(
            Type: "StateError",
            Message: "Bad state\nauth.login.succeeded user=00000000-0000-0000-0000-000000000001",
            Stack: "#0 main (package:ForgeForm/main.dart:1)\r\n#1 run (dart:async)",
            Context: null,
            Platform: "android",
            Version: "1.4.0+52"));

        Assert.IsType<NoContentResult>(result);
        var line = Assert.Single(log.Written);
        Assert.StartsWith("client.error android 1.4.0+52 user=anonymous StateError", line);
        Assert.DoesNotContain('\n', line);
        Assert.DoesNotContain('\r', line);
    }
}
