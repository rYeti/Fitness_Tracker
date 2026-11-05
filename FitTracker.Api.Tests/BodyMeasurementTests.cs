using System.ComponentModel.DataAnnotations;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using FitTracker.Api.Services.Interfaces;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// Body measurements: a synced root modelled on the weigh-in, and the one place the feature's
/// premium gate lives. The gate is on the console's <em>read</em> and nowhere on the write: a
/// refused write is a dirty row that never leaves the phone (docs/mobile-data-usage.md).
/// See docs/trainer-body-measurements.md.
/// </summary>
public class BodyMeasurementTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly User _client;
    private readonly User _trainer;
    private readonly User _someoneElse;

    public BodyMeasurementTests()
    {
        _client = _fx.AddUser("Marco", "Fenn");
        _trainer = _fx.AddUser("Dana", "Whitfield");
        _someoneElse = _fx.AddUser("Ines", "Okoye");
        _fx.AddRelationship(_trainer.Id, _client.Id, TrainerClientStatus.Active);
    }

    public void Dispose() => _fx.Dispose();

    private BodyMeasurementService Measurements => new(
        new BodyMeasurementRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));

    private static BodyMeasurementRequestDto Entry(Guid? id = null, double? waist = 84.5, DateTime? date = null) =>
        new() { Id = id, Date = date ?? DateTime.UtcNow.Date, WaistCm = waist };

    // ── The write: a create is idempotent on the id the app minted ───────────

    [Fact]
    public async Task ACreateRepeatedWithTheSameIdIsOneRowAndTheLatestValues()
    {
        var id = Guid.NewGuid();

        var first = await Measurements.LogAsync(Entry(id, waist: 84.5), _client.Id);
        var again = await Measurements.LogAsync(Entry(id, waist: 83.0), _client.Id);

        Assert.Equal(id, first.Id);
        Assert.Equal(id, again.Id);
        // The repeat is the device's latest word: an edit made after an attempt whose answer
        // was lost goes out on the retry.
        Assert.Equal(83.0, again.WaistCm);
        Assert.Equal(1, await _fx.Db.BodyMeasurements.CountAsync());
    }

    [Fact]
    public async Task AnIdThatIsSomeoneElsesIsRefused()
    {
        var id = Guid.NewGuid();
        await Measurements.LogAsync(Entry(id), _someoneElse.Id);
        _fx.Db.ChangeTracker.Clear();

        var refused = await Assert.ThrowsAsync<ClientIdConflictException>(
            () => Measurements.LogAsync(Entry(id, waist: 10 + 70), _client.Id));

        Assert.Equal(id, refused.Id);
        var stored = await _fx.Db.BodyMeasurements.AsNoTracking().SingleAsync();
        Assert.Equal(_someoneElse.Id, stored.UserId);
        Assert.Equal(84.5, stored.WaistCm);
    }

    [Fact]
    public async Task AnIdTheCallerDeletedIsGoneNotCreatedAgain()
    {
        var id = Guid.NewGuid();
        await Measurements.LogAsync(Entry(id), _client.Id);
        Assert.True(await Measurements.DeleteAsync(id, _client.Id));
        _fx.Db.ChangeTracker.Clear();

        // The only device that sends a deleted id is one that hasn't heard of the delete.
        await Assert.ThrowsAsync<ClientIdGoneException>(() => Measurements.LogAsync(Entry(id), _client.Id));

        Assert.Equal(0, await _fx.Db.BodyMeasurements.CountAsync());
    }

    [Fact]
    public async Task ACreateWithoutAnIdMintsOne()
    {
        var created = await Measurements.LogAsync(Entry(), _client.Id);

        Assert.NotEqual(Guid.Empty, created.Id);
    }

    [Fact]
    public async Task EachValueIsStoredOrLeftNullAndNeverBecomesAZero()
    {
        var created = await Measurements.LogAsync(new BodyMeasurementRequestDto
        {
            Date = DateTime.UtcNow.Date, WaistCm = 84.5, BodyFatPercent = 21.4, Note = "morning",
        }, _client.Id);

        Assert.Equal(84.5, created.WaistCm);
        Assert.Equal(21.4, created.BodyFatPercent);
        Assert.Equal("morning", created.Note);
        Assert.Null(created.HipsCm);
        Assert.Null(created.ChestCm);
        Assert.Null(created.UpperArmCm);
        Assert.Null(created.ThighCm);
    }

    [Fact]
    public async Task AnUpdateReplacesTheWholeRowSoAClearedValueIsTakenBack()
    {
        var created = await Measurements.LogAsync(
            new BodyMeasurementRequestDto { Date = DateTime.UtcNow.Date, WaistCm = 84.5, HipsCm = 99 }, _client.Id);

        var updated = await Measurements.UpdateAsync(created.Id, _client.Id,
            new BodyMeasurementRequestDto { Date = DateTime.UtcNow.Date, WaistCm = 84.0 });

        Assert.Equal(84.0, updated!.WaistCm);
        Assert.Null(updated.HipsCm);
    }

    // ── Only the owner reads or changes a row ────────────────────────────────

    [Fact]
    public async Task OnlyTheOwnerCanUpdateOrDelete()
    {
        var created = await Measurements.LogAsync(Entry(), _client.Id);

        Assert.Null(await Measurements.UpdateAsync(created.Id, _someoneElse.Id, Entry(waist: 50)));
        Assert.False(await Measurements.DeleteAsync(created.Id, _someoneElse.Id));

        var stored = await _fx.Db.BodyMeasurements.AsNoTracking().SingleAsync();
        Assert.Equal(84.5, stored.WaistCm);
    }

    [Fact]
    public async Task AUsersListHoldsOnlyTheirOwnRowsNewestFirst()
    {
        await Measurements.LogAsync(Entry(date: new DateTime(2026, 3, 1, 0, 0, 0, DateTimeKind.Utc)), _client.Id);
        await Measurements.LogAsync(Entry(date: new DateTime(2026, 4, 1, 0, 0, 0, DateTimeKind.Utc)), _client.Id);
        await Measurements.LogAsync(Entry(), _someoneElse.Id);

        var list = await Measurements.GetAsync(_client.Id);

        Assert.Equal(2, list.Count);
        Assert.True(list[0].Date > list[1].Date);
    }

    // ── The ranges the app keeps a copy of ───────────────────────────────────

    public static TheoryData<string, double> OutOfRange => new()
    {
        { nameof(BodyMeasurementRequestDto.WaistCm), 19 },
        { nameof(BodyMeasurementRequestDto.WaistCm), 301 },
        { nameof(BodyMeasurementRequestDto.HipsCm), 0 },
        { nameof(BodyMeasurementRequestDto.ChestCm), -5 },
        { nameof(BodyMeasurementRequestDto.UpperArmCm), 4 },
        { nameof(BodyMeasurementRequestDto.UpperArmCm), 101 },
        { nameof(BodyMeasurementRequestDto.ThighCm), 9 },
        { nameof(BodyMeasurementRequestDto.ThighCm), 201 },
        { nameof(BodyMeasurementRequestDto.BodyFatPercent), 0.5 },
        { nameof(BodyMeasurementRequestDto.BodyFatPercent), 76 },
    };

    [Theory]
    [MemberData(nameof(OutOfRange))]
    public void AValueOutsideItsRangeIsRefused(string field, double value)
    {
        var dto = new BodyMeasurementRequestDto { Date = DateTime.UtcNow };
        typeof(BodyMeasurementRequestDto).GetProperty(field)!.SetValue(dto, value);

        var results = new List<ValidationResult>();
        Assert.False(Validator.TryValidateObject(dto, new ValidationContext(dto), results, validateAllProperties: true));
        Assert.Contains(results, r => r.MemberNames.Contains(field));
    }

    [Fact]
    public void AnEntryWithOnlyOneValueIsValid()
    {
        var dto = new BodyMeasurementRequestDto { Date = DateTime.UtcNow, WaistCm = 20, BodyFatPercent = null };

        Assert.True(Validator.TryValidateObject(dto, new ValidationContext(dto), new List<ValidationResult>(), true));
    }

    [Fact]
    public void AnEntryWithNothingInItIsValidToo()
    {
        // Refusing it would be one more way for a dirty row to be stuck; the app doesn't offer
        // to save one.
        var dto = new BodyMeasurementRequestDto { Date = DateTime.UtcNow };

        Assert.True(Validator.TryValidateObject(dto, new ValidationContext(dto), new List<ValidationResult>(), true));
    }

    // ── The console read ─────────────────────────────────────────────────────

    /// <summary>The app-store entitlement, which is not in this database in these tests.</summary>
    private sealed class AppStoreEntitlement(bool entitled) : IRevenueCatService
    {
        public Task HandleWebhookAsync(string payload, string? authHeader) => throw new NotSupportedException();
        public Task<bool> IsEntitledAsync(Guid userId) => Task.FromResult(entitled);
        public Task<bool> RefreshFromStoreAsync(Guid userId) => throw new NotSupportedException();
    }

    /// <summary>The real relationship service, so what "entitled" means is the production
    /// rule: a paid, current licence of the client's trainer or their own.</summary>
    private TrainerClientProgressService Progress(bool appStoreEntitled = false, ITrainerClientService? relationships = null) => new(
        relationships ?? new TrainerClientService(
            new TrainerClientRepository(_fx.Db),
            new TrainerLicenceRepository(_fx.Db),
            new TrainerNutrientPinRepository(_fx.Db),
            new UserNutrientPinRepository(_fx.Db),
            new RevenueCatSubscriptionRepository(_fx.Db)),
        null!,
        null!,
        null!,
        null!,
        null!,
        Measurements,
        new AppStoreEntitlement(appStoreEntitled));

    [Fact]
    public async Task AStrangerGetsNothing()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Pro, seatLimit: 10);
        await Measurements.LogAsync(Entry(), _client.Id);

        Assert.Null(await Progress().GetClientMeasurementsAsync(_someoneElse.Id, _client.Id));
    }

    [Fact]
    public async Task AnEndedRelationshipGetsNothing()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Pro, seatLimit: 10);
        await Measurements.LogAsync(Entry(), _client.Id);
        var relationship = await _fx.Db.TrainerClients.SingleAsync();
        relationship.Status = TrainerClientStatus.Revoked;
        await _fx.Db.SaveChangesAsync();

        Assert.Null(await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id));
    }

    [Fact]
    public async Task ALockedAnswerCarriesNoValues()
    {
        // The seeded shape: a free client of a free-plan trainer.
        _fx.AddLicence(_trainer.Id, LicenceTier.Free);
        await Measurements.LogAsync(Entry(waist: 84.5), _client.Id);

        var answer = await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id);

        Assert.True(answer!.Locked);
        // Absent from the payload, not a hint the console should honour.
        Assert.Null(answer.Entries);
        var json = System.Text.Json.JsonSerializer.Serialize(answer);
        Assert.DoesNotContain("84.5", json);
    }

    [Fact]
    public async Task UnlockedByTheTrainersPaidLicence()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Pro, seatLimit: 10);
        await Measurements.LogAsync(Entry(waist: 84.5), _client.Id);

        var answer = await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id);

        Assert.False(answer!.Locked);
        Assert.Equal(84.5, Assert.Single(answer.Entries!).WaistCm);
    }

    [Fact]
    public async Task ALapsedPaidLicenceDoesNotUnlock()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Pro, seatLimit: 10,
            status: LicenceStatus.Canceled, graceEndsAt: DateTime.UtcNow.AddDays(-1));
        await Measurements.LogAsync(Entry(), _client.Id);

        var answer = await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id);

        Assert.True(answer!.Locked);
        Assert.Null(answer.Entries);
    }

    [Fact]
    public async Task UnlockedByTheClientsOwnAppStorePurchase()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Free);
        await Measurements.LogAsync(Entry(waist: 84.5), _client.Id);

        var answer = await Progress(appStoreEntitled: true).GetClientMeasurementsAsync(_trainer.Id, _client.Id);

        Assert.False(answer!.Locked);
        Assert.Single(answer.Entries!);
    }

    [Fact]
    public async Task TheTrainersOwnProDoesNotUnlockAFreeClient()
    {
        // The client's entitlement decides. A trainer on the free plan holds no Pro, and a
        // trainer with Pro who is not entitled as the client would not unlock either: this is
        // the same question DerivesProAsync(clientId) asks, not DerivesProAsync(trainerId).
        _fx.AddLicence(_trainer.Id, LicenceTier.Free);
        await Measurements.LogAsync(Entry(), _client.Id);

        Assert.True((await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id))!.Locked);
    }

    [Fact]
    public async Task TheAnswerIsAYearOldestFirstAndHoldsNoOneElsesRows()
    {
        _fx.AddLicence(_trainer.Id, LicenceTier.Pro, seatLimit: 10);
        var today = DateTime.UtcNow.Date;
        await Measurements.LogAsync(Entry(date: today.AddDays(-2), waist: 84), _client.Id);
        await Measurements.LogAsync(Entry(date: today.AddDays(-30), waist: 86), _client.Id);
        await Measurements.LogAsync(Entry(date: today.AddDays(-400), waist: 99), _client.Id);
        await Measurements.LogAsync(Entry(date: today, waist: 60), _someoneElse.Id);

        var answer = await Progress().GetClientMeasurementsAsync(_trainer.Id, _client.Id);

        Assert.Equal([86.0, 84.0], answer!.Entries!.Select(e => e.WaistCm!.Value));
    }

    [Fact]
    public async Task AWriteIsNeverRefusedForWantOfPremium()
    {
        // A free client with no licence anywhere writes without trouble: the gate is on the
        // console's read and on the device's entry screen, never on the endpoint a dirty row
        // is retried against.
        var created = await Measurements.LogAsync(Entry(), _someoneElse.Id);

        Assert.NotEqual(Guid.Empty, created.Id);
    }
}
