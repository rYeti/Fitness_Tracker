using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Mvc;

namespace FitTracker.Api.Services;

/// <summary>
/// Logs a request refused by model validation: which endpoint, which fields, and why.
/// </summary>
/// <remarks>
/// <para>
/// <c>[ApiController]</c> answers an invalid model with a 400 before the action runs, and
/// logs nothing at the levels this API keeps. A food item the app could not stop
/// creating — an empty name, 0 g — was refused that way on every push for a month; the
/// request log said only "400", and the meal behind it kept a phone downloading its whole
/// account on every app open (docs/mobile-data-usage.md).
/// </para>
/// <para>
/// What the client sent is never logged: a food's name or a note is the user's data. The
/// field names and the validators' messages ("The field Gramm must be between 1 and
/// 100000.") are enough to find the bug. MVC's own binding messages quote the value they
/// refused ("The value 'abc' is not valid for id."), so a quoted span is redacted — from
/// the first quote to the last, so an apostrophe inside the value can't end it early.
/// The answer itself is unchanged.
/// </para>
/// </remarks>
public static class ValidationFailureLogging
{
    private static readonly Regex QuotedValue = new("'.*'", RegexOptions.Singleline | RegexOptions.Compiled);

    private static string Redact(string message) => QuotedValue.Replace(message, "'…'");

    public static IServiceCollection AddValidationFailureLogging(this IServiceCollection services) =>
        services.PostConfigure<ApiBehaviorOptions>(options =>
        {
            var answer = options.InvalidModelStateResponseFactory;
            options.InvalidModelStateResponseFactory = context =>
            {
                var fields = context.ModelState
                    .Where(entry => entry.Value is { Errors.Count: > 0 })
                    .Select(entry =>
                    {
                        var why = entry.Value!.Errors.Select(e =>
                            string.IsNullOrEmpty(e.ErrorMessage) ? "invalid" : Redact(e.ErrorMessage));
                        return $"{entry.Key}: {string.Join(" ", why)}";
                    });
                context.HttpContext.RequestServices
                    .GetRequiredService<ILoggerFactory>()
                    .CreateLogger(typeof(ValidationFailureLogging))
                    .LogWarning(
                        "{Method} {Path} refused: {Fields}",
                        context.HttpContext.Request.Method,
                        context.HttpContext.Request.Path.Value,
                        string.Join("; ", fields));
                return answer(context);
            };
        });
}
