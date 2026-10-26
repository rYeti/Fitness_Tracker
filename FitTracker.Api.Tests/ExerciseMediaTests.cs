using System.Reflection;
using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Who may do what to a trainer's demonstration videos. Authorization is the whole security
/// model here — the bytes are plaintext in a bucket, protected only by the check made before a
/// URL is minted — so each rule in docs/exercise-demo-videos.md §6 is a named test, and each
/// "may not" is asserted as the one answer that gives nothing away: NotFound.
/// </summary>
public sealed class ExerciseMediaTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly InMemoryChatAttachmentStore _store = new();
    private readonly ExerciseMediaService _service;

    private readonly User _trainerA;
    private readonly User _trainerB;
    private readonly User _clientOfA;
    private readonly User _clientOfB;
    private readonly User _stranger;
    private readonly Exercise _builtIn;
    private readonly Exercise _ownedByA;
    private readonly Exercise _ownedByB;

    public ExerciseMediaTests()
    {
        _trainerA = _fx.AddUser("Dana", "Ruiz");
        _trainerB = _fx.AddUser("Mara", "Vogel");
        _clientOfA = _fx.AddUser("Robert", "Meyer");
        _clientOfB = _fx.AddUser("Jon", "Berg");
        _stranger = _fx.AddUser("Eli", "Stone");
        _fx.AddLicence(_trainerA.Id, LicenceTier.Solo);
        _fx.AddLicence(_trainerB.Id, LicenceTier.Solo);
        _fx.AddRelationship(_trainerA.Id, _clientOfA.Id, TrainerClientStatus.Active);
        _fx.AddRelationship(_trainerB.Id, _clientOfB.Id, TrainerClientStatus.Active);

        _builtIn = AddExercise("Back Squat", userId: null);
        _ownedByA = AddExercise("Cable Iso Row", _trainerA.Id);
        _ownedByB = AddExercise("Landmine Press", _trainerB.Id);

        _service = NewService(_store);
    }

    public void Dispose() => _fx.Dispose();

    private ExerciseMediaService NewService(IChatAttachmentStore store, IConfiguration? configuration = null) => new(
        store,
        new ExerciseMediaRepository(_fx.Db),
        new ExerciseRepository(_fx.Db),
        new TrainerLicenceRepository(_fx.Db),
        new TrainerClientRepository(_fx.Db),
        configuration ?? new ConfigurationBuilder().Build(),
        NullLogger<ExerciseMediaService>.Instance);

    private Exercise AddExercise(string name, Guid? userId, Guid? source = null)
    {
        var exercise = new Exercise
        {
            Id = Guid.NewGuid(),
            Name = name,
            UserId = userId,
            SourceExerciseId = source,
            IsCustom = userId != null,
        };
        _fx.Db.Exercise.Add(exercise);
        _fx.Db.SaveChanges();
        return exercise;
    }

    private static MintExerciseMediaRequestDto Mint(
        Guid exerciseId,
        Guid? id = null,
        long byteLength = 5_000_000,
        string contentType = "video/mp4",
        int durationMs = 12_000,
        int width = 1920,
        int height = 1080,
        string? cues = null) =>
        new(id ?? Guid.NewGuid(), exerciseId, byteLength, contentType, durationMs, width, height, cues);

    /// <summary>Mints, simulates the PUT landing, and confirms — the trainer's whole path.</summary>
    private async Task<ExerciseMediaDto> Attach(User trainer, Exercise exercise, Guid? id = null, string? cues = null)
    {
        var request = Mint(exercise.Id, id, cues: cues);
        var minted = await _service.MintAsync(trainer.Id, request);
        Assert.Equal(ExerciseMediaOutcome.Ok, minted.Outcome);
        _store.SeedObject($"exercise-media/{trainer.Id:N}/{request.Id:N}", request.ByteLength);
        var confirmed = await _service.ConfirmAsync(trainer.Id, request.Id);
        Assert.Equal(ExerciseMediaOutcome.Ok, confirmed.Outcome);
        return confirmed.Value!;
    }

    private async Task<Guid> MintPending(User trainer, Exercise exercise)
    {
        var request = Mint(exercise.Id);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.MintAsync(trainer.Id, request)).Outcome);
        return request.Id;
    }

    // ── Rule 1: only the owning trainer uploads, replaces or deletes ─────────

    [Fact]
    public async Task The_owner_can_mint_confirm_edit_cues_and_delete()
    {
        var media = await Attach(_trainerA, _builtIn, cues: "  Brace, then break at the hips.  ");

        Assert.Equal("Brace, then break at the hips.", media.Cues);
        Assert.Single(await _service.GetMineAsync(_trainerA.Id));

        var edited = await _service.SetCuesAsync(_trainerA.Id, media.Id, "Chest up.");
        Assert.Equal("Chest up.", edited.Value!.Cues);

        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.DeleteAsync(_trainerA.Id, media.Id)).Outcome);
        Assert.Empty(await _service.GetMineAsync(_trainerA.Id));
        Assert.Contains($"exercise-media/{_trainerA.Id:N}/{media.Id:N}", _store.DeletedKeys);
    }

    [Fact]
    public async Task Another_trainer_cannot_confirm_edit_or_delete_a_video_that_is_not_theirs()
    {
        var pending = await MintPending(_trainerA, _builtIn);
        var live = await Attach(_trainerA, _ownedByA);

        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.ConfirmAsync(_trainerB.Id, pending)).Outcome);
        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.SetCuesAsync(_trainerB.Id, live.Id, "hijacked")).Outcome);
        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.DeleteAsync(_trainerB.Id, live.Id)).Outcome);

        // Nothing moved.
        var row = await _fx.Db.TrainerExerciseMedia.AsNoTracking().SingleAsync(m => m.Id == live.Id);
        Assert.Null(row.Cues);
        Assert.NotNull(row.ConfirmedAt);
        Assert.Empty(_store.DeletedKeys);
    }

    [Fact]
    public async Task A_trainer_cannot_take_over_an_id_another_trainer_holds()
    {
        var taken = Guid.NewGuid();
        await _service.MintAsync(_trainerA.Id, Mint(_builtIn.Id, taken));

        var result = await _service.MintAsync(_trainerB.Id, Mint(_builtIn.Id, taken));

        Assert.Equal(ExerciseMediaOutcome.IdInUse, result.Outcome);
        Assert.Equal(_trainerA.Id, (await _fx.Db.TrainerExerciseMedia.SingleAsync(m => m.Id == taken)).TrainerId);
    }

    [Fact]
    public async Task A_user_who_is_not_a_trainer_cannot_mint()
    {
        var result = await _service.MintAsync(_stranger.Id, Mint(_builtIn.Id));

        Assert.Equal(ExerciseMediaOutcome.NotATrainer, result.Outcome);
        Assert.Empty(_fx.Db.TrainerExerciseMedia);
    }

    [Fact]
    public async Task A_trainer_may_attach_only_to_a_built_in_or_their_own_exercise()
    {
        var clientsOwn = AddExercise("My own thing", _clientOfA.Id);

        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.MintAsync(_trainerA.Id, Mint(_builtIn.Id))).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.MintAsync(_trainerA.Id, Mint(_ownedByA.Id))).Outcome);

        // Another trainer's private exercise, a client's, and one that does not exist are all
        // answered the same way: there is nothing here for you.
        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.MintAsync(_trainerA.Id, Mint(_ownedByB.Id))).Outcome);
        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.MintAsync(_trainerA.Id, Mint(clientsOwn.Id))).Outcome);
        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.MintAsync(_trainerA.Id, Mint(Guid.NewGuid()))).Outcome);
    }

    // ── Plan gating, and a lapsed trainer being read-only ────────────────────

    [Fact]
    public async Task A_free_plan_trainer_cannot_attach_a_video()
    {
        var free = _fx.AddUser("Pat", "Free");
        _fx.AddLicence(free.Id, LicenceTier.Free);

        var result = await _service.MintAsync(free.Id, Mint(_builtIn.Id));

        Assert.Equal(ExerciseMediaOutcome.PaidPlanRequired, result.Outcome);
    }

    [Fact]
    public async Task A_lapsed_trainer_is_read_only_deletes_included_and_nothing_is_removed()
    {
        var media = await Attach(_trainerA, _builtIn);
        var licence = await _fx.Db.TrainerLicences.SingleAsync(l => l.TrainerId == _trainerA.Id);
        licence.Status = LicenceStatus.Canceled;
        licence.GraceEndsAt = DateTime.UtcNow.AddDays(-1);
        await _fx.Db.SaveChangesAsync();

        Assert.Equal(ExerciseMediaOutcome.Lapsed, (await _service.MintAsync(_trainerA.Id, Mint(_builtIn.Id))).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Lapsed, (await _service.ConfirmAsync(_trainerA.Id, media.Id)).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Lapsed, (await _service.SetCuesAsync(_trainerA.Id, media.Id, "x")).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Lapsed, (await _service.DeleteAsync(_trainerA.Id, media.Id)).Outcome);

        // Reads stay open: the trainer still sees it, and their client keeps watching it.
        Assert.Single(await _service.GetMineAsync(_trainerA.Id));
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.GetUrlAsync(_trainerA.Id, media.Id)).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.GetUrlAsync(_clientOfA.Id, media.Id)).Outcome);
        Assert.Single(await _service.GetForClientAsync(_clientOfA.Id));
        Assert.Empty(_store.DeletedKeys);
    }

    [Fact]
    public void Every_write_action_carries_the_licence_filter_and_no_read_does()
    {
        var actions = typeof(ExerciseMediaController)
            .GetMethods(BindingFlags.Public | BindingFlags.Instance | BindingFlags.DeclaredOnly);

        var writes = new[] { "Mint", "Confirm", "SetCues", "Delete" };
        foreach (var name in writes)
        {
            var filter = actions.Single(a => a.Name == name).GetCustomAttribute<ServiceFilterAttribute>();
            Assert.NotNull(filter);
            Assert.Equal(typeof(RequireEntitledLicenceFilter), filter!.ServiceType);
        }

        foreach (var name in new[] { "Capabilities", "Mine", "ForMe", "Url" })
            Assert.Null(actions.Single(a => a.Name == name).GetCustomAttribute<ServiceFilterAttribute>());
    }

    // ── Rules 2, 3, 4, 5: who may watch ──────────────────────────────────────

    [Fact]
    public async Task An_active_client_of_the_owner_gets_a_short_lived_url()
    {
        var media = await Attach(_trainerA, _builtIn);

        var result = await _service.GetUrlAsync(_clientOfA.Id, media.Id);

        Assert.Equal(ExerciseMediaOutcome.Ok, result.Outcome);
        Assert.Contains($"exercise-media/{_trainerA.Id:N}/{media.Id:N}", result.Value!.Url.ToString());
        // Rule 4: no URL is permanent. 15 minutes, with a little slack for the test's own clock.
        Assert.InRange(result.Value.ExpiresAt, DateTime.UtcNow, DateTime.UtcNow.AddSeconds(905));
    }

    [Fact]
    public async Task A_live_video_overwritten_past_its_declared_size_after_confirm_is_never_served()
    {
        // The PUT URL outlives the confirm by up to ten minutes; a second PUT through it replaces
        // the object confirm measured. The length is read again before every URL.
        var media = await Attach(_trainerA, _builtIn);
        var key = $"exercise-media/{_trainerA.Id:N}/{media.Id:N}";
        _store.SeedObject(key, media.ByteLength * 10);

        var result = await _service.GetUrlAsync(_clientOfA.Id, media.Id);

        Assert.Equal(ExerciseMediaOutcome.NotFound, result.Outcome);
        Assert.DoesNotContain(key, _store.Objects.Keys);
        Assert.Empty(await _service.GetMineAsync(_trainerA.Id));
    }

    [Fact]
    public async Task Everyone_else_is_told_NotFound_and_it_is_the_same_answer_as_for_an_id_that_does_not_exist()
    {
        var media = await Attach(_trainerA, _builtIn);

        var revoked = _fx.AddUser("Gone", "Client");
        _fx.AddRelationship(_trainerA.Id, revoked.Id, TrainerClientStatus.Revoked);
        var pendingInvite = _fx.AddUser("Waiting", "Invitee");
        _fx.AddRelationship(_trainerA.Id, pendingInvite.Id, TrainerClientStatus.Pending);

        foreach (var caller in new[] { _clientOfB, _trainerB, _stranger, revoked, pendingInvite })
        {
            var forReal = await _service.GetUrlAsync(caller.Id, media.Id);
            var forMissing = await _service.GetUrlAsync(caller.Id, Guid.NewGuid());

            Assert.Equal(ExerciseMediaOutcome.NotFound, forReal.Outcome);
            Assert.Equal(forMissing, forReal);
        }
    }

    [Fact]
    public async Task A_client_can_never_reach_a_video_that_is_not_confirmed_but_its_owner_can()
    {
        var pending = await MintPending(_trainerA, _builtIn);

        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.GetUrlAsync(_clientOfA.Id, pending)).Outcome);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.GetUrlAsync(_trainerA.Id, pending)).Outcome);
    }

    [Fact]
    public async Task Removing_the_relationship_takes_effect_on_the_clients_very_next_request()
    {
        var media = await Attach(_trainerA, _builtIn);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.GetUrlAsync(_clientOfA.Id, media.Id)).Outcome);

        var relationship = await _fx.Db.TrainerClients.SingleAsync(t => t.ClientId == _clientOfA.Id);
        relationship.Status = TrainerClientStatus.Revoked;
        await _fx.Db.SaveChangesAsync();

        Assert.Equal(ExerciseMediaOutcome.NotFound, (await _service.GetUrlAsync(_clientOfA.Id, media.Id)).Outcome);
        Assert.Empty(await _service.GetForClientAsync(_clientOfA.Id));
    }

    [Fact]
    public async Task One_trainers_listing_never_contains_anothers_videos()
    {
        await Attach(_trainerA, _builtIn);

        Assert.Empty(await _service.GetMineAsync(_trainerB.Id));
        Assert.Empty(await _service.GetForClientAsync(_clientOfB.Id));
    }

    [Fact]
    public async Task The_controller_answers_a_forbidden_read_with_404_never_403()
    {
        var media = await Attach(_trainerA, _builtIn);
        var controller = new ExerciseMediaController(_service)
        {
            ControllerContext = ControllerFor(_stranger.Id),
        };

        var result = await controller.Url(media.Id);

        Assert.IsType<NotFoundObjectResult>(result);
    }

    // ── for-me: filed under the client's own exercise ids ────────────────────

    [Fact]
    public async Task For_me_files_a_built_in_under_itself_and_a_trainers_own_exercise_under_the_clients_copy()
    {
        var builtInMedia = await Attach(_trainerA, _builtIn);
        var ownedMedia = await Attach(_trainerA, _ownedByA);
        var copy = AddExercise("Cable Iso Row", _clientOfA.Id, source: _ownedByA.Id);

        var forMe = await _service.GetForClientAsync(_clientOfA.Id);

        Assert.Equal(2, forMe.Count);
        Assert.Equal(builtInMedia.Id, forMe.Single(m => m.ExerciseId == _builtIn.Id).MediaId);
        // The trainer's original id never reaches the client; their copy's does.
        Assert.Equal(ownedMedia.Id, forMe.Single(m => m.ExerciseId == copy.Id).MediaId);
        Assert.DoesNotContain(forMe, m => m.ExerciseId == _ownedByA.Id);
    }

    [Fact]
    public async Task For_me_omits_a_trainers_own_exercise_the_client_has_not_been_given()
    {
        await Attach(_trainerA, _ownedByA);

        Assert.Empty(await _service.GetForClientAsync(_clientOfA.Id));
    }

    [Fact]
    public async Task A_copy_of_another_trainers_exercise_does_not_match_this_trainers_video()
    {
        await Attach(_trainerA, _ownedByA);
        // This client holds a copy of B's exercise, not A's.
        AddExercise("Landmine Press", _clientOfA.Id, source: _ownedByB.Id);

        Assert.Empty(await _service.GetForClientAsync(_clientOfA.Id));
    }

    [Fact]
    public async Task Another_clients_copy_is_never_returned_to_this_client()
    {
        var otherClient = _fx.AddUser("Second", "Client");
        _fx.AddRelationship(_trainerA.Id, otherClient.Id, TrainerClientStatus.Active);
        await Attach(_trainerA, _ownedByA);
        AddExercise("Cable Iso Row", otherClient.Id, source: _ownedByA.Id);

        Assert.Empty(await _service.GetForClientAsync(_clientOfA.Id));
    }

    [Fact]
    public async Task Switching_trainer_swaps_which_videos_a_client_sees()
    {
        await Attach(_trainerA, _builtIn);
        var bMedia = await Attach(_trainerB, _builtIn);

        var old = await _fx.Db.TrainerClients.SingleAsync(t => t.ClientId == _clientOfA.Id);
        old.Status = TrainerClientStatus.Revoked;
        _fx.AddRelationship(_trainerB.Id, _clientOfA.Id, TrainerClientStatus.Active);
        await _fx.Db.SaveChangesAsync();

        var forMe = await _service.GetForClientAsync(_clientOfA.Id);

        Assert.Equal(bMedia.Id, Assert.Single(forMe).MediaId);
    }

    // ── Mint: what the upload is bound to ────────────────────────────────────

    [Fact]
    public async Task Mint_binds_the_content_type_and_derives_the_key_on_the_server()
    {
        var request = Mint(_builtIn.Id, contentType: "video/quicktime");

        var result = await _service.MintAsync(_trainerA.Id, request);

        var key = $"exercise-media/{_trainerA.Id:N}/{request.Id:N}";
        Assert.Equal("video/quicktime", result.Value!.ContentType);
        Assert.Equal("video/quicktime", _store.UploadContentTypes[key]);
        Assert.Equal(key, (await _fx.Db.TrainerExerciseMedia.SingleAsync()).ObjectKey);
        Assert.InRange(result.Value.ExpiresAt, DateTime.UtcNow, DateTime.UtcNow.AddSeconds(605));
    }

    [Fact]
    public async Task Minting_again_with_the_same_id_is_idempotent_until_it_is_confirmed()
    {
        var request = Mint(_builtIn.Id);
        await _service.MintAsync(_trainerA.Id, request);

        var again = await _service.MintAsync(_trainerA.Id, request with { DurationMs = 9_000 });

        Assert.Equal(ExerciseMediaOutcome.Ok, again.Outcome);
        Assert.Equal(1, await _fx.Db.TrainerExerciseMedia.CountAsync());
        Assert.Equal(9_000, (await _fx.Db.TrainerExerciseMedia.SingleAsync()).DurationMs);

        _store.SeedObject($"exercise-media/{_trainerA.Id:N}/{request.Id:N}", request.ByteLength);
        await _service.ConfirmAsync(_trainerA.Id, request.Id);

        // The live video's bytes are never overwritten in place.
        Assert.Equal(ExerciseMediaOutcome.AlreadyConfirmed, (await _service.MintAsync(_trainerA.Id, request)).Outcome);
    }

    [Theory]
    [InlineData("video/webm", 5_000_000, 12_000, 1920, 1080, ExerciseMediaOutcome.UnsupportedType)]
    [InlineData("video/mp4", 40L * 1024 * 1024 + 1, 12_000, 1920, 1080, ExerciseMediaOutcome.TooLarge)]
    [InlineData("video/mp4", 0, 12_000, 1920, 1080, ExerciseMediaOutcome.TooLarge)]
    [InlineData("video/mp4", 5_000_000, 30_501, 1920, 1080, ExerciseMediaOutcome.TooLong)]
    [InlineData("video/mp4", 5_000_000, 0, 1920, 1080, ExerciseMediaOutcome.TooLong)]
    [InlineData("video/mp4", 5_000_000, 12_000, 0, 1080, ExerciseMediaOutcome.InvalidRequest)]
    public async Task A_file_outside_the_limits_is_refused_before_anything_is_written(
        string contentType, long bytes, int durationMs, int width, int height, ExerciseMediaOutcome expected)
    {
        var result = await _service.MintAsync(
            _trainerA.Id, Mint(_builtIn.Id, byteLength: bytes, contentType: contentType, durationMs: durationMs, width: width, height: height));

        Assert.Equal(expected, result.Outcome);
        Assert.Empty(_fx.Db.TrainerExerciseMedia);
    }

    [Fact]
    public async Task The_limits_are_the_boundary_not_beyond_it()
    {
        var atTheLimit = await _service.MintAsync(
            _trainerA.Id, Mint(_builtIn.Id, byteLength: 40L * 1024 * 1024, durationMs: 30_500, cues: new string('x', 500)));

        Assert.Equal(ExerciseMediaOutcome.Ok, atTheLimit.Outcome);
        Assert.Equal(ExerciseMediaOutcome.InvalidCues,
            (await _service.MintAsync(_trainerA.Id, Mint(_ownedByA.Id, cues: new string('x', 501)))).Outcome);
    }

    [Fact]
    public async Task Cues_are_counted_in_characters_as_the_column_counts_them()
    {
        // An emoji is two UTF-16 units but one character: 500 of them fit varchar(500)
        // and the editor's field, so they must not be refused for being "1000 long".
        var emoji = string.Concat(Enumerable.Repeat("\U0001F3CB", 500));
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.MintAsync(_trainerA.Id, Mint(_builtIn.Id, cues: emoji))).Outcome);
        Assert.Equal(ExerciseMediaOutcome.InvalidCues,
            (await _service.MintAsync(_trainerA.Id, Mint(_ownedByA.Id, cues: emoji + "\U0001F3CB"))).Outcome);
    }

    [Fact]
    public async Task A_disabled_store_refuses_before_touching_anything()
    {
        var disabled = new InMemoryChatAttachmentStore { IsConfigured = false };
        var service = NewService(disabled);

        Assert.Equal(ExerciseMediaOutcome.Disabled, (await service.MintAsync(_trainerA.Id, Mint(_builtIn.Id))).Outcome);
        Assert.False(service.GetCapabilities().Enabled);
    }

    // ── Confirm: the bytes are checked before they become the video ──────────

    [Fact]
    public async Task Confirming_replaces_the_live_video_and_deletes_the_old_blob()
    {
        var first = await Attach(_trainerA, _builtIn);
        var second = await Attach(_trainerA, _builtIn);

        var rows = await _fx.Db.TrainerExerciseMedia.AsNoTracking().ToListAsync();
        Assert.Equal(second.Id, Assert.Single(rows).Id);
        Assert.Contains($"exercise-media/{_trainerA.Id:N}/{first.Id:N}", _store.DeletedKeys);
        Assert.DoesNotContain($"exercise-media/{_trainerA.Id:N}/{second.Id:N}", _store.DeletedKeys);
    }

    [Fact]
    public async Task A_replacement_that_never_finishes_leaves_the_live_video_alone()
    {
        var live = await Attach(_trainerA, _builtIn);
        var replacement = await MintPending(_trainerA, _builtIn);

        // The upload never lands, so confirming is refused and the live video is untouched.
        Assert.Equal(ExerciseMediaOutcome.UploadMissing, (await _service.ConfirmAsync(_trainerA.Id, replacement)).Outcome);

        Assert.Equal(live.Id, Assert.Single(await _service.GetMineAsync(_trainerA.Id)).Id);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.GetUrlAsync(_clientOfA.Id, live.Id)).Outcome);
    }

    [Fact]
    public async Task Confirm_is_refused_for_a_missing_or_short_object_and_is_retryable()
    {
        var request = Mint(_builtIn.Id, byteLength: 1_000_000);
        await _service.MintAsync(_trainerA.Id, request);
        var key = $"exercise-media/{_trainerA.Id:N}/{request.Id:N}";

        Assert.Equal(ExerciseMediaOutcome.UploadMissing, (await _service.ConfirmAsync(_trainerA.Id, request.Id)).Outcome);

        _store.SeedObject(key, 400_000);
        Assert.Equal(ExerciseMediaOutcome.UploadMissing, (await _service.ConfirmAsync(_trainerA.Id, request.Id)).Outcome);

        _store.SeedObject(key, 1_000_000);
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.ConfirmAsync(_trainerA.Id, request.Id)).Outcome);

        // A confirm whose answer was lost is retried, and must not fail for having worked.
        Assert.Equal(ExerciseMediaOutcome.Ok, (await _service.ConfirmAsync(_trainerA.Id, request.Id)).Outcome);
    }

    [Fact]
    public async Task An_object_larger_than_declared_is_deleted_and_never_becomes_the_video()
    {
        var request = Mint(_builtIn.Id, byteLength: 1_000_000);
        await _service.MintAsync(_trainerA.Id, request);
        var key = $"exercise-media/{_trainerA.Id:N}/{request.Id:N}";
        _store.SeedObject(key, 90_000_000);

        var result = await _service.ConfirmAsync(_trainerA.Id, request.Id);

        Assert.Equal(ExerciseMediaOutcome.UploadRejected, result.Outcome);
        Assert.Contains(key, _store.DeletedKeys);
        Assert.Empty(_fx.Db.TrainerExerciseMedia);
    }

    // ── Lifecycle ────────────────────────────────────────────────────────────

    [Fact]
    public async Task Deleting_an_exercise_removes_its_videos_and_blobs()
    {
        var media = await Attach(_trainerA, _ownedByA);
        var other = await Attach(_trainerA, _builtIn);

        await _service.DeleteForExerciseAsync(_trainerA.Id, _ownedByA.Id);

        Assert.Equal(other.Id, Assert.Single(await _service.GetMineAsync(_trainerA.Id)).Id);
        Assert.Contains($"exercise-media/{_trainerA.Id:N}/{media.Id:N}", _store.DeletedKeys);
    }

    [Fact]
    public async Task Another_users_exercise_delete_cannot_remove_a_trainers_video()
    {
        await Attach(_trainerA, _builtIn);

        // A user deleting their own exercise passes their own id, never the trainer's.
        await _service.DeleteForExerciseAsync(_stranger.Id, _builtIn.Id);

        Assert.Single(await _service.GetMineAsync(_trainerA.Id));
    }

    [Fact]
    public async Task Deleting_the_trainers_account_removes_the_rows_and_the_blobs()
    {
        var media = await Attach(_trainerA, _builtIn);
        var bMedia = await Attach(_trainerB, _builtIn);
        _trainerA.PasswordHash = BCrypt.Net.BCrypt.HashPassword("correct-horse");
        await _fx.Db.SaveChangesAsync();
        var auth = new AuthService(
            new UserRepository(_fx.Db), new ConfigurationBuilder().Build(), _fx.Db, new NoopEmail(),
            new TrainerLicenceRepository(_fx.Db), _store, NullLogger<AuthService>.Instance, new NoProgressPhotos(), new NoSubscriptions());

        Assert.True(await auth.DeleteAccountAsync(_trainerA.Id, "correct-horse"));

        Assert.Equal(bMedia.Id, Assert.Single(await _fx.Db.TrainerExerciseMedia.ToListAsync()).Id);
        Assert.Contains($"exercise-media/{_trainerA.Id:N}/{media.Id:N}", _store.DeletedKeys);
        Assert.DoesNotContain($"exercise-media/{_trainerB.Id:N}/{bMedia.Id:N}", _store.DeletedKeys);
    }

    private sealed class NoopEmail : IEmailService
    {
        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;
    }

    private static Microsoft.AspNetCore.Mvc.ControllerContext ControllerFor(Guid userId) => new()
    {
        HttpContext = new Microsoft.AspNetCore.Http.DefaultHttpContext
        {
            User = new System.Security.Claims.ClaimsPrincipal(new System.Security.Claims.ClaimsIdentity(
                [new System.Security.Claims.Claim(System.Security.Claims.ClaimTypes.NameIdentifier, userId.ToString())],
                authenticationType: "Test")),
        },
    };
}
