using FitTracker.Api.DTOs;

namespace FitTracker.Api.Services.Interfaces;

/// <summary>Outcome of a programme write. <see cref="TrainerWorkoutStatus.NotPermitted"/> and
/// <see cref="TrainerWorkoutStatus.NotFound"/> are both answered 404, as everywhere on the
/// Trainer Console.</summary>
public readonly record struct ProgrammeResult<T>(
    TrainerWorkoutStatus Status,
    T? Value = default,
    IReadOnlyList<Guid>? UnknownExerciseIds = null);

/// <summary>The trainer's programme library: build a programme once, assign a copy of it to
/// any number of clients (docs/trainer-programme-library.md). Everything here acts for the
/// trainer on their own library; only <see cref="AssignAsync"/> touches a client, and only an
/// Active client of the trainer's.</summary>
public interface ITrainerProgrammeService
{
    /// <summary>The trainer's programmes, by name.</summary>
    Task<List<ProgrammeSummaryDto>> GetProgrammesAsync(Guid trainerId);

    /// <summary>One programme with its days, or null when it isn't the trainer's.</summary>
    Task<ProgrammeDto?> GetProgrammeAsync(Guid trainerId, Guid programmeId);

    /// <summary>Creates a programme. A request carrying an id the trainer already used for one
    /// applies its content to that programme and returns it, so a retried create is one row.</summary>
    Task<ProgrammeResult<ProgrammeDto>> CreateProgrammeAsync(Guid trainerId, ProgrammeRequestDto dto);

    /// <summary>Replaces a programme's content with the request's.</summary>
    Task<ProgrammeResult<ProgrammeDto>> UpdateProgrammeAsync(Guid trainerId, Guid programmeId, ProgrammeRequestDto dto);

    /// <summary>Deletes a programme. Plans already assigned from it are the clients' own.</summary>
    Task<bool> DeleteProgrammeAsync(Guid trainerId, Guid programmeId);

    /// <summary>The exercises a programme can use: the system catalogue and the trainer's own.</summary>
    Task<List<ClientExerciseOptionDto>> GetLibraryExercisesAsync(Guid trainerId);

    /// <summary>Creates an exercise owned by the trainer, for use in their programmes.</summary>
    Task<ExerciseResponseDto> CreateLibraryExerciseAsync(Guid trainerId, ExerciseRequestDto dto);

    /// <summary>Gives the client an independent copy of the programme: a new plan whose days,
    /// exercises and sets are the programme's as they are now.</summary>
    Task<ProgrammeResult<WorkoutPlanResponseDto>> AssignAsync(Guid trainerId, Guid programmeId, AssignProgrammeRequestDto dto);
}
