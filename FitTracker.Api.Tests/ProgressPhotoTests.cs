using System.Security.Claims;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Progress photos: rows in the database, bytes in the attachment store. The failure modes worth a
/// test are the ones the type system cannot see (a presigned PUT has no size cap, a key under
/// <c>chat/</c> is reaped, a cascade-deleted row leaves its blobs behind). See
/// docs/trainer-progress-photos.md.
/// </summary>
public class ProgressPhotoTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly InMemoryChatAttachmentStore _store = new();
    private readonly User _client;
    private readonly User _trainer;
    private readonly User _someoneElse;

    public ProgressPhotoTests()
    {
        _client = _fx.AddUser("Marco", "Fenn");
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _someoneElse = _fx.AddUser("Ines", "Okoye");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);
    }

    public void Dispose() => _fx.Dispose();

    private ProgressPhotoService Photos(IChatAttachmentStore? store = null, long? maxImageBytes = null) => new(
        store ?? _store,
        new ProgressPhotoRepository(_fx.Db),
        new TrainerClientService(
            new TrainerClientRepository(_fx.Db),
            new TrainerLicenceRepository(_fx.Db),
            new TrainerNutrientPinRepository(_fx.Db),
            new UserNutrientPinRepository(_fx.Db),
            new RevenueCatSubscriptionRepository(_fx.Db)),
        new ConfigurationBuilder().AddInMemoryCollection(maxImageBytes is { } m
            ? new Dictionary<string, string?> { ["Attachments:MaxImageBytes"] = m.ToString() }
            : []).Build(),
        NullLogger<ProgressPhotoService>.Instance);

    private ProgressPhotoController Controller(Guid? callerId, IChatAttachmentStore? store = null) => new(Photos(store))
    {
        ControllerContext = new ControllerContext
        {
            HttpContext = new DefaultHttpContext
            {
                User = new ClaimsPrincipal(callerId is { } id
                    ? new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, id.ToString())], "Test")
                    : new ClaimsIdentity()),
            },
        },
    };

    /// <summary>What the app's two PUTs leave behind.</summary>
    private void Upload(Guid userId, Guid photoId, long full = 200_000, long thumb = 20_000)
    {
        _store.SeedObject(ProgressPhotoService.FullKey(userId, photoId), full);
        _store.SeedObject(ProgressPhotoService.ThumbKey(userId, photoId), thumb);
    }

    private static ProgressPhotoCreateRequestDto Create(Guid? id, DateTime? takenAt = null) =>
        new() { Id = id, TakenAt = takenAt ?? DateTime.UtcNow.AddMinutes(-5) };

    private async Task<Guid> AddPhoto(User owner, DateTime? takenAt = null)
    {
        var id = Guid.NewGuid();
        Upload(owner.Id, id);
        var created = await Photos().CreateAsync(owner.Id, Create(id, takenAt));
        Assert.Equal(ProgressPhotoOutcome.Ok, created.Outcome);
        return id;
    }

    // ── Upload URLs ──────────────────────────────────────────────────────────

    [Fact]
    public async Task UploadUrlsAreForTheCallersOwnProgressPrefixAndNeverChat()
    {
        var id = Guid.NewGuid();

        var result = await Photos().MintUploadAsync(_client.Id, id);

        Assert.Equal(ProgressPhotoOutcome.Ok, result.Outcome);
        Assert.Contains($"progress/{_client.Id:N}/{id:N}?upload", result.Value!.UploadUrl.ToString());
        Assert.Contains($"progress/{_client.Id:N}/{id:N}_t?upload", result.Value.ThumbUploadUrl.ToString());
        // The bucket's 45-day lifecycle rule and the weekly reaper both work on chat/.
        Assert.DoesNotContain("chat/", result.Value.UploadUrl.ToString());
        Assert.DoesNotContain("chat/", result.Value.ThumbUploadUrl.ToString());
    }

    [Fact]
    public async Task AnIdThatIsSomeoneElsesGetsNoUploadUrl()
    {
        var id = await AddPhoto(_someoneElse);

        var result = await Photos().MintUploadAsync(_client.Id, id);

        Assert.Equal(ProgressPhotoOutcome.IdBelongsElsewhere, result.Outcome);
        Assert.Null(result.Value);
    }

    [Fact]
    public async Task ARecordedPhotoGetsNoNewUploadUrl()
    {
        // Its objects were measured by the create; a fresh PUT URL would let either be replaced
        // with anything afterwards, and the trainer's grid would load it.
        var id = await AddPhoto(_client);
        var putsBefore = _store.PutCount;

        var result = await Photos().MintUploadAsync(_client.Id, id);

        Assert.Equal(ProgressPhotoOutcome.AlreadyRecorded, result.Outcome);
        Assert.Null(result.Value);
        Assert.Equal(putsBefore, _store.PutCount);
        var answer = Assert.IsType<ConflictObjectResult>(await Controller(_client.Id).MintUpload(new() { PhotoId = id }));
        Assert.Contains("photo_already_recorded", answer.Value!.ToString());
    }

    // ── Create ───────────────────────────────────────────────────────────────

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public async Task ACreateNeedsBothObjectsInTheStore(bool full, bool thumb)
    {
        var id = Guid.NewGuid();
        if (full) _store.SeedObject(ProgressPhotoService.FullKey(_client.Id, id), 1000);
        if (thumb) _store.SeedObject(ProgressPhotoService.ThumbKey(_client.Id, id), 1000);

        var result = await Photos().CreateAsync(_client.Id, Create(id));

        Assert.Equal(ProgressPhotoOutcome.NotUploaded, result.Outcome);
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task ACreateRepeatedWithTheSameIdIsOneRow()
    {
        var id = Guid.NewGuid();
        Upload(_client.Id, id);

        var first = await Photos().CreateAsync(_client.Id, Create(id));
        var again = await Photos().CreateAsync(_client.Id, Create(id));

        Assert.Equal(ProgressPhotoOutcome.Ok, again.Outcome);
        Assert.Equal(id, first.Value!.Id);
        Assert.Equal(id, again.Value!.Id);
        Assert.Equal(first.Value.TakenAt, again.Value.TakenAt);
        Assert.Equal(1, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task AnObjectOverTheCapIsDeletedAndNoRowIsMade()
    {
        // A presigned PUT cannot bind a size: this check, on the object as it is, is the cap.
        var id = Guid.NewGuid();
        Upload(_client.Id, id, full: 9_000, thumb: 100);

        var result = await Photos(maxImageBytes: 8_000).CreateAsync(_client.Id, Create(id));

        Assert.Equal(ProgressPhotoOutcome.TooLarge, result.Outcome);
        Assert.Empty(_store.Objects);
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task AThumbnailHasACapOfItsOwnFarBelowTheImages()
    {
        // The grid loads up to 200 thumbnails: one that is as big as a full image is not one.
        var id = Guid.NewGuid();
        Upload(_client.Id, id, full: 200_000, thumb: 300_000);

        var result = await Photos().CreateAsync(_client.Id, Create(id));

        Assert.Equal(ProgressPhotoOutcome.TooLarge, result.Outcome);
        Assert.Empty(_store.Objects);
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task AnObjectAtTheCapIsAccepted()
    {
        var id = Guid.NewGuid();
        Upload(_client.Id, id, full: 8_000, thumb: 100);

        var result = await Photos(maxImageBytes: 8_000).CreateAsync(_client.Id, Create(id));

        Assert.Equal(ProgressPhotoOutcome.Ok, result.Outcome);
    }

    [Theory]
    [InlineData(2)]      // days from now
    [InlineData(-20000)] // before 2000
    public async Task ATakenAtThatIsAbsurdIsRefused(int daysFromNow)
    {
        var id = Guid.NewGuid();
        Upload(_client.Id, id);

        var result = await Photos().CreateAsync(_client.Id, Create(id, DateTime.UtcNow.AddDays(daysFromNow)));

        Assert.Equal(ProgressPhotoOutcome.InvalidTakenAt, result.Outcome);
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task ATakenAtWithNoZoneIsReadAsUtcAndOneWithAnOffsetIsConverted()
    {
        var noZone = new DateTime(2026, 10, 12, 9, 30, 0, DateTimeKind.Unspecified);
        var a = await Photos().CreateAsync(_client.Id, Create(Uploaded(), noZone));
        Assert.Equal(new DateTime(2026, 10, 12, 9, 30, 0, DateTimeKind.Utc), a.Value!.TakenAt);
        Assert.Equal(DateTimeKind.Utc, a.Value.TakenAt.Kind);

        var offset = new DateTimeOffset(2026, 10, 12, 9, 30, 0, TimeSpan.FromHours(2)).LocalDateTime;
        var b = await Photos().CreateAsync(_client.Id, Create(Uploaded(), offset));
        Assert.Equal(new DateTime(2026, 10, 12, 7, 30, 0, DateTimeKind.Utc), b.Value!.TakenAt);

        Guid Uploaded()
        {
            var id = Guid.NewGuid();
            Upload(_client.Id, id);
            return id;
        }
    }

    [Fact]
    public async Task ACreateUnderAnIdThatIsSomeoneElsesIsRefused()
    {
        var id = await AddPhoto(_someoneElse);
        // The caller uploaded under their own prefix, as /upload would have let them before the
        // row existed; the row is the other user's.
        Upload(_client.Id, id);

        await Assert.ThrowsAsync<ClientIdConflictException>(() => Photos().CreateAsync(_client.Id, Create(id)));

        Assert.Equal(_someoneElse.Id, (await _fx.Db.ProgressPhotos.AsNoTracking().SingleAsync()).UserId);
    }

    // ── The list ─────────────────────────────────────────────────────────────

    [Fact]
    public async Task TheListIsTheCallersOwnNewestFirstWithUrlsUnderTheProgressPrefix()
    {
        var older = await AddPhoto(_client, DateTime.UtcNow.AddDays(-30));
        var newer = await AddPhoto(_client, DateTime.UtcNow.AddDays(-2));
        await AddPhoto(_someoneElse);

        var list = await Photos().ListAsync(_client.Id);

        Assert.True(list.Enabled);
        Assert.Equal([newer, older], list.Photos.Select(p => p.Id));
        Assert.All(list.Photos, p =>
        {
            Assert.Contains($"progress/{_client.Id:N}/{p.Id:N}?download", p.Url.ToString());
            Assert.Contains($"progress/{_client.Id:N}/{p.Id:N}_t?download", p.ThumbUrl.ToString());
            Assert.Equal(DateTimeKind.Utc, p.TakenAt.Kind);
        });
    }

    [Fact]
    public async Task AnEmptyListIsEmptyAndEnabled()
    {
        var list = await Photos().ListAsync(_client.Id);

        Assert.True(list.Enabled);
        Assert.Equal(8L * 1024 * 1024, list.MaxImageBytes);
        Assert.Empty(list.Photos);
    }

    // ── Delete ───────────────────────────────────────────────────────────────

    [Fact]
    public async Task DeletingRemovesBothObjectsAndTheRow()
    {
        var id = await AddPhoto(_client);

        var outcome = await Photos().DeleteAsync(_client.Id, id);

        Assert.Equal(ProgressPhotoOutcome.Ok, outcome);
        Assert.Empty(_store.Objects);
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task SomeoneElsesPhotoCannotBeDeletedAndKeepsItsObjects()
    {
        var id = await AddPhoto(_someoneElse);

        var outcome = await Photos().DeleteAsync(_client.Id, id);

        Assert.Equal(ProgressPhotoOutcome.NotFound, outcome);
        Assert.Equal(2, _store.Objects.Count);
        Assert.Equal(1, await _fx.Db.ProgressPhotos.CountAsync());
    }

    [Fact]
    public async Task AFailedObjectDeleteLeavesTheRowSoTheAppCanTryAgain()
    {
        var id = await AddPhoto(_client);
        var failing = new FailingStore(_store);

        await Assert.ThrowsAsync<IOException>(() => Photos(failing).DeleteAsync(_client.Id, id));

        Assert.Equal(1, await _fx.Db.ProgressPhotos.CountAsync());
        Assert.Equal(2, _store.Objects.Count);
    }

    // ── The console's read ───────────────────────────────────────────────────

    [Fact]
    public async Task AnActiveTrainerSeesTheirClientsPhotos()
    {
        var id = await AddPhoto(_client);

        var list = await Photos().ListForTrainerAsync(_trainer.Id, _client.Id);

        Assert.Equal([id], list!.Photos.Select(p => p.Id));
    }

    [Fact]
    public async Task AStrangerSeesNothing()
    {
        await AddPhoto(_client);

        Assert.Null(await Photos().ListForTrainerAsync(_someoneElse.Id, _client.Id));
    }

    [Fact]
    public async Task ATrainerWhoseRelationshipEndedSeesNothingAndANewOneSeesAllOfIt()
    {
        var id = await AddPhoto(_client, DateTime.UtcNow.AddDays(-400));
        var relationship = await _fx.Db.TrainerClients.SingleAsync(r => r.TrainerId == _trainer.Id);
        relationship.Status = TrainerClientStatus.Revoked;
        await _fx.Db.SaveChangesAsync();
        var successor = _fx.AddUser("Lee", "Park");
        _fx.AddRelationship(successor.Id, _client.Id, TrainerClientStatus.Active);

        Assert.Null(await Photos().ListForTrainerAsync(_trainer.Id, _client.Id));
        // Access is the relationship at the moment of the read, so the history comes with it.
        Assert.Equal([id], (await Photos().ListForTrainerAsync(successor.Id, _client.Id))!.Photos.Select(p => p.Id));
    }

    [Fact]
    public async Task TheConsoleEndpointAnswers404ForAStrangerAnd401ForNoUser()
    {
        await AddPhoto(_client);
        var console = new TrainerConsoleController(null!, null!, null!, null!, null!)
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity(
                        [new Claim(ClaimTypes.NameIdentifier, _someoneElse.Id.ToString())], "Test")),
                },
            },
        };

        Assert.IsType<NotFoundResult>(await console.GetClientPhotos(_client.Id, Photos()));

        console.ControllerContext.HttpContext.User = new ClaimsPrincipal(new ClaimsIdentity());
        Assert.IsType<UnauthorizedResult>(await console.GetClientPhotos(_client.Id, Photos()));
    }

    // ── A deployment with no store ───────────────────────────────────────────

    [Fact]
    public async Task WithNoStoreTheListSaysDisabledAndNothingElseWorks()
    {
        var disabled = new DisabledChatAttachmentStore();
        var photos = Photos(disabled);

        var list = await photos.ListAsync(_client.Id);
        Assert.False(list.Enabled);
        Assert.Empty(list.Photos);

        Assert.Equal(ProgressPhotoOutcome.Disabled, (await photos.MintUploadAsync(_client.Id, Guid.NewGuid())).Outcome);
        Assert.Equal(ProgressPhotoOutcome.Disabled, (await photos.CreateAsync(_client.Id, Create(Guid.NewGuid()))).Outcome);
        Assert.Equal(ProgressPhotoOutcome.Disabled, await photos.DeleteAsync(_client.Id, Guid.NewGuid()));
        await photos.DeleteAllAsync(_client.Id);
    }

    [Fact]
    public async Task TheControllerMapsEachOutcomeToItsStatus()
    {
        var mine = await AddPhoto(_client);
        var theirs = await AddPhoto(_someoneElse);
        var c = Controller(_client.Id);

        Assert.IsType<OkObjectResult>(await c.MintUpload(new() { PhotoId = Guid.NewGuid() }));
        Assert.IsType<BadRequestObjectResult>(await c.MintUpload(new() { PhotoId = Guid.Empty }));
        Assert.IsType<ConflictObjectResult>(await c.MintUpload(new() { PhotoId = theirs }));
        Assert.Equal(400, ((BadRequestObjectResult)await c.Create(Create(Guid.NewGuid()))).StatusCode);
        Assert.IsType<NotFoundResult>(await c.Delete(theirs));
        Assert.IsType<NoContentResult>(await c.Delete(mine));
        Assert.IsType<UnauthorizedResult>(await Controller(null).GetAll());
        Assert.Equal(503, ((ObjectResult)await Controller(_client.Id, new DisabledChatAttachmentStore())
            .MintUpload(new() { PhotoId = Guid.NewGuid() })).StatusCode);
    }

    // ── Account deletion ─────────────────────────────────────────────────────

    private AuthService Auth(IChatAttachmentStore store) => new(
        new UserRepository(_fx.Db), new ConfigurationBuilder().Build(), _fx.Db, null!,
        new TrainerLicenceRepository(_fx.Db), store, NullLogger<AuthService>.Instance, Photos(store), new NoSubscriptions());

    private User SignUp(string password)
    {
        var user = _fx.AddUser("Sam", "Reyes");
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(password);
        _fx.Db.SaveChanges();
        return user;
    }

    [Fact]
    public async Task DeletingTheAccountDeletesEveryObjectUnderItsPrefixIncludingOnesWithNoRow()
    {
        var user = SignUp("hunter2");
        await AddPhoto(user);
        await AddPhoto(user);
        // Uploaded, then the create never happened: only the prefix finds it.
        _store.SeedObject(ProgressPhotoService.FullKey(user.Id, Guid.NewGuid()), 1);
        await AddPhoto(_client);

        Assert.True(await Auth(_store).DeleteAccountAsync(user.Id, "hunter2"));

        Assert.Equal(2, _store.Objects.Count);
        Assert.All(_store.Objects.Keys, k => Assert.StartsWith($"progress/{_client.Id:N}/", k));
        Assert.Equal(1, await _fx.Db.ProgressPhotos.CountAsync());
        Assert.Null(await _fx.Db.Users.FindAsync(user.Id));
    }

    [Fact]
    public async Task AStoreThatIsDownNeverBlocksDeletingTheAccount()
    {
        var user = SignUp("hunter2");
        await AddPhoto(user);

        Assert.True(await Auth(new FailingStore(_store)).DeleteAccountAsync(user.Id, "hunter2"));

        Assert.Null(await _fx.Db.Users.FindAsync(user.Id));
        Assert.Equal(0, await _fx.Db.ProgressPhotos.CountAsync()); // the cascade took the rows
        Assert.Equal(2, _store.Objects.Count); // left for the reaper's reconciliation (ChatAttachmentReaperTests)
    }

    [Fact]
    public async Task AWrongPasswordDeletesNoPhotos()
    {
        var user = SignUp("hunter2");
        await AddPhoto(user);

        Assert.False(await Auth(_store).DeleteAccountAsync(user.Id, "wrong"));

        Assert.Equal(2, _store.Objects.Count);
    }

    /// <summary>A store whose deletes and listings fail, as a bucket outage would.</summary>
    private sealed class FailingStore(InMemoryChatAttachmentStore inner) : IChatAttachmentStore
    {
        public bool IsConfigured => true;
        public Uri CreateUploadUrl(string objectKey, TimeSpan ttl, string? contentType = null) => inner.CreateUploadUrl(objectKey, ttl, contentType);
        public Uri CreateDownloadUrl(string objectKey, TimeSpan ttl) => inner.CreateDownloadUrl(objectKey, ttl);
        public Task<long?> GetObjectLengthAsync(string objectKey, CancellationToken cancellationToken = default) =>
            inner.GetObjectLengthAsync(objectKey, cancellationToken);
        public Task DeleteManyAsync(IReadOnlyList<string> objectKeys, CancellationToken cancellationToken = default) =>
            throw new IOException("bucket down");
        public Task<IReadOnlyList<StoredObject>> ListObjectsAsync(string prefix, CancellationToken cancellationToken = default) =>
            inner.ListObjectsAsync(prefix, cancellationToken);
    }
}
