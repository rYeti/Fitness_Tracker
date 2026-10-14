using System.Text.Json;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="ITrainerMealTemplateService"/>.</summary>
public class TrainerMealTemplateService(
    ITrainerMealTemplateRepository library,
    ITrainerClientService trainerClientService,
    IMealTemplateService mealTemplates) : ITrainerMealTemplateService
{
    /// <inheritdoc/>
    public async Task<List<TrainerMealTemplateDto>> GetAllAsync(Guid trainerId) =>
        [.. (await library.GetAllAsync(trainerId)).Select(ToDto)];

    /// <inheritdoc/>
    public async Task<TrainerMealTemplateDto> CreateAsync(Guid trainerId, MealTemplateRequestDto dto)
    {
        var result = await ClientIds.CreateOrResolveAsync(
            dto.Id,
            trainerId,
            library.GetOwnerAsync,
            // A library meal is not a synced row, so nothing tombstones it.
            _ => Task.FromResult(false),
            id => UpdateAsync(trainerId, id, dto),
            async id => ToDto(await library.CreateAsync(ToModel(id, trainerId, dto))));
        return result!;
    }

    /// <inheritdoc/>
    public async Task<TrainerMealTemplateDto?> UpdateAsync(Guid trainerId, Guid id, MealTemplateRequestDto dto)
    {
        var updated = await library.ReplaceAsync(id, trainerId, ToModel(id, trainerId, dto));
        return updated is null ? null : ToDto(updated);
    }

    /// <inheritdoc/>
    public Task<bool> DeleteAsync(Guid trainerId, Guid id) => library.DeleteAsync(id, trainerId);

    /// <inheritdoc/>
    public async Task<MealTemplateResponseDto?> SendAsync(Guid trainerId, Guid id, SendLibraryMealTemplateRequestDto dto)
    {
        if (!await trainerClientService.IsActiveTrainerOfAsync(trainerId, dto.ClientId)) return null;

        var source = await library.GetAsync(id, trainerId);
        if (source is null) return null;

        // Unsaved: SendCopyAsync builds the client's rows from these, never stores them.
        return await mealTemplates.SendCopyAsync(new MealTemplate
        {
            Name = source.Name,
            Description = source.Description,
            Category = source.Category,
            TotalWeightGrams = source.TotalWeightGrams,
            Items = [.. ItemsOf(source).Select(i => new MealTemplateItem
            {
                FoodId = i.FoodId,
                FoodName = i.FoodName,
                Quantity = i.Quantity,
                Unit = i.Unit,
                Calories = i.Calories,
                Protein = i.Protein,
                Carbs = i.Carbs,
                Fat = i.Fat,
                ExtendedNutrientsJson = i.ExtendedNutrientsJson,
            })],
        }, trainerId, dto.ClientId, dto.Id);
    }

    private static List<MealTemplateItemRequestDto> ItemsOf(TrainerMealTemplate t) =>
        JsonSerializer.Deserialize<List<MealTemplateItemRequestDto>>(t.ItemsJson) ?? [];

    private static TrainerMealTemplate ToModel(Guid id, Guid trainerId, MealTemplateRequestDto dto) => new()
    {
        Id = id,
        TrainerId = trainerId,
        Name = dto.Name,
        Description = dto.Description,
        Category = dto.Category,
        TotalWeightGrams = dto.TotalWeightGrams,
        ItemsJson = JsonSerializer.Serialize(dto.Items),
    };

    private static TrainerMealTemplateDto ToDto(TrainerMealTemplate t) => new()
    {
        Id = t.Id,
        Name = t.Name,
        Description = t.Description,
        Category = t.Category,
        TotalWeightGrams = t.TotalWeightGrams,
        Items = ItemsOf(t),
    };
}
