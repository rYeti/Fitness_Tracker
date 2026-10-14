using FitTracker.Api.DTOs;
using FitTracker.Api.Models;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Business-logic contract for meal template management.</summary>
public interface IMealTemplateService
{
    /// <summary>Returns all templates for the specified user.</summary>
    /// <param name="changedSince">Only those whose aggregate changed at or after this instant, for the sync
    /// changes feed (docs/sync-architecture.md, part three); all of them when null.</param>
    Task<List<MealTemplateResponseDto>> GetAllAsync(Guid userId, DateTime? changedSince = null);

    /// <summary>Returns a single template by ID, or null if not found.</summary>
    Task<MealTemplateResponseDto?> GetByIdAsync(Guid id, Guid userId);

    /// <summary>Creates a new meal template.</summary>
    Task<MealTemplateResponseDto> CreateAsync(MealTemplateRequestDto dto, Guid userId);

    /// <summary>Replaces an existing meal template. Returns null if not found.</summary>
    Task<MealTemplateResponseDto?> UpdateAsync(Guid id, Guid userId, MealTemplateRequestDto dto);

    /// <summary>Copies one of <paramref name="trainerId"/>'s own templates to
    /// <paramref name="clientId"/>, marked as sent by that trainer. Returns null when the trainer
    /// has no template <paramref name="templateId"/>. The caller has already checked the
    /// relationship.</summary>
    /// <param name="copyId">The id the copy is stored under, chosen by the console so that a
    /// retried send resolves to the copy the first attempt made instead of making a second.
    /// A server-minted id when null.</param>
    Task<MealTemplateResponseDto?> SendCopyAsync(Guid templateId, Guid trainerId, Guid clientId, Guid? copyId);

    /// <summary>The same copy, made from a template that is not stored as one of the trainer's own
    /// (a meal from their console library). Only its fields are read; nothing of it is saved. The
    /// caller has already checked the relationship.</summary>
    Task<MealTemplateResponseDto?> SendCopyAsync(MealTemplate source, Guid trainerId, Guid clientId, Guid? copyId);

    /// <summary>Deletes a meal template. Returns false if not found.</summary>
    Task<bool> DeleteAsync(Guid id, Guid userId);
}
