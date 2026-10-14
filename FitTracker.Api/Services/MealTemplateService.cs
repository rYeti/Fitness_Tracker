using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="IMealTemplateService"/>.</summary>
public class MealTemplateService(IMealTemplateRepository repository, ISyncTombstoneRepository tombstones) : IMealTemplateService
{
    /// <inheritdoc/>
    public async Task<List<MealTemplateResponseDto>> GetAllAsync(Guid userId, DateTime? changedSince = null)
    {
        var templates = await repository.GetAllAsync(userId, changedSince);
        return templates.Select(ToDto).ToList();
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> GetByIdAsync(Guid id, Guid userId)
    {
        var template = await repository.GetByIdAsync(id, userId);
        return template is null ? null : ToDto(template);
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto> CreateAsync(MealTemplateRequestDto dto, Guid userId)
    {
        var result = await ClientIds.CreateOrResolveAsync(
            dto.Id,
            userId,
            repository.GetOwnerAsync,
            id => tombstones.WasDeletedAsync(userId, id),
            id => UpdateAsync(id, userId, dto),
            async id => ToDto(await repository.CreateAsync(new MealTemplate
            {
                Id = id,
                UserId = userId,
                Name = dto.Name,
                Description = dto.Description,
                Category = dto.Category,
                TotalWeightGrams = dto.TotalWeightGrams,
                Items = dto.Items.Select(i => ToItemModel(i)).ToList(),
            })));
        return result!;
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> UpdateAsync(Guid id, Guid userId, MealTemplateRequestDto dto)
    {
        var incoming = new MealTemplate
        {
            Name = dto.Name,
            Description = dto.Description,
            Category = dto.Category,
            TotalWeightGrams = dto.TotalWeightGrams,
            Items = dto.Items.Select(i => ToItemModel(i)).ToList(),
        };

        var updated = await repository.UpdateAsync(id, userId, incoming);
        return updated is null ? null : ToDto(updated);
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> SendCopyAsync(Guid templateId, Guid trainerId, Guid clientId, Guid? copyId)
    {
        var source = await repository.GetByIdAsync(templateId, trainerId);
        return source is null ? null : await SendCopyAsync(source, trainerId, clientId, copyId);
    }

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> SendCopyAsync(MealTemplate source, Guid trainerId, Guid clientId, Guid? copyId)
    {
        return await ClientIds.CreateOrResolveAsync(
            copyId,
            clientId,
            repository.GetOwnerAsync,
            id => tombstones.WasDeletedAsync(clientId, id),
            // A retry of a send whose answer was lost: the copy is already the client's, and
            // it is answered as it stands. Writing the source over it again would undo
            // whatever the client has changed since.
            id => GetByIdAsync(id, clientId),
            async id => ToDto(await repository.CreateAsync(new MealTemplate
            {
                Id = id,
                UserId = clientId,
                SentByTrainerId = trainerId,
                Name = source.Name,
                Description = source.Description,
                Category = source.Category,
                TotalWeightGrams = source.TotalWeightGrams,
                // New rows, never the source's: those are tracked, and re-parenting them
                // would move the items out of the trainer's template. The micronutrient
                // blob is copied as the opaque string it is (docs/trainer-console-micronutrients.md).
                Items = source.Items.Select(i => new MealTemplateItem
                {
                    Id = Guid.NewGuid(),
                    FoodId = i.FoodId,
                    FoodName = i.FoodName,
                    Quantity = i.Quantity,
                    Unit = i.Unit,
                    Calories = i.Calories,
                    Protein = i.Protein,
                    Carbs = i.Carbs,
                    Fat = i.Fat,
                    ExtendedNutrientsJson = i.ExtendedNutrientsJson,
                }).ToList(),
            })));
    }

    /// <inheritdoc/>
    public Task<bool> DeleteAsync(Guid id, Guid userId) =>
        repository.DeleteAsync(id, userId);

    private static MealTemplateItem ToItemModel(MealTemplateItemRequestDto i) => new()
    {
        Id = Guid.NewGuid(),
        FoodId = i.FoodId,
        FoodName = i.FoodName,
        Quantity = i.Quantity,
        Unit = i.Unit,
        Calories = i.Calories,
        Protein = i.Protein,
        Carbs = i.Carbs,
        Fat = i.Fat,
        ExtendedNutrientsJson = i.ExtendedNutrientsJson,
    };

    private static MealTemplateResponseDto ToDto(MealTemplate t) => new()
    {
        Id = t.Id,
        Name = t.Name,
        Description = t.Description,
        Category = t.Category,
        TotalWeightGrams = t.TotalWeightGrams,
        SentByTrainer = t.SentByTrainerId != null,
        Items = t.Items.Select(i => new MealTemplateItemResponseDto
        {
            Id = i.Id,
            TemplateId = i.TemplateId,
            FoodId = i.FoodId,
            FoodName = i.FoodName,
            Quantity = i.Quantity,
            Unit = i.Unit,
            Calories = i.Calories,
            Protein = i.Protein,
            Carbs = i.Carbs,
            Fat = i.Fat,
            ExtendedNutrientsJson = i.ExtendedNutrientsJson,
        }).ToList(),
    };
}
