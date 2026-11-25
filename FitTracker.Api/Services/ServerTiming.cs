using System.Data.Common;
using System.Diagnostics;
using System.Globalization;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace FitTracker.Api.Services;

/// <summary>
/// Sends <c>Server-Timing: app;dur=…, db;dur=…;desc="N queries"</c> on every response,
/// so a browser's network tab or a phone's request log shows where a slow request spent
/// its time: in the database, in the API, or on the wire (the rest of what the client
/// measured). docs/startup-performance.md.
/// </summary>
/// <remarks>
/// The database half is summed by <see cref="DbTime"/>, which every context registers
/// (<c>AppDbContext.OnConfiguring</c>). The sum lives in an <see cref="AsyncLocal{T}"/>
/// the middleware sets before the request runs: EF's calls run in that request's async
/// flow, so they find the request's box and nobody else's. Total time is already visible
/// to any caller from outside, so the header gives away nothing new.
/// </remarks>
public static class ServerTiming
{
    private sealed class Totals
    {
        public double DbMs;
        public int Queries;
    }

    private static readonly AsyncLocal<Totals?> Current = new();

    public static IApplicationBuilder UseServerTiming(this IApplicationBuilder app) =>
        app.Use(async (context, next) =>
        {
            var totals = new Totals();
            Current.Value = totals;
            var clock = Stopwatch.StartNew();
            context.Response.OnStarting(() =>
            {
                context.Response.Headers["Server-Timing"] = Format(clock.Elapsed.TotalMilliseconds, totals);
                return Task.CompletedTask;
            });
            await next();
        });

    private static string Format(double appMs, Totals totals)
    {
        // A command can still be running while the response starts (a streamed body).
        lock (totals)
            return string.Create(CultureInfo.InvariantCulture,
                $"app;dur={appMs:0.0}, db;dur={totals.DbMs:0.0};desc=\"{totals.Queries} queries\"");
    }

    /// <summary>Adds each command's duration to the current request's total, failed ones
    /// included (a unique-violation retry in <c>ClientIds</c> is exactly the slow request
    /// this header is for).</summary>
    /// <remarks>A reader's duration is EF's: it ends when the reader opens, so the time
    /// spent reading its rows shows under <c>app</c>. A large result set reads as API time.</remarks>
    public sealed class DbTime : DbCommandInterceptor
    {
        public static readonly DbTime Instance = new();

        private DbTime() { }

        private static void Add(TimeSpan duration)
        {
            var totals = Current.Value;
            if (totals == null) return; // a context used outside a request (startup, a sweeper)
            lock (totals)
            {
                totals.DbMs += duration.TotalMilliseconds;
                totals.Queries++;
            }
        }

        public override ValueTask<DbDataReader> ReaderExecutedAsync(DbCommand command,
            CommandExecutedEventData eventData, DbDataReader result, CancellationToken cancellationToken = default)
        {
            Add(eventData.Duration);
            return ValueTask.FromResult(result);
        }

        public override DbDataReader ReaderExecuted(DbCommand command, CommandExecutedEventData eventData,
            DbDataReader result)
        {
            Add(eventData.Duration);
            return result;
        }

        public override ValueTask<int> NonQueryExecutedAsync(DbCommand command, CommandExecutedEventData eventData,
            int result, CancellationToken cancellationToken = default)
        {
            Add(eventData.Duration);
            return ValueTask.FromResult(result);
        }

        public override int NonQueryExecuted(DbCommand command, CommandExecutedEventData eventData, int result)
        {
            Add(eventData.Duration);
            return result;
        }

        public override ValueTask<object?> ScalarExecutedAsync(DbCommand command, CommandExecutedEventData eventData,
            object? result, CancellationToken cancellationToken = default)
        {
            Add(eventData.Duration);
            return ValueTask.FromResult(result);
        }

        public override object? ScalarExecuted(DbCommand command, CommandExecutedEventData eventData, object? result)
        {
            Add(eventData.Duration);
            return result;
        }

        public override Task CommandFailedAsync(DbCommand command, CommandErrorEventData eventData,
            CancellationToken cancellationToken = default)
        {
            Add(eventData.Duration);
            return Task.CompletedTask;
        }

        public override void CommandFailed(DbCommand command, CommandErrorEventData eventData) =>
            Add(eventData.Duration);
    }
}
