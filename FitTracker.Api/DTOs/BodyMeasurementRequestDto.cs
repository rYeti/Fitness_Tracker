using System.ComponentModel.DataAnnotations;

namespace FitTracker.Api.DTOs;

/// <summary>Request payload for recording or updating a day's body measurements.</summary>
/// <remarks>
/// The ranges are the API's and the app keeps a copy (<c>BodyMeasurementLimits</c>), applied
/// where it builds this body: a dirty row the API refuses never leaves the phone and holds
/// back every pull of that table (docs/mobile-data-usage.md). Every value is optional, and
/// an entry with none is accepted too: refusing it here would be one more way for a dirty
/// row to be stuck, and the app does not offer to save one.
/// </remarks>
public class BodyMeasurementRequestDto
{
    /// <summary>
    /// The id the app minted for this row. Only a create reads it: a repeat of the same id
    /// updates and returns the row it already made, and an id that names someone else's row
    /// is refused with 409. See <see cref="Services.ClientIds"/>.
    /// </summary>
    public Guid? Id { get; set; }

    /// <summary>The day the measurements were taken.</summary>
    public DateTime Date { get; set; }

    /// <summary>Waist circumference in centimetres.</summary>
    [Range(20, 300)]
    public double? WaistCm { get; set; }

    /// <summary>Hip circumference in centimetres.</summary>
    [Range(20, 300)]
    public double? HipsCm { get; set; }

    /// <summary>Chest circumference in centimetres.</summary>
    [Range(20, 300)]
    public double? ChestCm { get; set; }

    /// <summary>Upper-arm circumference in centimetres.</summary>
    [Range(5, 100)]
    public double? UpperArmCm { get; set; }

    /// <summary>Thigh circumference in centimetres.</summary>
    [Range(10, 200)]
    public double? ThighCm { get; set; }

    /// <summary>Body fat as a percentage.</summary>
    [Range(1, 75)]
    public double? BodyFatPercent { get; set; }

    /// <summary>An optional note.</summary>
    [MaxLength(1000)]
    public string? Note { get; set; }
}
