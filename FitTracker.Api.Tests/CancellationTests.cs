using FitTracker.Api.Controllers;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Primitives;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>The "Verträge hier kündigen" page's endpoint (§312k BGB): a declaration is recorded
/// with the operator before anything says it arrived, and the consumer gets a confirmation.
/// See docs/legal-compliance-eu-de.md §20.</summary>
public class CancellationTests
{
    private const string Operator = "owner@example.com";

    private sealed class Mailbox : IEmailService
    {
        public List<(string To, string Subject, string Body)> Sent { get; } = [];
        public HashSet<string> Failing { get; init; } = [];

        public Task SendPasswordResetEmailAsync(string toEmail, string resetLink) => Task.CompletedTask;

        public Task SendTextAsync(string toEmail, string subject, string body)
        {
            if (Failing.Contains(toEmail)) throw new InvalidOperationException("mail is down");
            Sent.Add((toEmail, subject, body));
            return Task.CompletedTask;
        }
    }

    private static Dictionary<string, StringValues> Valid(string lang = "de") => new()
    {
        ["lang"] = lang,
        ["kind"] = "ordinary",
        ["name"] = "Lena Hoffmann",
        ["account"] = "lena@example.com",
        ["email"] = "lena@example.com",
        ["effective"] = "",
        ["reason"] = "",
    };

    private static async Task<ContentResult> Submit(Mailbox mail, Dictionary<string, StringValues> fields, string? notify = Operator,
        CancellationConfirmationLimiter? confirmations = null)
    {
        var context = new DefaultHttpContext();
        context.Request.ContentType = "application/x-www-form-urlencoded";
        context.Request.Form = new FormCollection(fields);
        var config = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?> { ["Cancellation:NotifyEmail"] = notify })
            .Build();
        var controller = new CancellationController(mail, config, NullLogger<CancellationController>.Instance)
        {
            ControllerContext = new ControllerContext { HttpContext = context },
        };
        return Assert.IsType<ContentResult>(await controller.Declare(confirmations ?? new()));
    }

    [Fact]
    public async Task A_declaration_is_recorded_with_the_operator_first_and_confirmed_to_the_consumer()
    {
        var mail = new Mailbox();

        var page = await Submit(mail, Valid());

        Assert.Equal(200, page.StatusCode);
        Assert.Equal([Operator, "lena@example.com"], mail.Sent.Select(m => m.To));
        Assert.Contains("ordentliche Kündigung", mail.Sent[0].Body);
        Assert.Contains("nächstmöglichen Zeitpunkt", mail.Sent[0].Body);
        Assert.Contains("Lena Hoffmann", mail.Sent[1].Body);
        Assert.Contains("Kündigung eingegangen", page.Content);
    }

    [Fact]
    public async Task Nothing_is_said_to_have_arrived_when_it_could_not_be_recorded()
    {
        var mail = new Mailbox { Failing = [Operator] };

        var page = await Submit(mail, Valid());

        Assert.Equal(503, page.StatusCode);
        Assert.Empty(mail.Sent); // no confirmation for a declaration nobody holds
    }

    [Fact]
    public async Task Without_an_address_to_record_at_nothing_is_said_to_have_arrived()
    {
        var page = await Submit(new Mailbox(), Valid(), notify: null);

        Assert.Equal(503, page.StatusCode);
    }

    [Fact]
    public async Task A_failed_confirmation_still_counts_as_received_and_says_so()
    {
        var mail = new Mailbox { Failing = ["lena@example.com"] };

        var page = await Submit(mail, Valid("en"));

        Assert.Equal(200, page.StatusCode);
        Assert.Single(mail.Sent);
        Assert.Contains("couldn't send the confirmation email", page.Content);
    }

    [Theory]
    [InlineData("name", "")]
    [InlineData("account", "")]
    [InlineData("email", "not-an-address")]
    [InlineData("kind", "")]
    [InlineData("effective", "next week")]
    public async Task Missing_or_malformed_details_send_nothing(string field, string value)
    {
        var mail = new Mailbox();
        var fields = Valid();
        fields[field] = value;

        var page = await Submit(mail, fields);

        Assert.Equal(400, page.StatusCode);
        Assert.Empty(mail.Sent);
    }

    [Fact]
    public async Task An_extraordinary_cancellation_needs_a_reason()
    {
        var mail = new Mailbox();
        var fields = Valid();
        fields["kind"] = "extraordinary";

        Assert.Equal(400, (await Submit(mail, fields)).StatusCode);

        fields["reason"] = "Moved abroad";
        Assert.Equal(200, (await Submit(mail, fields)).StatusCode);
        Assert.Contains("Grund: Moved abroad", mail.Sent[0].Body);
    }

    [Fact]
    public async Task What_the_consumer_typed_is_escaped_on_the_page()
    {
        var fields = Valid();
        fields["name"] = "<script>alert(1)</script>";

        var page = await Submit(new Mailbox(), fields);

        Assert.DoesNotContain("<script>", page.Content);
        Assert.Contains("&lt;script&gt;", page.Content);
    }

    [Fact]
    public async Task A_chosen_end_date_is_recorded()
    {
        var mail = new Mailbox();
        var fields = Valid();
        fields["effective"] = "2026-12-31";

        await Submit(mail, fields);

        Assert.Contains("Beenden zum: 31.12.2026", mail.Sent[0].Body);
    }

    [Fact]
    public async Task A_filled_honeypot_is_recorded_but_emails_nobody_else()
    {
        var mail = new Mailbox();
        var fields = Valid("en");
        fields["website"] = "https://spam.example";

        var page = await Submit(mail, fields);

        Assert.Equal(200, page.StatusCode);
        Assert.Equal([Operator], mail.Sent.Select(m => m.To));
        Assert.Contains("Verstecktes Feld", mail.Sent[0].Body);
        Assert.Contains("couldn't send the confirmation email", page.Content);
    }

    [Fact]
    public async Task An_address_gets_three_confirmations_a_day_and_every_declaration_is_still_recorded()
    {
        var mail = new Mailbox();
        var confirmations = new CancellationConfirmationLimiter();
        var fields = Valid("en");
        fields["email"] = "Victim@Example.com";

        for (var i = 0; i < 3; i++) await Submit(mail, fields, confirmations: confirmations);
        fields["email"] = "victim@example.com"; // the same mailbox, however it is spelt
        var fourth = await Submit(mail, fields, confirmations: confirmations);

        Assert.Equal(4, mail.Sent.Count(m => m.To == Operator));
        Assert.Equal(3, mail.Sent.Count(m => m.To != Operator));
        Assert.Contains("Tageslimit", mail.Sent[^1].Body);
        Assert.Equal(200, fourth.StatusCode);
        Assert.Contains("couldn't send the confirmation email", fourth.Content);
    }

    [Fact]
    public async Task The_confirmation_says_where_its_text_came_from()
    {
        var mail = new Mailbox();

        await Submit(mail, Valid("en"));

        Assert.Contains("repeats what was typed into the cancellation form", mail.Sent[1].Body);
    }
}
