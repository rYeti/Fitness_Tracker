using FitTracker.Api.Services;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Presigning is an offline computation, so the one thing about the R2 store that can be checked
/// without a bucket — what a URL promises — is checked here, because a wrong signature is
/// exactly the kind of failure that no server log ever shows (docs/chat-attachments.md §16).
/// </summary>
public class R2ChatAttachmentStoreTests
{
    private static R2ChatAttachmentStore NewStore() =>
        new("acct", "bucket", "AKIAEXAMPLE", "secretsecretsecretsecretsecretsecretsecret", euJurisdiction: true);

    private static string SignedHeaders(Uri url)
    {
        var query = System.Web.HttpUtility.ParseQueryString(url.Query);
        return query["X-Amz-SignedHeaders"] ?? "";
    }

    [Fact]
    public void An_upload_url_with_a_content_type_signs_it_so_the_object_is_stored_as_that_type()
    {
        var url = NewStore().CreateUploadUrl("exercise-media/a/b", TimeSpan.FromMinutes(10), "video/mp4");

        Assert.Contains("content-type", SignedHeaders(url).Split(';'));
    }

    [Fact]
    public void Chats_upload_url_signs_no_content_type_exactly_as_before()
    {
        var url = NewStore().CreateUploadUrl("chat/a/b", TimeSpan.FromMinutes(10));

        Assert.DoesNotContain("content-type", SignedHeaders(url).Split(';'));
    }

    [Fact]
    public void A_download_url_signs_no_content_type_and_leaves_range_requests_open()
    {
        var url = NewStore().CreateDownloadUrl("exercise-media/a/b", TimeSpan.FromMinutes(15));

        // Only the host is signed, so a browser can add a Range header and seek.
        Assert.Equal("host", SignedHeaders(url));
    }
}
