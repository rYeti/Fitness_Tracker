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
