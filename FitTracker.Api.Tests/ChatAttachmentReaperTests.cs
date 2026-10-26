using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

public class ChatAttachmentReaperTests
{
    private static (ChatAttachmentReaper reaper, InMemoryChatAttachmentStore store) NewReaper(ChatScenario ctx, int orphanGraceHours = 24)
    {
        var store = new InMemoryChatAttachmentStore();
        var services = new ServiceCollection();
        services.AddSingleton<IChatAttachmentStore>(store);
        services.AddScoped<IChatAttachmentRepository>(_ => new ChatAttachmentRepository(ctx.Db));
        services.AddScoped<IExerciseMediaRepository>(_ => new ExerciseMediaRepository(ctx.Db));
        services.AddScoped<IProgressPhotoRepository>(_ => new ProgressPhotoRepository(ctx.Db));
        var provider = services.BuildServiceProvider();

        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["Attachments:OrphanGraceHours"] = orphanGraceHours.ToString(),
            })
            .Build();

        var reaper = new ChatAttachmentReaper(
            provider.GetRequiredService<IServiceScopeFactory>(),
            NullLogger<ChatAttachmentReaper>.Instance,
            configuration);

        return (reaper, store);
    }

    [Fact]
    public async Task Sweeps_an_uncommitted_attachment_past_its_grace_period()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var attachment = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId, createdAt: DateTime.UtcNow.AddHours(-48));
        store.SeedObject(attachment.ObjectKey, attachment.DeclaredByteLength);

        await reaper.RunOrphanSweepAsync();

        Assert.Contains(attachment.ObjectKey, store.DeletedKeys);
        Assert.Empty(ctx.Db.ChatAttachments.Where(a => a.Id == attachment.Id));
    }

    [Fact]
    public async Task Does_not_sweep_a_committed_attachment()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var attachment = ctx.AddAttachment(
            ctx.Relationship.Id, ctx.TrainerId,
            createdAt: DateTime.UtcNow.AddHours(-48),
            committedAt: DateTime.UtcNow.AddHours(-47),
            messageId: Guid.NewGuid());
        store.SeedObject(attachment.ObjectKey, attachment.DeclaredByteLength);

        await reaper.RunOrphanSweepAsync();

        Assert.DoesNotContain(attachment.ObjectKey, store.DeletedKeys);
        Assert.Single(ctx.Db.ChatAttachments.Where(a => a.Id == attachment.Id));
    }

    [Fact]
    public async Task Does_not_sweep_an_uncommitted_attachment_still_within_its_grace_period()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var attachment = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId, createdAt: DateTime.UtcNow.AddMinutes(-5));
        store.SeedObject(attachment.ObjectKey, attachment.DeclaredByteLength);

        await reaper.RunOrphanSweepAsync();

        Assert.DoesNotContain(attachment.ObjectKey, store.DeletedKeys);
        Assert.Single(ctx.Db.ChatAttachments.Where(a => a.Id == attachment.Id));
    }

    [Fact]
    public async Task Reconciliation_deletes_a_bucket_object_with_no_matching_row()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        // Simulates a blob orphaned by a TrainerClient cascade delete: the row
        // is gone, but nobody told the bucket.
        store.SeedObject($"chat/{ctx.Relationship.Id:N}/{Guid.NewGuid():N}", 1024);

        await reaper.RunReconciliationAsync();

        Assert.Empty(store.Objects);
    }

    [Fact]
    public async Task Reconciliation_leaves_a_bucket_object_that_has_a_matching_row_alone()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var attachment = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        store.SeedObject(attachment.ObjectKey, attachment.DeclaredByteLength);

        await reaper.RunReconciliationAsync();

        Assert.Contains(attachment.ObjectKey, store.Objects.Keys);
    }

    // ── Progress photos: judged against their own table, never chat's ───────

    private static ProgressPhoto PhotoRow(ChatScenario ctx, Guid userId, DateTime createdAt)
    {
        var row = new ProgressPhoto { Id = Guid.NewGuid(), UserId = userId, TakenAt = createdAt, CreatedAt = createdAt };
        ctx.Db.ProgressPhotos.Add(row);
        ctx.Db.SaveChanges();
        return row;
    }

    [Fact]
    public async Task Reconciliation_keeps_a_recorded_photo_and_an_upload_still_in_flight()
    {
        // A progress photo has no ChatAttachment row: reconciled against chat's table, every photo
        // in the bucket would be an object with no row. And an upload has no row until its create.
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var recordedAt = DateTime.UtcNow.AddDays(-30);
        var photo = PhotoRow(ctx, ctx.ClientId, recordedAt);
        store.SeedObject(ProgressPhotoService.FullKey(ctx.ClientId, photo.Id), 200_000, recordedAt.AddSeconds(-5));
        store.SeedObject(ProgressPhotoService.ThumbKey(ctx.ClientId, photo.Id), 20_000, recordedAt.AddSeconds(-4));
        var inFlight = ProgressPhotoService.FullKey(ctx.ClientId, Guid.NewGuid());
        store.SeedObject(inFlight, 200_000, DateTime.UtcNow.AddMinutes(-3));

        await reaper.RunReconciliationAsync();

        Assert.Empty(store.DeletedKeys);
        Assert.Equal(3, store.Objects.Count);
        Assert.Single(ctx.Db.ProgressPhotos);
    }

    [Fact]
    public async Task Reconciliation_deletes_progress_objects_with_no_row_once_a_day_old()
    {
        // An upload whose create never came, and what a failed account-deletion cleanup left
        // (the cascade took the rows): nothing else would ever find either again.
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var deletedAccount = Guid.NewGuid();
        var orphanOfDeletedAccount = ProgressPhotoService.ThumbKey(deletedAccount, Guid.NewGuid());
        var abandonedUpload = ProgressPhotoService.FullKey(ctx.ClientId, Guid.NewGuid());
        store.SeedObject(orphanOfDeletedAccount, 1_000, DateTime.UtcNow.AddDays(-3));
        store.SeedObject(abandonedUpload, 50_000_000, DateTime.UtcNow.AddHours(-25));
        // A key under someone else's prefix with a real photo's id is still not that photo.
        var photo = PhotoRow(ctx, ctx.ClientId, DateTime.UtcNow.AddDays(-10));
        var wrongPrefix = ProgressPhotoService.FullKey(deletedAccount, photo.Id);
        store.SeedObject(wrongPrefix, 1_000, DateTime.UtcNow.AddDays(-10));

        await reaper.RunReconciliationAsync();

        Assert.Empty(store.Objects);
        Assert.Single(ctx.Db.ProgressPhotos);
    }

    [Fact]
    public async Task Reconciliation_deletes_a_recorded_photo_whose_object_was_overwritten_after_its_create()
    {
        // A PUT URL minted before the create stays valid for its ten minutes. An object written
        // after the create measured it is not the object that passed the cap.
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var recordedAt = DateTime.UtcNow.AddHours(-2);
        var photo = PhotoRow(ctx, ctx.ClientId, recordedAt);
        store.SeedObject(ProgressPhotoService.FullKey(ctx.ClientId, photo.Id), 200_000, recordedAt.AddSeconds(-5));
        store.SeedObject(ProgressPhotoService.ThumbKey(ctx.ClientId, photo.Id), 50_000_000, recordedAt.AddMinutes(5));
        var other = PhotoRow(ctx, ctx.ClientId, recordedAt);
        store.SeedObject(ProgressPhotoService.FullKey(ctx.ClientId, other.Id), 200_000, recordedAt.AddSeconds(-5));

        await reaper.RunReconciliationAsync();

        Assert.Equal([ProgressPhotoService.FullKey(ctx.ClientId, other.Id)], store.Objects.Keys.ToList());
        Assert.Equal([other.Id], ctx.Db.ProgressPhotos.Select(p => p.Id).ToList());
    }

    [Fact]
    public async Task Reconciliation_deletes_a_chat_object_longer_than_its_row_declared()
    {
        // The download mint catches this too, but only once someone asks for the attachment.
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var honest = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId, declaredByteLength: 1024,
            committedAt: DateTime.UtcNow, messageId: Guid.NewGuid());
        var padded = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId, declaredByteLength: 1024,
            committedAt: DateTime.UtcNow, messageId: Guid.NewGuid());
        store.SeedObject(honest.ObjectKey, 1024);
        store.SeedObject(padded.ObjectKey, 5_000_000_000);

        await reaper.RunReconciliationAsync();

        Assert.Equal([honest.ObjectKey], store.Objects.Keys.ToList());
    }

    [Fact]
    public async Task Reconciliation_looks_keys_up_in_chunks_so_a_large_bucket_cannot_exceed_the_parameter_limit()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var chunk = ChatAttachmentRepository.KeyLookupChunkSize;
        var keptCount = chunk + 5;
        var kept = Enumerable.Range(0, keptCount)
            .Select(_ => ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId))
            .ToList();
        foreach (var a in kept) store.SeedObject(a.ObjectKey, a.DeclaredByteLength);
        var danglingKeys = Enumerable.Range(0, chunk + 10)
            .Select(_ => $"chat/{ctx.Relationship.Id:N}/{Guid.NewGuid():N}")
            .ToList();
        foreach (var k in danglingKeys) store.SeedObject(k, 1024);

        ctx.Queries.Reset();
        await reaper.RunReconciliationAsync();

        // Every object with a row survived and every one without was deleted,
        // across chunk boundaries, and the lookup really was split.
        Assert.Equal(keptCount, store.Objects.Count);
        Assert.All(kept, a => Assert.Contains(a.ObjectKey, store.Objects.Keys));
        Assert.Equal(danglingKeys.Count, store.DeletedKeys.Count);
        Assert.True(ctx.Queries.Count >= 3, $"expected at least 3 lookups, saw {ctx.Queries.Count}");
    }

    // ── Demo videos share the sweep ─────────────────────────────────────────

    private static TrainerExerciseMedia MediaRow(Guid trainerId, DateTime createdAt, bool confirmed)
    {
        var id = Guid.NewGuid();
        return new TrainerExerciseMedia
        {
            Id = id,
            TrainerId = trainerId,
            ExerciseId = Guid.NewGuid(),
            ObjectKey = $"exercise-media/{trainerId:N}/{id:N}",
            ContentType = "video/mp4",
            ByteLength = 1024,
            DurationMs = 10_000,
            Width = 1280,
            Height = 720,
            CreatedAt = createdAt,
            ConfirmedAt = confirmed ? createdAt : null,
        };
    }

    [Fact]
    public async Task Sweeps_a_demo_upload_nobody_confirmed_and_keeps_confirmed_and_recent_ones()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var abandoned = MediaRow(ctx.TrainerId, DateTime.UtcNow.AddHours(-30), confirmed: false);
        var recent = MediaRow(ctx.TrainerId, DateTime.UtcNow.AddHours(-1), confirmed: false);
        var live = MediaRow(ctx.TrainerId, DateTime.UtcNow.AddDays(-30), confirmed: true);
        ctx.Db.TrainerExerciseMedia.AddRange(abandoned, recent, live);
        ctx.Db.SaveChanges();
        foreach (var row in new[] { abandoned, recent, live }) store.SeedObject(row.ObjectKey, row.ByteLength);

        await reaper.RunOrphanSweepAsync();

        Assert.Equal([abandoned.ObjectKey], store.DeletedKeys);
        Assert.Equal(
            new[] { recent.Id, live.Id }.Order(),
            ctx.Db.TrainerExerciseMedia.Select(m => m.Id).ToList().Order());
    }

    [Fact]
    public async Task Reconciliation_deletes_a_demo_object_with_no_row_and_keeps_one_that_has_a_row()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var known = MediaRow(ctx.TrainerId, DateTime.UtcNow, confirmed: true);
        ctx.Db.TrainerExerciseMedia.Add(known);
        ctx.Db.SaveChanges();
        var dangling = $"exercise-media/{ctx.TrainerId:N}/{Guid.NewGuid():N}";
        store.SeedObject(known.ObjectKey, 1024);
        store.SeedObject(dangling, 1024);

        await reaper.RunReconciliationAsync();

        Assert.Contains(known.ObjectKey, store.Objects.Keys);
        Assert.DoesNotContain(dangling, store.Objects.Keys);
    }

    [Fact]
    public async Task Reconciliation_never_mistakes_one_prefixs_objects_for_the_others()
    {
        using var ctx = new ChatScenario();
        var (reaper, store) = NewReaper(ctx);
        var chat = ctx.AddAttachment(ctx.Relationship.Id, ctx.TrainerId);
        var media = MediaRow(ctx.TrainerId, DateTime.UtcNow, confirmed: true);
        ctx.Db.TrainerExerciseMedia.Add(media);
        ctx.Db.SaveChanges();
        store.SeedObject(chat.ObjectKey, 1024);
        store.SeedObject(media.ObjectKey, 1024);

        await reaper.RunReconciliationAsync();

        Assert.Equal(2, store.Objects.Count);
        Assert.Empty(store.DeletedKeys);
    }
}
