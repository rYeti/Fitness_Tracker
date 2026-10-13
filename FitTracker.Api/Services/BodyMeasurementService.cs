using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="IBodyMeasurementService"/>.</summary>
public class BodyMeasurementService(IBodyMeasurementRepository repository, ISyncTombstoneRepository tombstones)
    : IBodyMeasurementService
{
    private readonly IBodyMeasurementRepository _repository = repository;
    private readonly ISyncTombstoneRepository _tombstones = tombstones;

    /// <inheritdoc/>
    public async Task<BodyMeasurementResponseDto> LogAsync(BodyMeasurementRequestDto request, Guid userId)
    {
        var result = await ClientIds.CreateOrResolveAsync(
            request.Id,
            userId,
            _repository.GetOwnerAsync,
            id => _tombstones.WasDeletedAsync(userId, id),
            id => UpdateAsync(id, userId, request),
            async id => ToDto(await _repository.CreateAsync(id, userId, request)));
        return result!;
    }

    /// <inheritdoc/>
    public async Task<List<BodyMeasurementResponseDto>> GetAsync(Guid userId, DateTime? changedSince = null) =>
        Guid.Empty == userId ? [] : [.. (await _repository.GetAsync(userId, changedSince)).Select(ToDto)];

    /// <inheritdoc/>
    public async Task<List<BodyMeasurementResponseDto>> GetSinceAsync(Guid userId, DateTime from) =>
        Guid.Empty == userId ? [] : [.. (await _repository.GetSinceAsync(userId, from)).Select(ToDto)];

    /// <inheritdoc/>
    public async Task<BodyMeasurementResponseDto?> UpdateAsync(Guid id, Guid userId, BodyMeasurementRequestDto request)
    {
        if (Guid.Empty == id || Guid.Empty == userId) return null;
        var entry = await _repository.UpdateAsync(id, userId, request);
        return entry == null ? null : ToDto(entry);
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteAsync(Guid id, Guid userId) =>
        Guid.Empty != id && Guid.Empty != userId && await _repository.DeleteAsync(id, userId);

    private static BodyMeasurementResponseDto ToDto(BodyMeasurement m) => new()
    {
        Id = m.Id,
        Date = m.Date,
        WaistCm = m.WaistCm,
        HipsCm = m.HipsCm,
        ChestCm = m.ChestCm,
        UpperArmCm = m.UpperArmCm,
        ThighCm = m.ThighCm,
        BodyFatPercent = m.BodyFatPercent,
        Note = m.Note,
    };
}
