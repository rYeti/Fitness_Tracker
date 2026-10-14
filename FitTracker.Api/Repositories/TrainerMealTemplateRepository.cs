using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

/// <summary>EF Core implementation of <see cref="ITrainerMealTemplateRepository"/>.</summary>
public class TrainerMealTemplateRepository(AppDbContext context) : ITrainerMealTemplateRepository
{
    /// <inheritdoc/>
    public Task<List<TrainerMealTemplate>> GetAllAsync(Guid trainerId) =>
        context.TrainerMealTemplates
            .AsNoTracking()
            .Where(t => t.TrainerId == trainerId)
            .OrderBy(t => t.Name)
            .ToListAsync();

    /// <inheritdoc/>
    public Task<TrainerMealTemplate?> GetAsync(Guid id, Guid trainerId) =>
        context.TrainerMealTemplates
            .AsNoTracking()
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);

    /// <inheritdoc/>
    public async Task<Guid?> GetOwnerAsync(Guid id) =>
        (await context.TrainerMealTemplates.AsNoTracking()
            .Where(t => t.Id == id)
            .Select(t => new { t.TrainerId })
            .FirstOrDefaultAsync())?.TrainerId;

    /// <inheritdoc/>
    public async Task<TrainerMealTemplate> CreateAsync(TrainerMealTemplate template)
    {
        context.TrainerMealTemplates.Add(template);
        await context.SaveNewAsync();
        return template;
    }

    /// <inheritdoc/>
    public async Task<TrainerMealTemplate?> ReplaceAsync(Guid id, Guid trainerId, TrainerMealTemplate incoming)
    {
        var template = await context.TrainerMealTemplates
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);
        if (template is null) return null;

        template.Name = incoming.Name;
        template.Description = incoming.Description;
        template.Category = incoming.Category;
        template.TotalWeightGrams = incoming.TotalWeightGrams;
        template.ItemsJson = incoming.ItemsJson;
        await context.SaveChangesAsync();
        return template;
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteAsync(Guid id, Guid trainerId)
    {
        var template = await context.TrainerMealTemplates
            .FirstOrDefaultAsync(t => t.Id == id && t.TrainerId == trainerId);
        if (template is null) return false;

        context.TrainerMealTemplates.Remove(template);
        await context.SaveChangesAsync();
        return true;
    }
}
