namespace FitTracker.Api.Models;

/// <summary>
/// One day's body measurements, recorded by the user: tape measures in centimetres and a
/// body-fat percentage. Docs: docs/trainer-body-measurements.md.
/// </summary>
/// <remarks>
/// Every value is nullable on purpose. A person who measures their waist on Monday and their
/// hips on Thursday has two entries, each with one value, not two entries with a zero in
/// them: a zero would be a reported measurement and would draw a chart that falls to the floor.
/// A value nobody reported stays null all the way to the console.
/// </remarks>
public class BodyMeasurement : ISyncRoot
{
    /// <summary>The entry's id, minted by the app that recorded it.</summary>
    public Guid Id { get; set; }

    /// <summary>When this aggregate last changed on the server, in UTC. Stamped by
    /// <c>SyncChangeInterceptor</c>; never set by hand. See <see cref="ISyncRoot"/>.</summary>
    public DateTime UpdatedAt { get; set; }

    /// <summary>The user the entry belongs to.</summary>
    public Guid UserId { get; set; }

    /// <summary>The day the measurements were taken, stored as the app sent it (its wall-clock
    /// time, stamped UTC), the same way a weigh-in's date is.</summary>
    public DateTime Date { get; set; }

    /// <summary>Waist circumference in centimetres.</summary>
    public double? WaistCm { get; set; }

    /// <summary>Hip circumference in centimetres.</summary>
    public double? HipsCm { get; set; }

    /// <summary>Chest circumference in centimetres.</summary>
    public double? ChestCm { get; set; }

    /// <summary>Upper-arm circumference in centimetres.</summary>
    public double? UpperArmCm { get; set; }

    /// <summary>Thigh circumference in centimetres.</summary>
    public double? ThighCm { get; set; }

    /// <summary>Body fat as a percentage of body weight.</summary>
    public double? BodyFatPercent { get; set; }

    /// <summary>An optional note attached to the entry.</summary>
    public string? Note { get; set; }

    /// <summary>The owning user.</summary>
    public User User { get; set; } = null!;
}
