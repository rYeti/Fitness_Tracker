using FitTracker.Api.Models;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The schema rules <see cref="TrainerExerciseMedia"/> relies on, pinned before any code leans
/// on them. The unique index is the only thing that makes "one live video per trainer and
/// exercise" true when two requests race, so it is tested as a database rule, not assumed.
/// </summary>
public sealed class TrainerExerciseMediaModelTests : IDisposable
{
    private readonly DbFixture _fx = new();

    public void Dispose() => _fx.Dispose();

    private TrainerExerciseMedia Row(Guid trainerId, Guid exerciseId, bool confirmed)
    {
        var id = Guid.NewGuid();
        return new TrainerExerciseMedia
        {
            Id = id,
            TrainerId = trainerId,
            ExerciseId = exerciseId,
            ObjectKey = $"exercise-media/{trainerId:N}/{id:N}",
            ContentType = "video/mp4",
            ByteLength = 1024,
            DurationMs = 12_000,
            Width = 1920,
            Height = 1080,
            ConfirmedAt = confirmed ? DateTime.UtcNow : null,
        };
    }

    [Fact]
    public async Task One_trainer_cannot_have_two_confirmed_videos_for_one_exercise()
    {
        var trainer = _fx.AddUser();
        var exercise = Guid.NewGuid();
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, exercise, confirmed: true));
        await _fx.Db.SaveChangesAsync();

        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, exercise, confirmed: true));

        await Assert.ThrowsAsync<DbUpdateException>(() => _fx.Db.SaveChangesAsync());
    }

    [Fact]
    public async Task A_replacement_can_wait_unconfirmed_beside_the_live_video()
    {
        var trainer = _fx.AddUser();
        var exercise = Guid.NewGuid();
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, exercise, confirmed: true));
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, exercise, confirmed: false));
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, exercise, confirmed: false));

        await _fx.Db.SaveChangesAsync();

        Assert.Equal(3, await _fx.Db.TrainerExerciseMedia.CountAsync());
    }

    [Fact]
    public async Task Two_trainers_can_each_have_a_video_for_the_same_built_in_exercise()
    {
        var builtIn = Guid.NewGuid();
        _fx.Db.TrainerExerciseMedia.Add(Row(_fx.AddUser("Dana", "Ruiz").Id, builtIn, confirmed: true));
        _fx.Db.TrainerExerciseMedia.Add(Row(_fx.AddUser("Mara", "Vogel").Id, builtIn, confirmed: true));

        await _fx.Db.SaveChangesAsync();

        Assert.Equal(2, await _fx.Db.TrainerExerciseMedia.CountAsync());
    }

    [Fact]
    public async Task An_object_key_is_held_by_at_most_one_row()
    {
        var trainer = _fx.AddUser();
        var first = Row(trainer.Id, Guid.NewGuid(), confirmed: false);
        var second = Row(trainer.Id, Guid.NewGuid(), confirmed: false);
        second.ObjectKey = first.ObjectKey;
        _fx.Db.TrainerExerciseMedia.AddRange(first, second);

        await Assert.ThrowsAsync<DbUpdateException>(() => _fx.Db.SaveChangesAsync());
    }

    [Fact]
    public async Task Deleting_the_trainer_deletes_their_rows()
    {
        var trainer = _fx.AddUser();
        var other = _fx.AddUser("Mara", "Vogel");
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, Guid.NewGuid(), confirmed: true));
        _fx.Db.TrainerExerciseMedia.Add(Row(other.Id, Guid.NewGuid(), confirmed: true));
        await _fx.Db.SaveChangesAsync();

        _fx.Db.Users.Remove(trainer);
        await _fx.Db.SaveChangesAsync();

        var left = await _fx.Db.TrainerExerciseMedia.ToListAsync();
        Assert.Equal(other.Id, Assert.Single(left).TrainerId);
    }

    [Fact]
    public async Task The_exercise_id_is_not_a_foreign_key()
    {
        // A built-in exercise can be seeded outside EF, so the column must accept an id this
        // database has no Exercise row for.
        var trainer = _fx.AddUser();
        _fx.Db.TrainerExerciseMedia.Add(Row(trainer.Id, Guid.NewGuid(), confirmed: true));

        await _fx.Db.SaveChangesAsync();

        Assert.Equal(1, await _fx.Db.TrainerExerciseMedia.CountAsync());
    }

    [Fact]
    public void Cues_are_limited_to_500_characters_by_the_model_not_only_the_form()
    {
        var property = _fx.Db.Model
            .FindEntityType(typeof(TrainerExerciseMedia))!
            .FindProperty(nameof(TrainerExerciseMedia.Cues))!;

        Assert.Equal(500, property.GetMaxLength());
    }
}
