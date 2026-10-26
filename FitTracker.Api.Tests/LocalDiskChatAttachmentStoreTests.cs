using FitTracker.Api.Controllers;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitTracker.Api.Tests;

public class LocalDiskChatAttachmentStoreTests : IDisposable
{
    private readonly string _parent = Path.Combine(Path.GetTempPath(), $"ff-local-store-{Guid.NewGuid():N}");
    private readonly LocalDiskChatAttachmentStore _store;

    public LocalDiskChatAttachmentStoreTests()
    {
        _store = new LocalDiskChatAttachmentStore(Path.Combine(_parent, "store"), "key", "http://localhost");
    }

    [Fact]
    public async Task A_key_inside_the_root_round_trips()
    {
        await _store.WriteAsync("chat/a/b", new MemoryStream([1, 2, 3]));

        Assert.Equal(3, await _store.GetObjectLengthAsync("chat/a/b"));
    }

    [Fact]
    public async Task A_key_that_climbs_out_of_the_root_is_refused()
    {
        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            _store.WriteAsync("../escape", new MemoryStream([1])));
    }

    [Fact]
    public async Task A_key_that_resolves_beside_the_root_with_a_shared_prefix_is_refused()
    {
        // ".../store2/x" starts with ".../store" as a string but is not inside it.
        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            _store.WriteAsync("../store2/x", new MemoryStream([1])));
        Assert.False(Directory.Exists(Path.Combine(_parent, "store2")));
    }

    [Fact]
    public async Task The_dev_download_route_serves_byte_ranges_so_video_can_seek()
    {
        await _store.WriteAsync("exercise-media/a/b", new MemoryStream([1, 2, 3, 4, 5]));
        var url = _store.CreateDownloadUrl("exercise-media/a/b", TimeSpan.FromMinutes(5));
        var query = System.Web.HttpUtility.ParseQueryString(url.Query);
        var services = new ServiceCollection().AddSingleton(_store).BuildServiceProvider();
        var controller = new ChatAttachmentController(null!, services);

        var result = controller.GetLocal("exercise-media/a/b", long.Parse(query["exp"]!), query["sig"]!);

        var file = Assert.IsType<FileStreamResult>(result);
        Assert.True(file.EnableRangeProcessing);
    }

    [Fact]
    public async Task A_listing_reports_each_objects_key_length_and_age_under_the_prefix_only()
    {
        await _store.WriteAsync("progress/u/p", new MemoryStream([1, 2, 3]));
        await _store.WriteAsync("chat/a/b", new MemoryStream([1]));

        var listed = Assert.Single(await _store.ListObjectsAsync("progress/"));

        Assert.Equal("progress/u/p", listed.Key);
        Assert.Equal(3, listed.Length);
        Assert.InRange(listed.LastModified, DateTime.UtcNow.AddMinutes(-1), DateTime.UtcNow.AddMinutes(1));
        Assert.Equal(DateTimeKind.Utc, listed.LastModified.Kind);
    }

    public void Dispose()
    {
        if (Directory.Exists(_parent)) Directory.Delete(_parent, recursive: true);
    }
}
