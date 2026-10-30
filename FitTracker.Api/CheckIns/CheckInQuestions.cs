using System.Text.Json;
using FitTracker.Api.DTOs;

namespace FitTracker.Api.CheckIns;

/// <summary>
/// The questions a check-in asks, in one place: the built-in three, which set a client is
/// asked, what a valid set is, and what an answer to one question is. See
/// docs/trainer-weekly-check-in.md §14.
/// </summary>
/// <remarks>A question's id names its wording. The server mints it (<see cref="AssignIds"/>),
/// and a question keeps it only while its kind and text stay the same, so "the same id" is
/// "the same question" wherever two ids are compared.</remarks>
public static class CheckInQuestions
{
    public const string Rating = "rating";
    public const string YesNo = "yesNo";
    public const string Text = "text";

    /// <summary>The built-in questions' keys, which are also their ids. The app words them in
    /// the reader's language; a trainer who rewords one makes it an ordinary question.</summary>
    public const string Energy = "energy";
    public const string Sleep = "sleep";
    public const string Note = "note";

    public const int MaxQuestions = 10;
    public const int TextMaxLength = 200;

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private static readonly Dictionary<string, string> BuiltInKinds = new()
    {
        [Energy] = Rating,
        [Sleep] = Rating,
        [Note] = Text,
    };

    /// <summary>What every check-in asked before a trainer could write their own, and what a
    /// trainer who never edits the list still asks.</summary>
    public static List<CheckInQuestionDto> BuiltIns() =>
    [
        new() { Id = Energy, Kind = Rating, BuiltIn = Energy },
        new() { Id = Sleep, Kind = Rating, BuiltIn = Sleep },
        new() { Id = Note, Kind = Text, BuiltIn = Note },
    ];

    /// <summary>The set a client is asked: their own if the trainer gave them one, else the
    /// trainer's standard set, else the built-ins.</summary>
    public static List<CheckInQuestionDto> Resolve(string? clientJson, string? standardJson) =>
        Parse(clientJson) ?? Parse(standardJson) ?? BuiltIns();

    public static List<CheckInQuestionDto>? Parse(string? json) =>
        json is null ? null : JsonSerializer.Deserialize<List<CheckInQuestionDto>>(json, Json);

    public static string Serialize<T>(T value) => JsonSerializer.Serialize(value, Json);

    /// <summary>Whether <paramref name="questions"/> is a set a trainer may save.</summary>
    public static bool IsValid(IReadOnlyList<CheckInQuestionDto> questions) =>
        questions.Count is >= 1 and <= MaxQuestions
        && questions.All(q => q.BuiltIn is null
            ? q.Kind is Rating or YesNo or Text
              && !string.IsNullOrWhiteSpace(q.Text) && q.Text.Trim().Length <= TextMaxLength
            : BuiltInKinds.TryGetValue(q.BuiltIn, out var kind) && q.Kind == kind)
        && questions.Where(q => q.BuiltIn is not null).Select(q => q.BuiltIn).Distinct().Count()
            == questions.Count(q => q.BuiltIn is not null);

    /// <summary>The set as it is stored: a built-in carries its key as id and no text, and a
    /// question keeps the id it came with only if a <paramref name="known"/> question has it
    /// with the same kind and text. Anything new or reworded gets a new id.</summary>
    public static List<CheckInQuestionDto> AssignIds(
        IReadOnlyList<CheckInQuestionDto> questions, IEnumerable<CheckInQuestionDto> known)
    {
        var byId = known.Where(q => q.BuiltIn is null && q.Id is not null)
            .GroupBy(q => q.Id!).ToDictionary(g => g.Key, g => g.First());
        var used = new HashSet<string>();
        return questions.Select(q =>
        {
            if (q.BuiltIn is not null) return new CheckInQuestionDto { Id = q.BuiltIn, Kind = q.Kind, BuiltIn = q.BuiltIn };
            var text = q.Text!.Trim();
            var keep = q.Id is not null
                && byId.TryGetValue(q.Id, out var same) && same.Kind == q.Kind && same.Text == text
                && used.Add(q.Id);
            return new CheckInQuestionDto { Id = keep ? q.Id : Guid.NewGuid().ToString("N"), Kind = q.Kind, Text = text };
        }).ToList();
    }

    /// <summary>The answer to <paramref name="question"/>, frozen beside it; null when it
    /// doesn't answer it. A rating and a yes/no must be given; text may be left blank.</summary>
    public static CheckInAnswerDto? Answer(CheckInQuestionDto question, CheckInAnswerInputDto given) => question.Kind switch
    {
        Rating when given.Rating is int r && CheckInWeeks.IsValidRating(r) => new() { Question = question, Rating = r },
        YesNo when given.Yes is bool yes => new() { Question = question, Yes = yes },
        Text => new() { Question = question, Text = string.IsNullOrWhiteSpace(given.Text) ? null : given.Text.Trim() },
        _ => null,
    };

    /// <summary>The built-in three, answered: what an app from before custom questions sent,
    /// and what a check-in stored before them reads back as.</summary>
    public static List<CheckInAnswerDto> Legacy(int? energy, int? sleep, string? note)
    {
        var builtIns = BuiltIns();
        return
        [
            new() { Question = builtIns[0], Rating = energy },
            new() { Question = builtIns[1], Rating = sleep },
            new() { Question = builtIns[2], Text = string.IsNullOrWhiteSpace(note) ? null : note.Trim() },
        ];
    }
}
