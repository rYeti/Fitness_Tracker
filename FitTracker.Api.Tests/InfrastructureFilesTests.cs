using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Dockerfiles, workflows and nginx configs are read by nothing the compiler or the other
/// tests see, so a rule about them lasts only if a test reads the file
/// (docs/security-low-findings-infra.md).
/// </summary>
public class InfrastructureFilesTests
{
    [Fact]
    public void The_api_image_does_not_run_as_root()
    {
        var lines = ReadLines("FitTracker.Api", "Dockerfile");
        var runtime = lines.Skip(Array.FindLastIndex(lines, l => l.StartsWith("FROM "))).ToArray();

        Assert.Contains("USER $APP_UID", runtime);
        // A USER before the files are copied would be fine too, but one after the
        // ENTRYPOINT's stage began is what counts: the last one wins.
        Assert.Equal("USER $APP_UID", runtime.Last(l => l.StartsWith("USER ")));
    }

    [Fact]
    public void The_api_build_context_leaves_out_build_output_and_local_settings()
    {
        var ignored = ReadLines("FitTracker.Api", ".dockerignore");

        Assert.Contains("bin/", ignored);
        Assert.Contains("obj/", ignored);
        Assert.Contains("**/appsettings.*.json", ignored);
        // The base settings file is part of the app: nothing may exclude it.
        Assert.DoesNotContain(ignored, l => l.Contains("appsettings.json"));
    }

    [Fact]
    public void The_website_image_serves_neither_its_dockerfile_nor_its_tools()
    {
        var ignored = ReadLines("website", ".dockerignore");

        Assert.Contains("Dockerfile", ignored);
        Assert.Contains("tools/", ignored);
        Assert.Contains(".dockerignore", ignored);
    }

    [Theory]
    [InlineData("github-actions")]
    [InlineData("nuget")]
    [InlineData("pub")]
    [InlineData("npm")]
    public void Dependabot_knows_every_package_ecosystem_the_repo_uses(string ecosystem)
    {
        Assert.Contains($"- package-ecosystem: {ecosystem}", ReadLines(".github", "dependabot.yml"));
    }

    [Theory]
    [InlineData("api.yml", "dotnet list FitTracker.sln package --vulnerable --include-transitive")]
    [InlineData("web.yml", "dart pub outdated --json")]
    [InlineData("web.yml", "npm audit --audit-level=high")]
    public void Ci_compares_the_packages_against_the_advisory_database(string workflow, string command)
    {
        Assert.Contains(ReadLines(".github", "workflows", workflow), l => l.Contains(command));
    }

    [Fact]
    public void Every_action_in_every_workflow_is_pinned_to_a_commit()
    {
        var workflows = Directory.GetFiles(Path.Combine(RepositoryRoot(), ".github", "workflows"), "*.yml");
        Assert.NotEmpty(workflows);

        var unpinned = workflows
            .SelectMany(f => File.ReadAllLines(f).Select(l => (File: Path.GetFileName(f), Line: l.Trim())))
            .Where(x => IsUses(x.Line) && !Regex.IsMatch(x.Line, @"uses: [\w./-]+@[0-9a-f]{40}( |$)"));

        Assert.Empty(unpinned);
    }

    /// <summary>The release job decodes the upload keystore and holds the Play service
    /// account, so the only code it runs from outside this repository is GitHub's own.</summary>
    [Fact]
    public void The_release_job_runs_no_third_party_action()
    {
        var uses = ReadLines(".github", "workflows", "android-release.yml").Where(IsUses).ToArray();

        Assert.NotEmpty(uses);
        Assert.All(uses, l => Assert.Contains("uses: actions/", l));
    }

    /// <summary>The console's policy is in two places, index.html's meta tag and nginx's
    /// header, and a browser enforces both: a script source one of them lacks is refused,
    /// silently. The splash script is allowed by its hash, so editing it without the
    /// hash stops the splash from ever being removed (docs/security-low-findings-infra.md §6).</summary>
    [Fact]
    public void The_console_policy_allows_each_inline_script_by_hash_and_nothing_inline_else()
    {
        var html = File.ReadAllText(Path.Combine(RepositoryRoot(), "fittnes_tracker", "web", "index.html"));
        var nginx = File.ReadAllText(Path.Combine(RepositoryRoot(), "fittnes_tracker", "nginx.conf"));

        var meta = Regex.Match(html, "http-equiv=\"Content-Security-Policy\" content=\"([^\"]+)\"").Groups[1].Value;
        var header = Regex.Match(nginx, "add_header Content-Security-Policy \"([^\"]+)\" always;").Groups[1].Value;
        string Directive(string policy, string name) =>
            policy.Split(';').Select(d => d.Trim()).Single(d => d.StartsWith(name + " "));

        var scriptSrc = Directive(meta, "script-src");
        Assert.Equal(scriptSrc, Directive(header, "script-src"));
        Assert.DoesNotContain("'unsafe-inline'", scriptSrc);
        Assert.DoesNotContain("'unsafe-eval'", scriptSrc);

        var inline = Regex.Matches(html, @"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", RegexOptions.Singleline);
        Assert.NotEmpty(inline);
        foreach (Match script in inline)
        {
            var hash = Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(script.Groups[1].Value)));
            Assert.Contains($"'sha256-{hash}'", scriptSrc);
        }

        foreach (var required in new[] { "default-src 'self'", "object-src 'none'", "base-uri 'self'", "frame-ancestors 'none'" })
        {
            Assert.Contains(required, header);
        }
        Assert.Contains("add_header Permissions-Policy", nginx);
    }

    private static bool IsUses(string line) => Regex.IsMatch(line, @"^(- )?uses:");

    private static string[] ReadLines(params string[] path) =>
        File.ReadAllLines(Path.Combine([RepositoryRoot(), .. path])).Select(l => l.Trim()).ToArray();

    private static string RepositoryRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "FitTracker.sln"))) dir = dir.Parent;
        Assert.NotNull(dir);
        return dir!.FullName;
    }
}
