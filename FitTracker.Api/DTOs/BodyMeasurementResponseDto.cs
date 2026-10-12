namespace FitTracker.Api.DTOs;

/// <summary>One day's body measurements, as the app and the changes feed read them.</summary>
public class BodyMeasurementResponseDto
{
    /// <summary>The entry's id.</summary>
    public Guid Id { get; set; }

    /// <summary>The day the measurements were taken.</summary>
    public DateTime Date { get; set; }

    /// <summary>Waist circumference in centimetres; null when not recorded.</summary>
    public double? WaistCm { get; set; }

    /// <summary>Hip circumference in centimetres; null when not recorded.</summary>
    public double? HipsCm { get; set; }

    /// <summary>Chest circumference in centimetres; null when not recorded.</summary>
    public double? ChestCm { get; set; }

    /// <summary>Upper-arm circumference in centimetres; null when not recorded.</summary>
    public double? UpperArmCm { get; set; }

    /// <summary>Thigh circumference in centimetres; null when not recorded.</summary>
    public double? ThighCm { get; set; }

    /// <summary>Body fat percentage; null when not recorded.</summary>
    public double? BodyFatPercent { get; set; }

    /// <summary>An optional note.</summary>
    public string? Note { get; set; }
}

/// <summary>
/// A client's body measurements as the Trainer Console reads them: a window of entries, or
/// nothing but <see cref="Locked"/> when the client is not entitled to the feature.
/// </summary>
public class ClientMeasurementsDto
{
    /// <summary>True when the client has no premium access of their own or through their
    /// trainer's paid licence. The values are then absent from the payload
    /// (<see cref="Entries"/> is null), not merely hidden by the console.</summary>
    public bool Locked { get; set; }

    /// <summary>The client's entries in the window, oldest first. Null when
    /// <see cref="Locked"/>; an empty list when the client has recorded none.</summary>
    public List<BodyMeasurementResponseDto>? Entries { get; set; }
}
