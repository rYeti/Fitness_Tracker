namespace FitTracker.Api.DTOs;

/// <summary>Body of a request that records a consent: the wording the app showed
/// (a <see cref="Models.ConsentVersions"/> value). Used by
/// <c>POST api/Auth/health-consent</c> and <c>POST api/TrainerClient/join/{code}</c>.</summary>
public class ConsentRequestDto
{
    public string? Version { get; set; }
}
