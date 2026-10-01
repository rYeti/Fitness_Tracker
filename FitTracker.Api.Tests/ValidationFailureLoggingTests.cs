using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.Routing;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// A request that fails model validation is answered with ASP.NET's automatic 400, which
/// logged nothing. A food item the app could not stop creating was refused that way on
/// every push for a month, and the only trace was a status code in the request log —
/// which said that something was refused, never what or why. See docs/mobile-data-usage.md.
/// </summary>
public class ValidationFailureLoggingTests
{
    private sealed class Captured : ILoggerProvider
    {
        public List<(LogLevel Level, string Message)> Entries { get; } = [];

        public ILogger CreateLogger(string categoryName) => new Logger(this);

        public void Dispose() { }

        private sealed class Logger(Captured owner) : ILogger
        {
            public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;

            public bool IsEnabled(LogLevel logLevel) => true;

            public void Log<TState>(
                LogLevel logLevel,
                EventId eventId,
                TState state,
                Exception? exception,
                Func<TState, Exception?, string> formatter)
            {
                lock (owner.Entries) owner.Entries.Add((logLevel, formatter(state, exception)));
            }
        }
    }

    /// <summary>What the API answers, and logs, for a <c>POST api/FoodItem</c> whose
    /// model state <paramref name="errors"/> describes.</summary>
    private static (IActionResult Answer, Captured Log) Refuse(Action<ModelStateDictionary> errors)
    {
        var log = new Captured();
        var services = new ServiceCollection();
        services.AddLogging(logging => logging.AddProvider(log));
        services.AddControllers();
        services.AddValidationFailureLogging();
        var provider = services.BuildServiceProvider();

        var http = new DefaultHttpContext { RequestServices = provider };
        http.Request.Method = "POST";
        http.Request.Path = "/api/FoodItem";
        var modelState = new ModelStateDictionary();
        errors(modelState);
        var context = new ActionContext(http, new RouteData(), new ActionDescriptor(), modelState);

        var factory = provider.GetRequiredService<IOptions<ApiBehaviorOptions>>()
            .Value.InvalidModelStateResponseFactory;
        return (factory(context), log);
    }

    [Fact]
    public void A_refused_request_is_logged_with_what_was_wrong_and_answered_as_before()
    {
        var (answer, log) = Refuse(m =>
        {
            m.AddModelError("Name", "The Name field is required.");
            m.AddModelError("Gramm", "The field Gramm must be between 1 and 100000.");
        });

        var result = Assert.IsAssignableFrom<ObjectResult>(answer);
        Assert.Equal(StatusCodes.Status400BadRequest, result.StatusCode);
        Assert.IsType<ValidationProblemDetails>(result.Value);

        var entry = Assert.Single(log.Entries, e => e.Message.Contains("/api/FoodItem"));
        Assert.Equal(LogLevel.Warning, entry.Level);
        Assert.Contains("POST", entry.Message);
        Assert.Contains("Name", entry.Message);
        Assert.Contains("The Name field is required.", entry.Message);
        Assert.Contains("Gramm", entry.Message);
    }

    /// <summary>What a user typed is their data — a food name, a note — and stays out of
    /// the logs. Which field was refused, and why, is enough to find the bug.</summary>
    [Fact]
    public void What_was_sent_is_never_logged()
    {
        var (_, log) = Refuse(m =>
        {
            m.SetModelValue("Name", rawValue: "Grandma's secret stew", attemptedValue: "Grandma's secret stew");
            m.AddModelError("Name", "The field Name must be a string with a maximum length of 200.");
        });

        Assert.DoesNotContain(log.Entries, e => e.Message.Contains("secret stew"));
        Assert.Contains(log.Entries, e => e.Message.Contains("maximum length of 200"));
    }

    /// <summary>MVC's own binding messages quote what was sent — "The value 'abc' is not
    /// valid for id." — so the value is redacted from the message, the apostrophes in it
    /// included, while the rest of the message still says what was wrong.</summary>
    [Fact]
    public void A_binding_message_that_quotes_the_value_is_logged_without_it()
    {
        var (_, log) = Refuse(m =>
            m.AddModelError("note", "The value 'Grandma's secret stew' is not valid for note."));

        var entry = Assert.Single(log.Entries, e => e.Message.Contains("/api/FoodItem"));
        Assert.DoesNotContain("secret stew", entry.Message);
        Assert.DoesNotContain("Grandma", entry.Message);
        Assert.Contains("is not valid for note.", entry.Message);
    }
}
