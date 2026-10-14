using FitTracker.Api.Controllers;
using FitTracker.Api.DTOs;
using FitTracker.Api.Filters;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Mvc;
using System.Reflection;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// The trainer's console meal library (docs/trainer-nutrition-targets.md §8): meals a trainer
/// keeps to send to clients, whether or not they track food themselves.
///
/// What these pin is what a green build can't see: that a library meal is never one of the
/// trainer's own diary templates (it would sync to their phone), that a sent copy is the
/// client's own (a later edit or delete of the library meal leaves it alone), and that a
/// retried send lands on the copy that already exists.
/// </summary>
public class TrainerMealTemplateLibraryTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly TrainerMealTemplateService _library;
    private readonly MealTemplateService _templates;
    private readonly User _trainer;
    private readonly User _client;

    public TrainerMealTemplateLibraryTests()
    {
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _client = _fx.AddUser("Marco", "Fenn");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);

        _templates = new MealTemplateService(new MealTemplateRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));
        _library = new TrainerMealTemplateService(
            new TrainerMealTemplateRepository(_fx.Db),
            new ActiveRelationshipStub(_trainer.Id, _client.Id),
            _templates);
    }

    public void Dispose() => _fx.Dispose();

    private static MealTemplateRequestDto Oats(Guid? id = null) => new()
    {
        Id = id,
        Name = "Overnight oats",
        Description = "Prep the night before",
        Category = "Breakfast",
        TotalWeightGrams = 420,
        Items =
        [
            new MealTemplateItemRequestDto
            {
                FoodId = Guid.NewGuid(), FoodName = "Oats", Quantity = 80, Unit = "g",
                Calories = 300, Protein = 11, Carbs = 50, Fat = 6,
                ExtendedNutrientsJson = "{\"fibre\":0.008}",
            },
            new MealTemplateItemRequestDto
            {
                FoodId = Guid.NewGuid(), FoodName = "Skyr", Quantity = 150, Unit = "g",
                Calories = 95, Protein = 17, Carbs = 6, Fat = 0.3,
            },
        ],
    };

    private Task<MealTemplateResponseDto?> SendAsync(Guid id, Guid? copyId = null, Guid? trainer = null) =>
        _library.SendAsync(trainer ?? _trainer.Id, id,
            new SendLibraryMealTemplateRequestDto { ClientId = _client.Id, Id = copyId });

    // ── Whose library it is, and where it isn't ──────────────────────────────

    [Fact]
    public async Task ALibraryMealIsNeverOneOfTheTrainersDiaryTemplates()
    {
        await _library.CreateAsync(_trainer.Id, Oats());

        _fx.Db.ChangeTracker.Clear();
        Assert.Empty(await _templates.GetAllAsync(_trainer.Id));
        Assert.Single(await _library.GetAllAsync(_trainer.Id));
    }

    [Fact]
    public async Task ALibraryBelongsToItsTrainerAlone()
    {
        var other = _fx.AddUser("Priya", "Nair");
        var mine = await _library.CreateAsync(_trainer.Id, Oats());

        Assert.Empty(await _library.GetAllAsync(other.Id));
        Assert.Null(await _library.UpdateAsync(other.Id, mine.Id, Oats()));
        Assert.False(await _library.DeleteAsync(other.Id, mine.Id));
        Assert.Null(await SendAsync(mine.Id, trainer: other.Id));
        Assert.Single(await _library.GetAllAsync(_trainer.Id));
    }

    [Fact]
    public async Task AnIdThatIsSomeoneElsesIsRefused()
    {
        var other = _fx.AddUser("Priya", "Nair");
        var theirs = await _library.CreateAsync(other.Id, Oats(Guid.NewGuid()));

        await Assert.ThrowsAsync<ClientIdConflictException>(
            () => _library.CreateAsync(_trainer.Id, Oats(theirs.Id)));
    }

    [Fact]
    public async Task ARepeatedCreateAppliesToTheMealThatIsThere()
    {
        var id = Guid.NewGuid();
        await _library.CreateAsync(_trainer.Id, Oats(id));
        _fx.Db.ChangeTracker.Clear();

        var again = Oats(id);
        again.Name = "Oats, edited";
        await _library.CreateAsync(_trainer.Id, again);

        _fx.Db.ChangeTracker.Clear();
        var listed = Assert.Single(await _library.GetAllAsync(_trainer.Id));
        Assert.Equal("Oats, edited", listed.Name);
    }

    [Fact]
    public async Task AnUpdateReplacesTheWholeMeal()
    {
        var meal = await _library.CreateAsync(_trainer.Id, Oats());
        _fx.Db.ChangeTracker.Clear();

        var edit = Oats();
        edit.Name = "Oats, no skyr";
        edit.Items = [edit.Items[0]];
        var saved = await _library.UpdateAsync(_trainer.Id, meal.Id, edit);

        Assert.Equal("Oats, no skyr", saved!.Name);
        Assert.Equal("Oats", Assert.Single(saved.Items).FoodName);
        Assert.Equal("{\"fibre\":0.008}", saved.Items[0].ExtendedNutrientsJson);
    }

    // ── Sending ──────────────────────────────────────────────────────────────

    [Fact]
    public async Task ASentMealIsTheClientsOwnCopy()
    {
        var meal = await _library.CreateAsync(_trainer.Id, Oats());

        var copy = await SendAsync(meal.Id, Guid.NewGuid());

        Assert.NotEqual(meal.Id, copy!.Id);
        Assert.True(copy.SentByTrainer);
        Assert.Equal("Overnight oats", copy.Name);
        Assert.Equal(420, copy.TotalWeightGrams);
        Assert.Equal(new[] { "Oats", "Skyr" }, copy.Items.Select(i => i.FoodName).OrderBy(n => n));
        // Copied as the opaque string it is, never parsed.
        Assert.Equal("{\"fibre\":0.008}", copy.Items.Single(i => i.FoodName == "Oats").ExtendedNutrientsJson);

        _fx.Db.ChangeTracker.Clear();
        Assert.Equal(copy.Id, Assert.Single(await _templates.GetAllAsync(_client.Id)).Id);
        // Nothing about the trainer's side changed.
        Assert.Empty(await _templates.GetAllAsync(_trainer.Id));
    }

    [Fact]
    public async Task EditingOrDeletingTheLibraryMealLeavesTheCopyAlone()
    {
        var meal = await _library.CreateAsync(_trainer.Id, Oats());
        var copy = await SendAsync(meal.Id);
        _fx.Db.ChangeTracker.Clear();

        var edit = Oats();
        edit.Name = "Changed";
        await _library.UpdateAsync(_trainer.Id, meal.Id, edit);
        await _library.DeleteAsync(_trainer.Id, meal.Id);

        _fx.Db.ChangeTracker.Clear();
        var theirs = Assert.Single(await _templates.GetAllAsync(_client.Id));
        Assert.Equal(copy!.Id, theirs.Id);
        Assert.Equal("Overnight oats", theirs.Name);
        Assert.Equal(2, theirs.Items.Count);
    }

    [Fact]
    public async Task ARetriedSendLeavesOneCopyAndKeepsTheClientsEdits()
    {
        var meal = await _library.CreateAsync(_trainer.Id, Oats());
        var copyId = Guid.NewGuid();
        var first = await SendAsync(meal.Id, copyId);
        await _templates.UpdateAsync(first!.Id, _client.Id, new MealTemplateRequestDto { Name = "My oats", Category = "Breakfast" });
        _fx.Db.ChangeTracker.Clear();

        var retried = await SendAsync(meal.Id, copyId);

        Assert.Equal(first.Id, retried!.Id);
        Assert.Equal("My oats", retried.Name);
        _fx.Db.ChangeTracker.Clear();
        Assert.Single(await _templates.GetAllAsync(_client.Id));
    }

    [Fact]
    public async Task OnlyTheClientsActiveTrainerCanSend()
    {
        var stranger = _fx.AddUser("Lena", "Brandt");
        var theirs = await _library.CreateAsync(stranger.Id, Oats());

        Assert.Null(await SendAsync(theirs.Id, trainer: stranger.Id));
        _fx.Db.ChangeTracker.Clear();
        Assert.Empty(await _templates.GetAllAsync(_client.Id));
    }

    // ── The licence ──────────────────────────────────────────────────────────

    [Theory]
    [InlineData(nameof(TrainerMealTemplateController.GetAll), false)]
    [InlineData(nameof(TrainerMealTemplateController.Create), true)]
    [InlineData(nameof(TrainerMealTemplateController.Update), true)]
    [InlineData(nameof(TrainerMealTemplateController.Delete), true)]
    [InlineData(nameof(TrainerMealTemplateController.Send), true)]
    public void EveryWriteNeedsALicenceAndTheReadDoesNot(string action, bool filtered)
    {
        var method = typeof(TrainerMealTemplateController).GetMethod(action)!;
        var hasFilter = method.GetCustomAttributes<ServiceFilterAttribute>()
            .Any(f => f.ServiceType == typeof(RequireEntitledLicenceFilter));

        Assert.Equal(filtered, hasFilter);
    }
}
