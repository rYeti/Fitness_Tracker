using System.Text.Json;
using FitTracker.Api.CheckIns;
using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;

namespace FitTracker.Api.Services;

/// <summary>See <see cref="ICheckInService"/> and docs/trainer-weekly-check-in.md.</summary>
/// <remarks>Every figure comes from <see cref="ICheckInWeekCalculator.ComputeAsync"/>,
/// so the client's preview, the frozen copy and the trainer's live view are one computation.
/// The clock is a constructor argument so the tests can say what day it is.</remarks>
public class CheckInService(
    ITrainerClientRepository relationships,
    IWeeklyCheckInRepository checkIns,
    ICheckInWeekCalculator calculator,
    TimeProvider clock) : ICheckInService
{
    private readonly ITrainerClientRepository _relationships = relationships;
    private readonly IWeeklyCheckInRepository _checkIns = checkIns;
    private readonly ICheckInWeekCalculator _calculator = calculator;
    private readonly TimeProvider _clock = clock;

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private DateOnly ServerToday => CheckInWeeks.DateOf(_clock.GetUtcNow().UtcDateTime);

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, MyCheckInDto? CheckIn)> GetMyCurrentAsync(Guid clientId, DateOnly today)
    {
        if (!CheckInWeeks.IsPlausibleToday(today, ServerToday)) return (CheckInOutcome.ImplausibleToday, null);
        var relationship = await _relationships.GetActiveRelationshipForClientAsync(clientId);
        if (relationship is null) return (CheckInOutcome.NotFound, null);
        return (CheckInOutcome.Ok, await BuildMineAsync(relationship, today));
    }

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, MyCheckInDto? CheckIn)> SubmitAsync(Guid clientId, SubmitCheckInRequestDto request)
    {
        var relationship = await _relationships.GetActiveRelationshipForClientAsync(clientId);
        if (relationship is null) return (CheckInOutcome.NotFound, null);
        if (relationship.CheckInDay is not int day) return (CheckInOutcome.NotScheduled, null);

        // The client sends the week they were shown rather than their date, so this asks
        // whether that week can be open for anyone right now: on the check-in day, begun no
        // later than tomorrow, and not yet followed by the next one anywhere.
        var weekEnding = request.WeekEnding;
        var serverToday = ServerToday;
        var open = CheckInWeeks.IsoWeekday(weekEnding) == day
            && weekEnding.DayNumber <= serverToday.DayNumber + CheckInWeeks.TodayToleranceDays
            && weekEnding.DayNumber + 7 > serverToday.DayNumber - CheckInWeeks.TodayToleranceDays
            && CheckInWeeks.IsOffered(weekEnding, relationship.AcceptedAt);
        if (!open) return (CheckInOutcome.WeekNotOpen, null);

        if (await _checkIns.GetAsync(relationship.TrainerId, clientId, weekEnding) is not null)
        {
            return (CheckInOutcome.AlreadySubmitted, null);
        }

        var (answered, answers) = await AnswersOfAsync(relationship, request);
        if (answered != CheckInOutcome.Ok) return (answered, null);

        // Frozen now, so the trainer reviews the week the client answered against: a meal
        // logged afterwards, or a different macro chosen later, doesn't change it. The
        // questions are frozen with the answers for the same reason.
        var stats = await _calculator.ComputeAsync(clientId, weekEnding, relationship.CheckInMacro);
        var stored = await _checkIns.AddAsync(new WeeklyCheckIn
        {
            TrainerId = relationship.TrainerId,
            ClientId = clientId,
            WeekEnding = weekEnding,
            AnswersJson = CheckInQuestions.Serialize(answers),
            StatsJson = JsonSerializer.Serialize(stats, Json),
            SubmittedAt = _clock.GetUtcNow().UtcDateTime,
        });
        if (!stored) return (CheckInOutcome.AlreadySubmitted, null);

        return (CheckInOutcome.Ok, await BuildMineAsync(relationship, weekEnding));
    }

    /// <inheritdoc/>
    /// <remarks>A client with an answer the trainer hasn't looked at is listed at that week,
    /// the newest such week, however long ago it was: reading only each client's current
    /// week would let an unreviewed answer drop out of the inbox the moment the next check-in
    /// day came round. Everyone else is listed at their current week.</remarks>
    public async Task<List<TrainerCheckInRowDto>> GetInboxAsync(Guid trainerId)
    {
        var clients = await _relationships.GetClientsAsync(trainerId);
        var active = clients.Where(c => c.Status == TrainerClientStatus.Active && c.ClientId != null).ToList();
        if (active.Count == 0) return [];

        var today = ServerToday;
        var weekEndings = active
            .Where(c => c.CheckInDay is not null)
            .ToDictionary(c => c.ClientId!.Value, c => (
                Current: CheckInWeeks.WeekEndingOnOrBefore(today, c.CheckInDay!.Value),
                Latest: CheckInWeeks.LatestOpenWeekEnding(today, c.CheckInDay!.Value)));

        // Two reads for the whole roster, whatever its size. The second starts from the
        // earliest current week, so the latest open weeks, being later, come with it.
        var awaiting = (await _checkIns.GetAwaitingReviewAsync(trainerId))
            .GroupBy(c => c.ClientId)
            .ToDictionary(g => g.Key, g => g.First());
        var current = weekEndings.Count == 0
            ? []
            : (await _checkIns.GetSinceAsync(trainerId, weekEndings.Values.Min(w => w.Current)))
                .ToDictionary(c => (c.ClientId, c.WeekEnding));

        return active.Select(relationship =>
        {
            var clientId = relationship.ClientId!.Value;
            var row = new TrainerCheckInRowDto
            {
                ClientId = clientId,
                ClientName = NameOf(relationship.Client),
                CheckInDay = relationship.CheckInDay,
            };

            if (awaiting.TryGetValue(clientId, out var unreviewed))
            {
                row.Status = CheckInStatuses.Submitted;
                row.WeekEnding = unreviewed.WeekEnding;
                row.SubmittedAt = unreviewed.SubmittedAt;
                return row;
            }
            if (!weekEndings.TryGetValue(clientId, out var weeks)) return row;

            // A client a day ahead of UTC can already have answered the next week; once it is
            // reviewed, that is their week, not the one the server's date is in.
            var weekEnding = weeks.Latest != weeks.Current && current.ContainsKey((clientId, weeks.Latest))
                ? weeks.Latest
                : weeks.Current;
            row.WeekEnding = weekEnding;
            current.TryGetValue((clientId, weekEnding), out var checkIn);
            row.Status = StatusOf(checkIn, CheckInWeeks.IsOffered(weekEnding, relationship.AcceptedAt), isPast: false);
            row.SubmittedAt = checkIn?.SubmittedAt;
            return row;
        }).ToList();
    }

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, TrainerCheckInDetailDto? Detail)> GetDetailAsync(
        Guid trainerId, Guid clientId, DateOnly? weekEnding)
    {
        var relationship = await _relationships.GetActiveRelationshipAsync(trainerId, clientId);
        if (relationship is null) return (CheckInOutcome.NotFound, null);
        return await BuildDetailAsync(relationship, weekEnding);
    }

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, CheckInSettingsDto? Settings)> SetSettingsAsync(
        Guid trainerId, Guid clientId, CheckInSettingsDto settings)
    {
        if (!CheckInMacros.IsValid(settings.Macro) || (settings.Day is not null && !CheckInWeeks.IsValidDay(settings.Day)))
        {
            return (CheckInOutcome.InvalidSettings, null);
        }
        var updated = await _relationships.SetCheckInSettingsAsync(trainerId, clientId, settings.Day, settings.Macro);
        if (updated is null) return (CheckInOutcome.NotFound, null);
        return (CheckInOutcome.Ok, new CheckInSettingsDto { Day = updated.CheckInDay, Macro = updated.CheckInMacro });
    }

    /// <inheritdoc/>
    public async Task<CheckInQuestionsDto> GetStandardQuestionsAsync(Guid trainerId) =>
        new() { Questions = CheckInQuestions.Resolve(null, await _checkIns.GetStandardQuestionsJsonAsync(trainerId)) };

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, CheckInQuestionsDto? Questions)> SetStandardQuestionsAsync(
        Guid trainerId, List<CheckInQuestionDto>? questions)
    {
        if (questions is not null && !CheckInQuestions.IsValid(questions)) return (CheckInOutcome.InvalidQuestions, null);
        var known = CheckInQuestions.Parse(await _checkIns.GetStandardQuestionsJsonAsync(trainerId)) ?? [];
        var stored = questions is null ? null : CheckInQuestions.AssignIds(questions, known);
        await _checkIns.SetStandardQuestionsJsonAsync(trainerId, stored is null ? null : CheckInQuestions.Serialize(stored));
        return (CheckInOutcome.Ok, new CheckInQuestionsDto { Questions = stored ?? CheckInQuestions.BuiltIns() });
    }

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, TrainerCheckInDetailDto? Detail)> SetClientQuestionsAsync(
        Guid trainerId, Guid clientId, List<CheckInQuestionDto>? questions)
    {
        if (questions is not null && !CheckInQuestions.IsValid(questions)) return (CheckInOutcome.InvalidQuestions, null);
        var relationship = await _relationships.GetActiveRelationshipAsync(trainerId, clientId);
        if (relationship is null) return (CheckInOutcome.NotFound, null);

        // A client's set usually starts as a copy of the standard one, so a question carried
        // over unchanged keeps its id there too.
        var known = (CheckInQuestions.Parse(relationship.CheckInQuestionsJson) ?? [])
            .Concat(CheckInQuestions.Parse(await _checkIns.GetStandardQuestionsJsonAsync(trainerId)) ?? []);
        var stored = questions is null ? null : CheckInQuestions.Serialize(CheckInQuestions.AssignIds(questions, known));
        var updated = await _relationships.SetCheckInQuestionsAsync(trainerId, clientId, stored);
        if (updated is null) return (CheckInOutcome.NotFound, null);
        return await BuildDetailAsync(updated, null);
    }

    /// <inheritdoc/>
    public async Task<(CheckInOutcome Outcome, TrainerCheckInDetailDto? Detail)> MarkReviewedAsync(
        Guid trainerId, Guid clientId, DateOnly weekEnding)
    {
        var relationship = await _relationships.GetActiveRelationshipAsync(trainerId, clientId);
        if (relationship is null) return (CheckInOutcome.NotFound, null);
        if (await _checkIns.MarkReviewedAsync(trainerId, clientId, weekEnding, _clock.GetUtcNow().UtcDateTime) is null)
        {
            return (CheckInOutcome.NoCheckIn, null);
        }
        // The week has a check-in now, and BuildDetailAsync opens any week that has one, so a
        // review that was saved is never answered as a week that isn't open.
        return await BuildDetailAsync(relationship, weekEnding);
    }

    private async Task<MyCheckInDto> BuildMineAsync(TrainerClient relationship, DateOnly today)
    {
        var mine = new MyCheckInDto
        {
            TrainerName = NameOf(relationship.Trainer),
            CheckInDay = relationship.CheckInDay,
        };
        if (relationship.CheckInDay is not int day) return mine;

        mine.Questions = await QuestionsOfAsync(relationship);
        var weekEnding = CheckInWeeks.WeekEndingOnOrBefore(today, day);
        mine.WeekEnding = weekEnding;
        mine.NextCheckIn = weekEnding.AddDays(7);

        if (!CheckInWeeks.IsOffered(weekEnding, relationship.AcceptedAt))
        {
            mine.Status = CheckInStatuses.Upcoming;
            mine.WeekEnding = null;
            return mine;
        }

        var clientId = relationship.ClientId!.Value;
        var checkIn = await _checkIns.GetAsync(relationship.TrainerId, clientId, weekEnding);
        mine.Status = StatusOf(checkIn, offered: true, isPast: false);
        mine.Submission = SubmissionOf(checkIn);
        mine.Stats = checkIn is not null
            ? StatsOf(checkIn)
            : await _calculator.ComputeAsync(clientId, weekEnding, relationship.CheckInMacro);
        return mine;
    }

    private async Task<(CheckInOutcome, TrainerCheckInDetailDto?)> BuildDetailAsync(
        TrainerClient relationship, DateOnly? requested)
    {
        var detail = new TrainerCheckInDetailDto
        {
            CheckInDay = relationship.CheckInDay,
            Macro = relationship.CheckInMacro,
            Questions = await QuestionsOfAsync(relationship),
            HasCustomQuestions = relationship.CheckInQuestionsJson is not null,
        };
        var clientId = relationship.ClientId!.Value;
        var day = relationship.CheckInDay;
        // The week the server's date is in, and the latest one any client can be in: a client
        // a day ahead of UTC is already in the next week, and Submit accepts it from them.
        var current = day is int d ? CheckInWeeks.WeekEndingOnOrBefore(ServerToday, d) : (DateOnly?)null;
        var latest = day is int l ? CheckInWeeks.LatestOpenWeekEnding(ServerToday, l) : (DateOnly?)null;

        // With check-ins off there is no current week, but an answered one can still be
        // opened by its date: turning check-ins off hides nothing already written. Nor does
        // moving the check-in day, so a week with a check-in opens whatever day it is on.
        var weekEnding = requested ?? current;
        if (weekEnding is not DateOnly week) return (CheckInOutcome.Ok, detail);

        var checkIn = await _checkIns.GetAsync(relationship.TrainerId, clientId, week);
        var offered = CheckInWeeks.IsOffered(week, relationship.AcceptedAt);
        if (checkIn is null)
        {
            if (latest is DateOnly open && week > open) return (CheckInOutcome.WeekNotOpen, null);
            // Nothing written, and a week that was never the client's to answer: before they
            // joined, with check-ins off, or ending on a day that isn't their check-in day.
            if (day is null || CheckInWeeks.IsoWeekday(week) != day || !offered)
            {
                return requested is null ? (CheckInOutcome.Ok, detail) : (CheckInOutcome.NoCheckIn, null);
            }
        }

        detail.WeekEnding = week;
        detail.Status = StatusOf(checkIn, offered, isPast: current is DateOnly c && week < c);
        detail.Submission = SubmissionOf(checkIn);
        detail.Stats = checkIn is not null
            ? StatsOf(checkIn)
            : await _calculator.ComputeAsync(clientId, week, relationship.CheckInMacro);

        // Stepping lands on the client's check-in day, also from a week answered on an
        // earlier one.
        var previous = day is int p ? CheckInWeeks.WeekEndingOnOrBefore(week.AddDays(-1), p) : week.AddDays(-7);
        if (CheckInWeeks.IsOffered(previous, relationship.AcceptedAt)) detail.PreviousWeekEnding = previous;
        if (day is int n && current is DateOnly now && latest is DateOnly last)
        {
            var next = CheckInWeeks.WeekEndingOnOrBefore(week.AddDays(7), n);
            // The week after the server's is offered only once a client ahead of it answered.
            if (next <= now
                || (next <= last && await _checkIns.GetAsync(relationship.TrainerId, clientId, next) is not null))
            {
                detail.NextWeekEnding = next;
            }
        }
        return (CheckInOutcome.Ok, detail);
    }

    private static string StatusOf(WeeklyCheckIn? checkIn, bool offered, bool isPast) => checkIn switch
    {
        { ReviewedAt: not null } => CheckInStatuses.Reviewed,
        not null => CheckInStatuses.Submitted,
        null when !offered => CheckInStatuses.Upcoming,
        null when isPast => CheckInStatuses.Missed,
        null => CheckInStatuses.Due,
    };

    /// <summary>The questions the client is asked now.</summary>
    private async Task<List<CheckInQuestionDto>> QuestionsOfAsync(TrainerClient relationship) =>
        relationship.CheckInQuestionsJson is not null
            ? CheckInQuestions.Resolve(relationship.CheckInQuestionsJson, null)
            : CheckInQuestions.Resolve(null, await _checkIns.GetStandardQuestionsJsonAsync(relationship.TrainerId));

    /// <summary>The request's answers, each frozen beside its question.</summary>
    private async Task<(CheckInOutcome, List<CheckInAnswerDto>)> AnswersOfAsync(
        TrainerClient relationship, SubmitCheckInRequestDto request)
    {
        // An app from before custom questions asked the built-in three, whatever the trainer
        // has set since, so that is what its answers are stored against.
        if (request.Answers is not { } given)
        {
            return request.Energy is null || request.Sleep is null
                ? (CheckInOutcome.InvalidAnswers, [])
                : (CheckInOutcome.Ok, CheckInQuestions.Legacy(request.Energy, request.Sleep, request.Note));
        }

        var byId = given.GroupBy(a => a.QuestionId).ToDictionary(g => g.Key, g => g.ToList());
        if (byId.Values.Any(g => g.Count > 1)) return (CheckInOutcome.InvalidAnswers, []);
        var questions = await QuestionsOfAsync(relationship);
        if (!questions.Select(q => q.Id!).ToHashSet().SetEquals(byId.Keys)) return (CheckInOutcome.QuestionsChanged, []);

        var answers = questions.Select(q => CheckInQuestions.Answer(q, byId[q.Id!][0])).ToList();
        return answers.Any(a => a is null)
            ? (CheckInOutcome.InvalidAnswers, [])
            : (CheckInOutcome.Ok, answers.Select(a => a!).ToList());
    }

    private static CheckInSubmissionDto? SubmissionOf(WeeklyCheckIn? checkIn)
    {
        if (checkIn is null) return null;
        var answers = checkIn.AnswersJson is null
            ? CheckInQuestions.Legacy(checkIn.Energy, checkIn.Sleep, checkIn.Note)
            : JsonSerializer.Deserialize<List<CheckInAnswerDto>>(checkIn.AnswersJson, Json) ?? [];
        CheckInAnswerDto? BuiltIn(string key) => answers.FirstOrDefault(a => a.Question.BuiltIn == key);
        return new CheckInSubmissionDto
        {
            Answers = answers,
            Energy = BuiltIn(CheckInQuestions.Energy)?.Rating,
            Sleep = BuiltIn(CheckInQuestions.Sleep)?.Rating,
            Note = BuiltIn(CheckInQuestions.Note)?.Text,
            SubmittedAt = checkIn.SubmittedAt,
            ReviewedAt = checkIn.ReviewedAt,
        };
    }

    private static CheckInWeekStatsDto StatsOf(WeeklyCheckIn checkIn) =>
        JsonSerializer.Deserialize<CheckInWeekStatsDto>(checkIn.StatsJson, Json) ?? new CheckInWeekStatsDto();

    private static string NameOf(User? user) =>
        user is null ? string.Empty : $"{user.FirstName} {user.LastName}".Trim();
}
