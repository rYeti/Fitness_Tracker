using System.ComponentModel.DataAnnotations;
using FitTracker.Api.DTOs.Validation;

namespace FitTracker.Api.DTOs;

/// <summary>Request payload for creating or updating an exercise.</summary>
public class ExerciseRequestDto
{
    /// <summary>
    /// The id the app minted for this row. Only a create reads it: a repeat of the
    /// same id updates and returns the row it already made, and an id that names
    /// someone else's row is refused with 409. Apps older than client-minted ids send
    /// none, and the server mints one. See <see cref="Services.ClientIds"/>.
    /// </summary>
    public Guid? Id { get; set; }

    /// <summary>The English name of the exercise.</summary>
    public string Name { get; set; } = "";

    /// <summary>The English description of the exercise.</summary>
    public string Description { get; set; } = "";

    /// <summary>
    /// The exercise type, as an ordinal of the app's <c>ExerciseType</c> (0 strength,
    /// 1 cardio, 2 flexibility, 3 calisthenics). The app reads it back as
    /// <c>ExerciseType.values[type]</c>, and a trainer's exercise lands on the client's
    /// phone, so a value outside the enum is refused here rather than thrown there.
    /// See docs/security-client-data-hygiene.md.
    /// </summary>
    [Range(0, 3)]
    public int Type { get; set; }

    /// <summary>Comma-separated list of targeted muscle group enum indices (matches Flutter's targetMuscleGroups CSV format).</summary>
    public string TargetMuscleGroups { get; set; } = "";

    /// <summary>URL of the exercise's preview image.</summary>
    [MaxLength(2048), HttpsUrl]
    public string ImageUrl { get; set; } = "";

    /// <summary>Whether this is a user-created custom exercise rather than a system exercise.</summary>
    public bool IsCustom { get; set; }

    /// <summary>
    /// The German name of the exercise. Null or absent means it has none: the app
    /// sends null for a name nobody wrote, and the column stores that as "". Before
    /// this was nullable a null was refused with 400 ("The NameDe field is
    /// required"), so the app had to send "" for "missing", and stored it that way
    /// too. See docs/trainee-screens-audit-2026-10.md, "After the review".
    /// </summary>
    public string? NameDe { get; set; }

    /// <summary>The German description of the exercise. Null means none, as for <see cref="NameDe"/>.</summary>
    public string? DescriptionDe { get; set; }
}