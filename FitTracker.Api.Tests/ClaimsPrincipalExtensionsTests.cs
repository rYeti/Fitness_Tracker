using System.Security.Claims;
using System.Text.RegularExpressions;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The one reading of a caller's id. It was copied into the hub, every controller, a filter and
/// the live-update middleware, and a copy that read only <c>NameIdentifier</c> once left the hub
/// refusing OAuth tokens the controllers accepted, and later left the sync controllers throwing
/// on tokens the hub and the console accepted.
/// </summary>
public class ClaimsPrincipalExtensionsTests
{
    private static ClaimsPrincipal Caller(params (string Type, string Value)[] claims) =>
        new(new ClaimsIdentity(claims.Select(c => new Claim(c.Type, c.Value)), authenticationType: "Test"));

    [Fact]
    public void The_id_is_read_from_NameIdentifier_then_sub_and_must_be_a_guid()
    {
        var id = Guid.NewGuid();
        var other = Guid.NewGuid();

        Assert.True(Caller((ClaimTypes.NameIdentifier, id.ToString())).TryGetUserId(out var fromNameIdentifier));
        Assert.Equal(id, fromNameIdentifier);

        // What an OAuth token carries.
        Assert.True(Caller(("sub", id.ToString())).TryGetUserId(out var fromSub));
        Assert.Equal(id, fromSub);

        Assert.True(Caller((ClaimTypes.NameIdentifier, id.ToString()), ("sub", other.ToString())).TryGetUserId(out var both));
        Assert.Equal(id, both);

        // The first claim found is the one parsed; a bad NameIdentifier doesn't fall back to sub.
        Assert.False(Caller((ClaimTypes.NameIdentifier, "robert"), ("sub", id.ToString())).TryGetUserId(out _));
        Assert.False(Caller().TryGetUserId(out _));
        Assert.False(((ClaimsPrincipal?)null).TryGetUserId(out _));
    }

    [Fact]
    public void An_all_zero_id_names_nobody()
    {
        // No user has it, so a token carrying it was never issued to one. Five controllers
        // answered it 404 with checks of their own and the rest went ahead as that nobody; it is
        // refused here once, and every controller answers it 401.
        var empty = Guid.Empty.ToString();

        Assert.False(Caller((ClaimTypes.NameIdentifier, empty)).TryGetUserId(out _));
        Assert.False(Caller(("sub", empty)).TryGetUserId(out _));
        // As with any NameIdentifier that names nobody, sub isn't tried instead.
        Assert.False(Caller((ClaimTypes.NameIdentifier, empty), ("sub", Guid.NewGuid().ToString())).TryGetUserId(out _));
    }

    [Fact]
    public async Task A_controller_answers_an_all_zero_id_401_without_reading_anything()
    {
        // WorkoutController was one of the five that answered 404 "User not found". Its check,
        // and the others', went when the extension started refusing the id.
        using var fx = new DbFixture();
        var controller = new WorkoutController(
            new WorkoutService(new WorkoutRepository(fx.Db), new SyncTombstoneRepository(fx.Db)))
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext { User = Caller((ClaimTypes.NameIdentifier, Guid.Empty.ToString())) },
            },
        };
        fx.Queries.Reset();

        Assert.IsType<UnauthorizedResult>(await controller.GetUserWorkouts());
        Assert.IsType<UnauthorizedResult>(await controller.CreateWorkout(new WorkoutRequestDto { Name = "Push Day" }));
        Assert.Equal(0, fx.Queries.Count);
    }

    /// <summary>The one file allowed to read a caller's claims.</summary>
    private const string Extension = "Services/ClaimsPrincipalExtensions.cs";

    [Fact]
    public void Nothing_else_in_the_api_reads_a_callers_claims()
    {
        // A rule in CLAUDE.md that 49 copies of the old parse contradicted, unnoticed, because
        // each copy worked for the tokens the app sends. This is what keeps the rule true. It
        // first looked only for the text FindFirst, which left every other way of reading a
        // claim open; ClaimReads says what it looks for now.
        var api = Path.Combine(RepositoryRoot(), "FitTracker.Api");
        var reads = Directory.EnumerateFiles(api, "*.cs", SearchOption.AllDirectories)
            .Where(path => !IsBuildOutput(api, path))
            .SelectMany(path => ClaimReadsIn(File.ReadAllText(path)).Select(read => (
                File: Path.GetRelativePath(api, path).Replace('\\', '/'),
                read.Line,
                read.What)))
            .ToList();

        // The one reading is found, which also shows the walk reached the source.
        Assert.Contains(reads, read => read.File == Extension);
        var elsewhere = reads
            .Where(read => read.File != Extension)
            .Select(read => $"{read.File}:{read.Line}: {read.What}")
            .ToList();
        Assert.True(
            elsewhere.Count == 0,
            "Read the caller with ClaimsPrincipal.TryGetUserId instead:\n" + string.Join("\n", elsewhere));
    }

    // One sample per way of reading, each caught by exactly one pattern. Without these, a
    // pattern that stopped matching would leave the test above passing on a clean tree, where
    // nothing could have failed it.
    [Theory]
    [InlineData("var id = User.FindFirst(IdClaim)?.Value;")]
    [InlineData("var id = User.FindFirstValue(IdClaim);")]
    [InlineData("var ids = User.FindAll(IdClaim);")]
    [InlineData("if (User.HasClaim(IdClaim, value)) return Ok();")]
    [InlineData("var id = User.Claims.First().Value;")]
    [InlineData("var id = token.Claims;")]
    [InlineData("var id = User.Identity?.Name;")]
    [InlineData("var id = HttpContext.User.Identity!.Name;")]
    [InlineData("var id = Context.UserIdentifier;")]
    [InlineData("public sealed class ByEmail : IUserIdProvider")]
    [InlineData("var id = _users.GetUserId(User);")]
    [InlineData("private static Guid GetUserId(ClaimsPrincipal principal) => Guid.Empty;")]
    [InlineData("const string IdClaim = ClaimTypes.NameIdentifier;")]
    [InlineData("options.TokenValidationParameters.NameClaimType = JwtRegisteredClaimNames.Sub;")]
    [InlineData("const string IdClaim = JwtRegisteredClaimNames.NameId;")]
    [InlineData("const string IdClaim = \"sub\";")]
    [InlineData("const string IdClaim = \"nameid\";")]
    public void The_rule_catches_each_way_of_reading(string line) => Assert.Single(ClaimReadsIn(line));

    [Theory]
    // Issuing a claim, as AuthService does when it mints a token.
    [InlineData("new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),")]
    [InlineData("new Claim(ClaimTypes.NameIdentifier, userId.ToString())")]
    [InlineData("new System.Security.Claims.Claim(type: \"sub\", value: id)")]
    // The namespace, and the one reading.
    [InlineData("using System.Security.Claims;")]
    [InlineData("if (!User.TryGetUserId(out var userId)) return Unauthorized();")]
    [InlineData("private Guid? GetUserId() => User.TryGetUserId(out var id) ? id : null;")]
    // A comment can name what it likes.
    [InlineData("    /// Reads ClaimTypes.NameIdentifier with FindFirst, never User.Identity.Name.")]
    [InlineData("    // User.Claims and \"sub\"")]
    public void The_rule_lets_issuing_and_the_one_reading_through(string line) => Assert.Empty(ClaimReadsIn(line));

    /// <summary>
    /// What counts as reading a caller's claims, which only <see cref="Extension"/> may do.
    /// </summary>
    /// <remarks>
    /// A line of the API's C# reads them if it
    /// <list type="bullet">
    /// <item>calls a principal's or an identity's lookups: <c>FindFirst</c>,
    /// <c>FindFirstValue</c>, <c>FindAll</c> or <c>HasClaim</c>;</item>
    /// <item>touches the <c>.Claims</c> of a principal, an identity or a token (the namespace,
    /// <c>System.Security.Claims</c>, is not a read);</item>
    /// <item>reads <c>Identity.Name</c>, which the framework fills from a claim;</item>
    /// <item>uses SignalR's own reading of the id, <c>UserIdentifier</c>, or implements the
    /// <c>IUserIdProvider</c> behind it;</item>
    /// <item>calls or declares a <c>GetUserId</c> that is handed something:
    /// <c>UserManager.GetUserId(principal)</c>, <c>IUserIdProvider.GetUserId(connection)</c>,
    /// or a helper given a principal to read. A parameterless <c>GetUserId()</c>, as several
    /// controllers keep, is allowed: it has only <c>User</c> to read, and it reads it through
    /// <c>TryGetUserId</c> or through one of the reads in this list;</item>
    /// <item>names the id's claim type (<c>ClaimTypes.NameIdentifier</c>,
    /// <c>JwtRegisteredClaimNames.Sub</c> or <c>.NameId</c>, <c>"sub"</c>, <c>"nameid"</c>)
    /// anywhere but as the type of a <c>new Claim(…)</c>. Making a claim issues it, which is
    /// what <c>AuthService</c> does when it mints a token, and is allowed anywhere.</item>
    /// </list>
    /// A line that is only a comment is skipped, so a comment can name any of these. The match
    /// is on text, not syntax, so <c>List&lt;T&gt;.FindAll</c> is caught too: use <c>Where</c>.
    /// </remarks>
    private static readonly (string What, Regex Pattern)[] ClaimReads =
    [
        ("calls a claim lookup", new Regex(@"\b(FindFirst|FindFirstValue|FindAll|HasClaim)\b")),
        ("reads .Claims", new Regex(@"(?<!\bSecurity)\.Claims\b")),
        ("reads Identity.Name", new Regex(@"[Ii]dentity\s*[!?]?\s*\.\s*Name\b")),
        ("uses SignalR's reading of the user id", new Regex(@"\b(UserIdentifier|IUserIdProvider)\b")),
        ("hands a GetUserId something to read", new Regex(@"\bGetUserId\s*\(\s*[^\s)]")),
        ("names the id's claim type outside new Claim(…)", new Regex(
            @"(?<!\bnew\s+(?:[\w.]+\.)?Claim\s*\(\s*(?:type\s*:\s*)?)" +
            @"(\bClaimTypes\.NameIdentifier\b|\bJwtRegisteredClaimNames\.(Sub|NameId)\b|""(sub|nameid)"")")),
    ];

    /// <summary>Every read of a caller's claims in <paramref name="source"/>, by line number,
    /// as <see cref="ClaimReads"/> defines one.</summary>
    private static IEnumerable<(int Line, string What)> ClaimReadsIn(string source)
    {
        var lines = source.Split('\n');
        for (var i = 0; i < lines.Length; i++)
        {
            if (lines[i].TrimStart().StartsWith("//", StringComparison.Ordinal)) continue;
            foreach (var (what, pattern) in ClaimReads)
            {
                if (pattern.IsMatch(lines[i])) yield return (i + 1, what);
            }
        }
    }

    private static bool IsBuildOutput(string api, string path)
    {
        var top = Path.GetRelativePath(api, path).Split(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)[0];
        return top is "bin" or "obj";
    }

    /// <summary>Walks up from the test assembly's output to the directory holding
    /// FitTracker.sln.</summary>
    private static string RepositoryRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "FitTracker.sln"))) dir = dir.Parent;
        Assert.NotNull(dir);
        return dir!.FullName;
    }
}
