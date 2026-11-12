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
/// Profile pictures: a column on the user, the bytes in the attachment store. What is worth a test is
/// what no type checks: who the list mints a URL for, the size cap a presigned PUT cannot hold, and
/// the objects a replaced picture and a deleted account leave behind. docs/profile-pictures.md.
/// </summary>
public class AvatarTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly InMemoryChatAttachmentStore _store = new();
    private readonly User _client;
    private readonly User _trainer;
    private readonly User _stranger;

    public AvatarTests()
    {
        _client = _fx.AddUser("Marco", "Fenn");
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _stranger = _fx.AddUser("Ines", "Okoye");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);
    }

    public void Dispose() => _fx.Dispose();

    private AvatarService Avatars(IChatAttachmentStore? store = null) => new(
        store ?? _store, _fx.Db, new ConfigurationBuilder().Build(), NullLogger<AvatarService>.Instance);

    private AvatarController Controller(Guid? callerId, IChatAttachmentStore? store = null) => new(Avatars(store))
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

    /// <summary>Uploads a picture as the app's PUT would and makes it current.</summary>
    private async Task<Guid> Give(User user, long bytes = 20_000)
    {
        var id = Guid.NewGuid();
        _store.SeedObject(AvatarService.Key(user.Id, id), bytes);
        Assert.Equal(AvatarOutcome.Ok, await Avatars().SetAsync(user.Id, id));
        return id;
    }

    private Guid? AvatarOf(User user) =>
        _fx.Db.Users.AsNoTracking().Single(u => u.Id == user.Id).AvatarId;

    [Fact]
    public void TheUploadUrlIsUnderTheCallersOwnAvatarPrefix()
    {
        var id = Guid.NewGuid();

        var url = Avatars().MintUpload(_client.Id, id)!.UploadUrl.ToString();

        Assert.Contains($"/avatar/{_client.Id:N}/{id:N}", url);
        Assert.DoesNotContain("chat/", url);
        Assert.DoesNotContain("progress/", url);
    }

    [Fact]
    public async Task APictureThatWasNeverUploadedIsRefusedAndTheOldOneStays()
    {
        var old = await Give(_client);

        Assert.Equal(AvatarOutcome.NotUploaded, await Avatars().SetAsync(_client.Id, Guid.NewGuid()));

        Assert.Equal(old, AvatarOf(_client));
        Assert.Contains(AvatarService.Key(_client.Id, old), _store.Objects.Keys);
    }

    [Fact]
    public async Task APictureOverTheCapIsDeletedAndRefused()
    {
        var id = Guid.NewGuid();
        _store.SeedObject(AvatarService.Key(_client.Id, id), 256 * 1024 + 1);

        Assert.Equal(AvatarOutcome.TooLarge, await Avatars().SetAsync(_client.Id, id));

        Assert.Null(AvatarOf(_client));
        Assert.Empty(_store.Objects);
    }

    [Fact]
    public async Task ANewPictureReplacesTheOldAndDeletesItsObjectAndAnyStrayUpload()
    {
        var old = await Give(_client);
        _store.SeedObject(AvatarService.Key(_client.Id, Guid.NewGuid()), 1000); // uploaded, never set
        var theirs = await Give(_trainer);

        var current = await Give(_client);

        Assert.Equal(current, AvatarOf(_client));
        Assert.Equal(
            new[] { AvatarService.Key(_client.Id, current), AvatarService.Key(_trainer.Id, theirs) }.Order(),
            _store.Objects.Keys.Order());
        Assert.NotEqual(old, current);
    }

    [Fact]
    public async Task AStoreThatFailsTheCleanUpStillSetsThePicture()
    {
        await Give(_client);
        var id = Guid.NewGuid();
        _store.SeedObject(AvatarService.Key(_client.Id, id), 1000);

        Assert.Equal(AvatarOutcome.Ok, await Avatars(new FailingDeletes(_store)).SetAsync(_client.Id, id));

        Assert.Equal(id, AvatarOf(_client));
    }

    [Fact]
    public async Task RemovingClearsTheColumnAndTheObjects()
    {
        await Give(_client);

        Assert.Equal(AvatarOutcome.Ok, await Avatars().RemoveAsync(_client.Id));

        Assert.Null(AvatarOf(_client));
        Assert.Empty(_store.Objects);
    }

    [Fact]
    public async Task TheListIsTheCallerAndTheOtherSideOfEachActiveRelationship()
    {
        var clients = await Give(_client);
        var trainers = await Give(_trainer);
        await Give(_stranger);
        var pending = _fx.AddUser("Lena", "Brandt");
        _fx.AddRelationship(_trainer.Id, pending.Id, TrainerClientStatus.Pending);
        await Give(pending);
        var ended = _fx.AddUser("Jonas", "Keller");
        _fx.AddRelationship(_trainer.Id, ended.Id, TrainerClientStatus.Revoked);
        await Give(ended);
        var noPicture = _fx.AddUser("Mia", "Vogel");
        _fx.AddRelationship(_trainer.Id, noPicture.Id, TrainerClientStatus.Active);

        var forTrainer = await Avatars().ListAsync(_trainer.Id);
        var forClient = await Avatars().ListAsync(_client.Id);
        var forStranger = await Avatars().ListAsync(_stranger.Id);

        Assert.Equal(_trainer.Id, forTrainer.Me);
        Assert.Equal(new[] { _client.Id, _trainer.Id }.Order(), forTrainer.People.Select(p => p.UserId).Order());
        Assert.Equal(new[] { _client.Id, _trainer.Id }.Order(), forClient.People.Select(p => p.UserId).Order());
        Assert.Equal([_stranger.Id], forStranger.People.Select(p => p.UserId));
        var mine = forClient.People.Single(p => p.UserId == _client.Id);
        Assert.Equal(clients, mine.AvatarId);
        Assert.Contains($"/avatar/{_client.Id:N}/{clients:N}", mine.Url.ToString());
        Assert.Equal(trainers, forClient.People.Single(p => p.UserId == _trainer.Id).AvatarId);
    }

    [Fact]
    public async Task TheListIsOneQueryHoweverLongTheRoster()
    {
        _fx.FillRoster(_trainer.Id, 30);
        _fx.Queries.Reset();

        await Avatars().ListAsync(_trainer.Id);

        Assert.Equal(1, _fx.Queries.Count);
    }

    [Fact]
    public async Task ADisabledStoreAnswersNotEnabledAndTouchesNothing()
    {
        var disabled = new DisabledChatAttachmentStore();

        var list = await Avatars(disabled).ListAsync(_client.Id);

        Assert.False(list.Enabled);
        Assert.Empty(list.People);
        Assert.Null(Avatars(disabled).MintUpload(_client.Id, Guid.NewGuid()));
        Assert.Equal(AvatarOutcome.Disabled, await Avatars(disabled).SetAsync(_client.Id, Guid.NewGuid()));
        Assert.Equal(AvatarOutcome.Disabled, await Avatars(disabled).RemoveAsync(_client.Id));
    }

    [Fact]
    public async Task TheControllerMapsEachOutcomeToItsStatus()
    {
        var body = new AvatarRequestDto { AvatarId = Guid.NewGuid() };

        Assert.IsType<UnauthorizedResult>(await Controller(null).GetAll());
        Assert.IsType<UnauthorizedResult>(await Controller(null).Set(body));
        Assert.IsType<BadRequestObjectResult>(await Controller(_client.Id).Set(new AvatarRequestDto()));
        Assert.IsType<BadRequestObjectResult>(await Controller(_client.Id).Set(body));
        Assert.Equal(503, ((ObjectResult)Controller(_client.Id, new DisabledChatAttachmentStore()).MintUpload(body)).StatusCode);
        _store.SeedObject(AvatarService.Key(_client.Id, body.AvatarId), 1000);
        Assert.IsType<NoContentResult>(await Controller(_client.Id).Set(body));
        Assert.IsType<NoContentResult>(await Controller(_client.Id).Remove());
    }

    [Fact]
    public async Task DeletingTheAccountDeletesItsPicturesAndNobodyElses()
    {
        var user = _fx.AddUser("Sam", "Reyes");
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword("hunter2");
        _fx.Db.SaveChanges();
        await Give(user);
        var theirs = await Give(_client);
        var auth = new AuthService(
            new UserRepository(_fx.Db), new ConfigurationBuilder().Build(), _fx.Db, null!,
            new TrainerLicenceRepository(_fx.Db), _store, NullLogger<AuthService>.Instance,
            new NoProgressPhotos(), new NoSubscriptions());

        Assert.True(await auth.DeleteAccountAsync(user.Id, "hunter2"));

        Assert.Equal([AvatarService.Key(_client.Id, theirs)], _store.Objects.Keys);
    }

    private sealed class FailingDeletes(InMemoryChatAttachmentStore inner) : IChatAttachmentStore
    {
        public bool IsConfigured => true;
        public Uri CreateUploadUrl(string objectKey, TimeSpan ttl, string? contentType = null) => inner.CreateUploadUrl(objectKey, ttl, contentType);
        public Uri CreateDownloadUrl(string objectKey, TimeSpan ttl) => inner.CreateDownloadUrl(objectKey, ttl);
        public Task<long?> GetObjectLengthAsync(string objectKey, CancellationToken cancellationToken = default) => inner.GetObjectLengthAsync(objectKey, cancellationToken);
        public Task DeleteManyAsync(IReadOnlyList<string> objectKeys, CancellationToken cancellationToken = default) => throw new IOException("bucket is down");
        public Task<IReadOnlyList<string>> ListKeysAsync(string prefix, CancellationToken cancellationToken = default) => inner.ListKeysAsync(prefix, cancellationToken);
    }
}
