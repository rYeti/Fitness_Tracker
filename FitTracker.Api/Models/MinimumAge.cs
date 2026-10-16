namespace FitTracker.Api.Models;

/// <summary>The youngest a user may register. Germany kept the Art. 8 GDPR default of 16:
/// below it, consent to an online service needs a parent, and the whole app rests on
/// consent. Mirrored in the app's <c>minimum_age.dart</c>; change both.
/// See docs/legal-compliance-eu-de.md §11.</summary>
public static class MinimumAge
{
    public const int Years = 16;

    /// <summary>Whether someone born on <paramref name="dateOfBirth"/> has turned
    /// <see cref="Years"/> by <paramref name="today"/>, by calendar date (a 365-day year
    /// is off by the leap days). Only the date part of the birth date is read: the app
    /// sends the picked day with no zone.</summary>
    public static bool IsMet(DateTime dateOfBirth, DateOnly today)
    {
        var age = today.Year - dateOfBirth.Year;
        if ((today.Month, today.Day).CompareTo((dateOfBirth.Month, dateOfBirth.Day)) < 0) age--;
        return age >= Years;
    }
}
