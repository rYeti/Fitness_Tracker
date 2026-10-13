using FitTracker.Api.DTOs;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Tests;

/// <summary>
/// For tests that delete an account and are about something else (chat blobs, demo videos): the
/// deletion calls <see cref="DeleteAllAsync"/>, and nothing else here may be reached. The real
/// service is covered by <c>ProgressPhotoTests</c>.
/// </summary>
internal sealed class NoProgressPhotos : IProgressPhotoService
{
    public Task DeleteAllAsync(Guid userId) => Task.CompletedTask;

    public Task<ProgressPhotoResult<ProgressPhotoUploadUrlsDto>> MintUploadAsync(Guid userId, Guid photoId) => throw new NotSupportedException();
    public Task<ProgressPhotoResult<ProgressPhotoDto>> CreateAsync(Guid userId, ProgressPhotoCreateRequestDto request) => throw new NotSupportedException();
    public Task<ProgressPhotosDto> ListAsync(Guid userId) => throw new NotSupportedException();
    public Task<ProgressPhotosDto?> ListForTrainerAsync(Guid trainerId, Guid clientId) => throw new NotSupportedException();
    public Task<ProgressPhotoOutcome> DeleteAsync(Guid userId, Guid photoId) => throw new NotSupportedException();
}
