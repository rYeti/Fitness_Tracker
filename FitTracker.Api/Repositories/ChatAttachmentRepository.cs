using FitTracker.Api.Data;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace FitTracker.Api.Repositories;

public class ChatAttachmentRepository(AppDbContext context) : IChatAttachmentRepository
{
    private readonly AppDbContext _context = context;

    /// <inheritdoc/>
    public async Task<ChatAttachment> MintOrGetAsync(ChatAttachment attachment)
    {
        var existing = await _context.ChatAttachments.FirstOrDefaultAsync(a => a.Id == attachment.Id);
        if (existing != null)
        {
            if (existing.TrainerClientId != attachment.TrainerClientId || existing.UploaderId != attachment.UploaderId)
            {
                throw new InvalidOperationException(
                    "An attachment with this id already exists for a different trainer-client pair or uploader.");
            }
            return existing;
        }

        _context.ChatAttachments.Add(attachment);
        await _context.SaveChangesAsync();
        return attachment;
    }

    /// <inheritdoc/>
    public Task<ChatAttachment?> FindAsync(Guid id) =>
        // TrainerClient included so the caller can check membership/Active
        // status against the pair this attachment actually belongs to, without
        // the request having to state which party it's asking about — the
        // attachment id is self-sufficient.
        _context.ChatAttachments.Include(a => a.TrainerClient).FirstOrDefaultAsync(a => a.Id == id);

    /// <inheritdoc/>
    public async Task<IReadOnlyList<Guid>> CommitAsync(Guid trainerClientId, Guid uploaderId, Guid messageId, IReadOnlyList<Guid> attachmentIds)
    {
        if (attachmentIds.Count == 0) return [];

        var rows = await _context.ChatAttachments
            .Where(a => attachmentIds.Contains(a.Id)
                        && a.TrainerClientId == trainerClientId
                        && a.UploaderId == uploaderId
                        && a.CommittedAt == null)
            .ToListAsync();

        if (rows.Count == 0) return [];

        var committedAt = DateTime.UtcNow;
        foreach (var row in rows)
        {
            row.CommittedAt = committedAt;
            row.MessageId = messageId;
        }
        await _context.SaveChangesAsync();

        return [.. rows.Select(r => r.Id)];
    }

    /// <inheritdoc/>
    public Task<List<ChatAttachment>> FindOrphanedAsync(DateTime olderThan) =>
        _context.ChatAttachments
            .Where(a => a.CommittedAt == null && a.CreatedAt < olderThan)
            .ToListAsync();

    /// <inheritdoc/>
    public async Task DeleteRowsAsync(IReadOnlyList<Guid> ids, CancellationToken cancellationToken = default)
    {
        if (ids.Count == 0) return;
        await _context.ChatAttachments.Where(a => ids.Contains(a.Id)).ExecuteDeleteAsync(cancellationToken);
    }

    /// <summary>
    /// How many keys one lookup sends. The reconciliation sweep hands this the
    /// whole bucket's listing, and one <c>IN</c> list over every key is one SQL
    /// parameter per key: past Postgres's 65,535-parameter ceiling the query
    /// throws, the weekly pass fails every time, and the blobs it exists to
    /// collect pile up. Nothing in the suite had a bucket that large, so
    /// nothing noticed.
    /// </summary>
    public const int KeyLookupChunkSize = 1000;

    /// <inheritdoc/>
    public async Task<IReadOnlyDictionary<string, long>> FindDeclaredLengthsAsync(IReadOnlyList<string> objectKeys)
    {
        var known = new Dictionary<string, long>();
        if (objectKeys.Count == 0) return known;

        foreach (var chunk in objectKeys.Chunk(KeyLookupChunkSize))
        {
            var rows = await _context.ChatAttachments
                .Where(a => chunk.Contains(a.ObjectKey))
                .Select(a => new { a.ObjectKey, a.DeclaredByteLength })
                .ToListAsync();
            foreach (var row in rows) known[row.ObjectKey] = row.DeclaredByteLength;
        }
        return known;
    }

    /// <inheritdoc/>
    public Task<int> CountUncommittedAsync(Guid uploaderId, Guid exceptId) =>
        _context.ChatAttachments.CountAsync(a => a.UploaderId == uploaderId && a.CommittedAt == null && a.Id != exceptId);
}
