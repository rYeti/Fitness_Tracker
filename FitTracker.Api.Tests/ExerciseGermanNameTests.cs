using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories;
using FitTracker.Api.Services;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.ModelBinding.Validation;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// An exercise with no German name. The app sends null for one; the column stores "".
///
/// <see cref="ExerciseRequestDto.NameDe"/> used to be a non-nullable <c>string</c>, which
/// ASP.NET treats as <c>[Required]</c>: a null was answered 400. So the app sent "" for
/// "no German name", and stored "" on the device as well, where every reader then had
/// to know that blank meant missing — and one that didn't showed an exercise with no
/// name on a German phone. See docs/trainee-screens-audit-2026-10.md, "After the review".
/// </summary>
public class ExerciseGermanNameTests : IDisposable
{
    private readonly DbFixture _fx = new();
    private readonly User _me;

    public ExerciseGermanNameTests() => _me = _fx.AddUser("Robin", "Hale");

    public void Dispose() => _fx.Dispose();

    [Fact]
    public void A_request_without_a_German_name_passes_model_validation()
    {
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddControllers();
        var provider = services.BuildServiceProvider();
        var context = new ActionContext(
            new DefaultHttpContext { RequestServices = provider },
            new RouteData(),
            new ActionDescriptor());

        provider.GetRequiredService<IObjectModelValidator>().Validate(
            context,
            validationState: null,
            prefix: "",
            model: new ExerciseRequestDto { Name = "Pallof Hold", NameDe = null, DescriptionDe = null });

        Assert.True(
            context.ModelState.IsValid,
            string.Join("; ", context.ModelState.SelectMany(e => e.Value!.Errors).Select(e => e.ErrorMessage)));
    }

    [Fact]
    public async Task A_null_German_name_is_stored_as_the_column_stores_none()
    {
        var exercises = new ExerciseService(new ExerciseRepository(_fx.Db), new SyncTombstoneRepository(_fx.Db));

        var created = await exercises.CreateExercise(
            new ExerciseRequestDto { Name = "Pallof Hold", IsCustom = true, NameDe = null, DescriptionDe = null },
            _me.Id);
        await exercises.UpdateExercise(
            created.id,
            _me.Id,
            new ExerciseRequestDto { Name = "Pallof Press", IsCustom = true, NameDe = null, DescriptionDe = null });

        var stored = await _fx.Db.Exercise.AsNoTracking().SingleAsync(e => e.Id == created.id);
        Assert.Equal("Pallof Press", stored.Name);
        Assert.Equal("", stored.NameDe);
        Assert.Equal("", stored.DescriptionDe);
    }
}
