using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.Extensions.Options;

namespace FitTracker.Api;

/// <summary>
/// Every JSON error the API answers carries <c>status</c>, <c>message</c> and <c>errors</c>
/// (issue #19), added beside whatever the body already had, never in place of it: shipped
/// apps read <c>error</c>, <c>id</c>/<c>ids</c>, <c>unknownExerciseIds</c>, <c>seatsUsed</c>…
/// from these bodies. See docs/api-error-shapes.md.
/// </summary>
/// <remarks>
/// <c>errors</c> is an object of field → messages, empty unless model validation failed,
/// because that is the type the validation 400 has always had. A text refusal
/// (<c>NotFound("User not found.")</c>) becomes the same shape with its text as
/// <c>message</c>: no shipped build reads one as a string (docs/api-error-shapes.md §9).
/// HTML pages are <see cref="ContentResult"/>s and are never touched.
/// </remarks>
public static class ApiErrorShape
{
    public static IServiceCollection AddApiErrorShapes(this IServiceCollection services)
    {
        // ProblemDetails is what ASP.NET writes for a bodiless error (NotFound(), an unknown
        // route, the rate limiter's 429, the JWT challenge), a validation 400 and a 500.
        services.AddProblemDetails(options => options.CustomizeProblemDetails = context =>
        {
            var problem = context.ProblemDetails;
            problem.Status ??= context.HttpContext.Response.StatusCode;
            problem.Extensions.TryAdd("message", problem.Detail ?? problem.Title
                ?? ReasonPhrases.GetReasonPhrase(problem.Status.Value));
            // A validation problem's own Errors property is already written as "errors".
            if (problem is not HttpValidationProblemDetails)
                problem.Extensions.TryAdd("errors", new Dictionary<string, string[]>());
        });
        services.Configure<MvcOptions>(options => options.Filters.Add<ErrorBodyFilter>());
        return services;
    }

    /// <summary>A 500 is generic outside Development (no exception text, no stack trace;
    /// the exception is still logged), and every bodiless error gets the shape.</summary>
    public static IApplicationBuilder UseApiErrorShapes(this IApplicationBuilder app, IHostEnvironment environment)
    {
        if (!environment.IsDevelopment())
        {
            app.UseExceptionHandler(new ExceptionHandlerOptions
            {
                // Kestrel answered a body over RequestLimits.MaxBodyBytes with 413 by itself;
                // without this the handler would turn it into a 500.
                StatusCodeSelector = exception => exception is BadHttpRequestException bad
                    ? bad.StatusCode
                    : StatusCodes.Status500InternalServerError,
                // A client's oversized or malformed request is not the API failing.
                SuppressDiagnosticsCallback = context => context.Exception is BadHttpRequestException,
            });
        }
        app.UseStatusCodePages();
        return app;
    }

    /// <summary>Adds the three fields to an error body a controller or filter wrote itself
    /// (<c>{ error = "seat_limit_reached", … }</c>), keeping every field it had, and turns a
    /// text refusal (<c>NotFound("Workout not found")</c>) into the shape with the text as
    /// <c>message</c>.</summary>
    public sealed class ErrorBodyFilter(IOptions<Microsoft.AspNetCore.Mvc.JsonOptions> json) : IAlwaysRunResultFilter
    {
        public void OnResultExecuting(ResultExecutingContext context)
        {
            if (context.Result is not ObjectResult { StatusCode: >= 400 } result) return;
            if (result.Value is null or ProblemDetails) return;
            var status = result.StatusCode.Value;
            var body = result.Value is string text
                ? new JsonObject { ["status"] = status, ["message"] = text }
                : JsonSerializer.SerializeToNode(result.Value, result.Value.GetType(), json.Value.JsonSerializerOptions)
                    as JsonObject;
            if (body is null) return;

            body.TryAdd("status", status);
            body.TryAdd("message", ReasonPhrases.GetReasonPhrase(status));
            body.TryAdd("errors", new JsonObject());
            result.Value = body;
            result.DeclaredType = typeof(JsonObject);
        }

        public void OnResultExecuted(ResultExecutedContext context) { }
    }
}
