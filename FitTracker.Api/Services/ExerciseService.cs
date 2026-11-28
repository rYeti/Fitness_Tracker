using FitTracker.Api.DTOs;
using FitTracker.Api.Services.Interfaces;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
namespace FitTracker.Api.Services;

/// <summary>Implementation of <see cref="IExerciseService"/>.</summary>
public class ExerciseService : IExerciseService
{

    private readonly IExerciseRepository _exerciseRepository;
    private readonly ISyncTombstoneRepository _tombstones;

    public ExerciseService(IExerciseRepository exerciseRepository, ISyncTombstoneRepository tombstones)
    {
        _exerciseRepository = exerciseRepository;
        _tombstones = tombstones;
    }

    /// <inheritdoc/>
    public async Task<ExerciseResponseDto> CreateExercise(ExerciseRequestDto exercise, Guid userId)
    {
        if (userId == Guid.Empty || exercise == null) return null!;

        var result = await ClientIds.CreateOrResolveAsync(
            exercise.Id,
            userId,
            _exerciseRepository.GetOwnerAsync,
            id => _tombstones.WasDeletedAsync(userId, id),
            id => UpdateExercise(id, userId, exercise),
            async id => ToResponseDto(await _exerciseRepository.CreateExercisesAsync(new Exercise
            {
                Id = id,
                UserId = userId,
                Name = exercise.Name,
                NameDe = exercise.NameDe ?? "",
                Description = exercise.Description,
                DescriptionDe = exercise.DescriptionDe ?? "",
                ImageUrl = exercise.ImageUrl,
                IsCustom = exercise.IsCustom,
                TargetMuscleGroups = exercise.TargetMuscleGroups,
                Type = exercise.Type,
            })));
        return result!;
    }

    /// <inheritdoc/>
    public async Task<bool> DeleteExercise(Guid id, Guid userId)
    {
        return await _exerciseRepository.DeleteExerciseAsync(id, userId);
    }

    /// <inheritdoc/>
    public async Task<List<ExerciseResponseDto>> GetAllExercisesAsync(Guid userId)
    {
        var exercises = await _exerciseRepository.GetAllExercisesAsync(userId);
        return [.. exercises.Select(ToResponseDto)];
    }

    /// <inheritdoc/>
    public Task<HashSet<Guid>> GetVisibleIdsAsync(Guid userId, IReadOnlyCollection<Guid> ids) =>
        _exerciseRepository.GetVisibleIdsAsync(userId, ids);

    /// <inheritdoc/>
    public Task<Dictionary<Guid, ExerciseNames>> GetNamesByIdsAsync(IReadOnlyCollection<Guid> exerciseIds) =>
        _exerciseRepository.GetNamesByIdsAsync(exerciseIds);

    /// <inheritdoc/>
    public Task<Dictionary<Guid, ExerciseNames>> GetNamesByWorkoutExerciseIdsAsync(IReadOnlyCollection<Guid> workoutExerciseIds) =>
        _exerciseRepository.GetNamesByWorkoutExerciseIdsAsync(workoutExerciseIds);

    /// <inheritdoc/>
    public async Task<List<ExerciseResponseDto>> GetUserExercisesAsync(Guid id, DateTime? changedSince = null)
    {
        var exercises = await _exerciseRepository.GetUserExercisesAsync(id, changedSince);
        return [.. exercises.Select(ToResponseDto)];
    }

    /// <inheritdoc/>
    public Task<Dictionary<Guid, Guid>> GetSourceExerciseIdsAsync(IReadOnlyCollection<Guid> exerciseIds) =>
        _exerciseRepository.GetSourceExerciseIdsAsync(exerciseIds);

    /// <inheritdoc/>
    public async Task<ExerciseResponseDto?> UpdateExercise(Guid id, Guid userId, ExerciseRequestDto exercise)
    {
        var updated = await _exerciseRepository.UpdateExerciseAsync(exercise, userId, id);
        return updated == null ? null : ToResponseDto(updated);
    }

    /// <inheritdoc/>
    public async Task<ExerciseResponseDto?> CopyExerciseAsync(Guid sourceExerciseId, Guid targetUserId)
    {
        var (copy, isNew) = await FindOrBuildCopyAsync(sourceExerciseId, targetUserId);
        if (copy == null) return null;
        return ToResponseDto(isNew ? await _exerciseRepository.CreateExercisesAsync(copy) : copy);
    }

    /// <summary>The target's existing copy of the source (idempotent: a trainer prescribing the
    /// same exercise to the same client twice must land on one copy, not grow their library by
    /// one every save), or a new unsaved one; null when the source doesn't exist.</summary>
    private async Task<(Exercise? Copy, bool IsNew)> FindOrBuildCopyAsync(Guid sourceExerciseId, Guid targetUserId)
    {
        var existing = await _exerciseRepository.GetCopyAsync(sourceExerciseId, targetUserId);
        if (existing != null) return (existing, false);

        var source = await _exerciseRepository.GetByIdAsync(sourceExerciseId);
        if (source == null) return (null, false);

        return (new Exercise
        {
            Id = Guid.NewGuid(),
            UserId = targetUserId,
            Name = source.Name,
            NameDe = source.NameDe,
            Description = source.Description,
            DescriptionDe = source.DescriptionDe,
            ImageUrl = source.ImageUrl,
            IsCustom = true,
            TargetMuscleGroups = source.TargetMuscleGroups,
            Type = source.Type,
            // No FK — see the property's remarks. The copy must stay resolvable even if
            // the source is later edited or deleted.
            SourceExerciseId = sourceExerciseId,
        }, true);
    }

    /// <inheritdoc/>
    public async Task<(List<Guid> UnknownIds, Dictionary<Guid, Guid> Resolved)> ResolvePrescriptionAsync(
        Guid trainerId, Guid clientId, IEnumerable<Guid> exerciseIds, List<Exercise>? unsavedCopies = null)
    {
        var distinctIds = exerciseIds.Distinct().ToList();
        var resolved = new Dictionary<Guid, Guid>();
        var unknown = new List<Guid>();
        if (distinctIds.Count == 0) return (unknown, resolved);

        var clientLibraryIds = (await _exerciseRepository.GetAllExercisesAsync(clientId))
            .Select(e => e.Id)
            .ToHashSet();
        var trainerOwnedIds = (await _exerciseRepository.GetAllExercisesAsync(trainerId))
            .Where(e => e.UserId == trainerId)
            .Select(e => e.Id)
            .ToHashSet();

        // Classified first, copied after: an unknown id anywhere in the prescription means
        // it is refused, and nothing may have been copied for it by then.
        var toCopy = new List<Guid>();
        foreach (var id in distinctIds)
        {
            if (clientLibraryIds.Contains(id)) resolved[id] = id;
            else if (trainerOwnedIds.Contains(id)) toCopy.Add(id);
            else unknown.Add(id);
        }

        if (unknown.Count > 0) return (unknown, new Dictionary<Guid, Guid>());

        foreach (var id in toCopy)
        {
            var (copy, isNew) = await FindOrBuildCopyAsync(id, clientId);
            if (copy == null) { unknown.Add(id); continue; }
            if (isNew && unsavedCopies != null) unsavedCopies.Add(copy);
            else if (isNew) copy = await _exerciseRepository.CreateExercisesAsync(copy);
            resolved[id] = copy.Id;
        }

        return unknown.Count > 0 ? (unknown, new Dictionary<Guid, Guid>()) : (unknown, resolved);
    }

    private static ExerciseResponseDto ToResponseDto(Exercise e) => new()
    {
        id = e.Id,
        Name = e.Name,
        NameDe = e.NameDe,
        Description = e.Description,
        DescriptionDe = e.DescriptionDe,
        ImageUrl = e.ImageUrl,
        IsCustom = e.IsCustom,
        TargetMuscleGroups = e.TargetMuscleGroups,
        Type = e.Type,
        UserId = e.UserId,
    };
}