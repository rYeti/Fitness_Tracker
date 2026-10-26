using System.ComponentModel.DataAnnotations;
using FitTracker.Api.DTOs;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// An exercise's <see cref="ExerciseRequestDto.Type"/> is an ordinal of the app's
/// <c>ExerciseType</c> enum (strength, cardio, flexibility, calisthenics), which the
/// device reads as <c>ExerciseType.values[type]</c>. A trainer's exercise reaches the
/// client's phone, so a value outside 0–3 written through the console used to make
/// the client's app throw on every screen that loaded the exercise. See
/// docs/security-client-data-hygiene.md.
/// </summary>
public class ExerciseTypeRangeTests
{
    private static bool IsValid(int type)
    {
        var dto = new ExerciseRequestDto { Name = "Landmine press", Type = type };
        return Validator.TryValidateObject(dto, new ValidationContext(dto), new List<ValidationResult>(), validateAllProperties: true);
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(4)]
    [InlineData(99)]
    public void A_type_the_app_has_no_name_for_is_refused(int type) => Assert.False(IsValid(type));

    [Theory]
    [InlineData(0)]
    [InlineData(3)]
    public void Every_type_the_app_knows_is_accepted(int type) => Assert.True(IsValid(type));
}
