using System.Globalization;
using System.Net;
using FitTracker.Api.Services.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using MimeKit;

namespace FitTracker.Api.Controllers;

/// <summary>
/// Receives the declaration from the website's "Verträge hier kündigen" page (§312k BGB):
/// a plain HTML form, posted without a script, answered with an HTML page. It records the
/// declaration by emailing it to the operator, then emails the consumer the confirmation
/// §312k(4) requires. It cancels nothing by itself: the page is public, so anyone who knows
/// a customer's email could fill it in; the operator cancels in RevenueCat.
/// Not an <c>[ApiController]</c>: its automatic 400 is JSON, and this answers a browser.
/// See docs/legal-compliance-eu-de.md §20.
/// </summary>
[Route("api/cancellation")]
// A browser posts here: a bodiless 415 or 429 stays bodiless rather than turning into JSON.
[SkipStatusCodePages]
[AllowAnonymous]
public class CancellationController(
    IEmailService email,
    IConfiguration configuration,
    ILogger<CancellationController> logger) : ControllerBase
{
    private const string Website = "https://forgeform.de";

    [HttpPost]
    [EnableRateLimiting("cancellation")]
    public async Task<IActionResult> Declare([FromServices] CancellationConfirmationLimiter confirmations)
    {
        if (!Request.HasFormContentType) return StatusCode(StatusCodes.Status415UnsupportedMediaType);
        var form = await Request.ReadFormAsync();
        var de = form["lang"] == "de";
        var t = de ? Texts.De : Texts.En;

        string Field(string key) => form[key].ToString().Trim();
        var name = Field("name");
        var account = Field("account");
        var address = Field("email");
        var kind = Field("kind");
        var reason = Field("reason");
        var effective = Field("effective");
        // A field the page hides from people (and from screen readers); a script filling every
        // input fills it too. Such a declaration is still recorded, but nobody is emailed.
        var automated = Field("website").Length > 0;

        var errors = new List<string>();
        if (name.Length is 0 or > 200) errors.Add(t.NameError);
        if (account.Length is 0 or > 200) errors.Add(t.AccountError);
        if (address.Length > 254 || address.Contains('\n') || address.Contains('\r')
            || !MailboxAddress.TryParse(address, out var mailbox) || !mailbox.Address.Contains('@'))
        {
            errors.Add(t.EmailError);
        }
        if (kind is not ("ordinary" or "extraordinary")) errors.Add(t.KindError);
        if (kind == "extraordinary" && reason.Length == 0) errors.Add(t.ReasonError);
        if (reason.Length > 2000) errors.Add(t.ReasonTooLong);
        DateOnly? on = null;
        if (effective.Length > 0)
        {
            if (DateOnly.TryParseExact(effective, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var day))
                on = day;
            else
                errors.Add(t.DateError);
        }
        if (errors.Count > 0)
        {
            return Page(de, t.ErrorTitle, StatusCodes.Status400BadRequest,
                $"<p>{t.ErrorIntro}</p><ul>{string.Concat(errors.Select(e => $"<li>{e}</li>"))}</ul>" +
                $"<p><a href=\"{BackLink(de)}\">{t.Back}</a></p>");
        }

        var operatorAddress = configuration["Cancellation:NotifyEmail"] ?? configuration["Gmail:From"];
        var receivedAt = DateTime.UtcNow;
        var record = Record(t, receivedAt, kind, reason, on, name, account, address);
        // §312k(4) requires the confirmation, with the declaration's content, at the address the
        // consumer gave, so the content stays. What stops the form mailing strangers is that an
        // address gets at most a few a day, and a filled honeypot gets none. FF-SEC-004.
        var mayConfirm = !automated && confirmations.TryAcquire(MailboxAddress.Parse(address).Address.ToLowerInvariant());

        // First the operator's copy: it is the record that the declaration arrived. If it can't
        // be sent, nothing was received, and the page must not say otherwise.
        try
        {
            if (string.IsNullOrWhiteSpace(operatorAddress)) throw new InvalidOperationException("No address to record cancellations at.");
            var note = mayConfirm ? ""
                : automated ? "\n\nVerstecktes Feld ausgefüllt (vermutlich automatisiert): keine Bestätigung an die angegebene Adresse gesendet."
                : "\n\nTageslimit für Bestätigungen an diese Adresse erreicht: keine Bestätigung gesendet.";
            await email.SendTextAsync(operatorAddress, $"Kündigung über die Website, {receivedAt:yyyy-MM-dd HH:mm} UTC", record + note);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "A cancellation declaration could not be recorded.");
            return Page(de, t.FailedTitle, StatusCodes.Status503ServiceUnavailable,
                $"<p>{t.FailedBody}</p><p><a href=\"{BackLink(de)}\">{t.Back}</a></p>");
        }
        logger.LogInformation("Cancellation declaration received at {ReceivedAt:o}.", receivedAt);

        // Then the consumer's confirmation, the "Bestätigung in Textform" of §312k(4).
        var confirmed = mayConfirm;
        if (mayConfirm)
        {
            try
            {
                await email.SendTextAsync(address, t.ConfirmationSubject, $"{t.ConfirmationIntro}\n\n{record}\n\n{t.ConfirmationOutro}");
            }
            catch (Exception ex)
            {
                confirmed = false;
                logger.LogError(ex, "A cancellation was recorded, but its confirmation email could not be sent.");
            }
        }

        return Page(de, t.ReceivedTitle, StatusCodes.Status200OK,
            $"<p>{(confirmed ? t.ReceivedBody : t.ReceivedNoEmail)}</p>" +
            $"<pre>{WebUtility.HtmlEncode(record)}</pre>" +
            $"<p><a href=\"{Website}{(de ? "/de/" : "/")}\">{t.Home}</a></p>");
    }

    private static string BackLink(bool de) => de ? $"{Website}/de/kuendigen" : $"{Website}/cancel";

    private static string Record(Texts t, DateTime receivedAt, string kind, string reason, DateOnly? on,
        string name, string account, string address)
    {
        var lines = new List<string>
        {
            $"{t.ReceivedAt}: {When(receivedAt, t)}",
            $"{t.Contract}: {t.ContractName}",
            $"{t.Kind}: {(kind == "ordinary" ? t.Ordinary : t.Extraordinary)}",
        };
        if (reason.Length > 0) lines.Add($"{t.Reason}: {reason}");
        lines.Add($"{t.Effective}: {(on == null ? t.Earliest : on.Value.ToString(t.DateFormat, CultureInfo.InvariantCulture))}");
        lines.Add($"{t.Name}: {name}");
        lines.Add($"{t.Account}: {account}");
        lines.Add($"{t.ConfirmTo}: {address}");
        return string.Join("\n", lines);
    }

    /// <summary>Berlin wall-clock time beside the UTC instant: the consumer reads the first, the
    /// record keeps the second. A host without time zone data shows UTC alone.</summary>
    private static string When(DateTime utc, Texts t)
    {
        var instant = $"{utc:yyyy-MM-dd HH:mm:ss} UTC";
        try
        {
            var berlin = TimeZoneInfo.ConvertTimeFromUtc(utc, TimeZoneInfo.FindSystemTimeZoneById("Europe/Berlin"));
            return $"{berlin.ToString(t.DateFormat + " HH:mm", CultureInfo.InvariantCulture)} {t.BerlinTime} ({instant})";
        }
        catch (TimeZoneNotFoundException)
        {
            return instant;
        }
    }

    private ContentResult Page(bool de, string title, int status, string body)
    {
        Response.Headers.CacheControl = "no-store";
        return new ContentResult
        {
            StatusCode = status,
            ContentType = "text/html; charset=utf-8",
            Content = $$"""
                <!doctype html>
                <html lang="{{(de ? "de" : "en")}}">
                <head>
                <meta charset="utf-8">
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <meta name="robots" content="noindex">
                <title>{{title}}: ForgeForm</title>
                <style>
                  body { margin: 0; padding: 32px 16px; font-family: system-ui, sans-serif; background: #F5F5F5; color: #333; }
                  main { max-width: 640px; margin: 0 auto; }
                  pre { white-space: pre-wrap; background: #fff; padding: 16px; border-radius: 8px; font: inherit; }
                  a { color: #B24B2B; font-weight: 700; }
                </style>
                </head>
                <body><main>
                <h1>{{title}}</h1>
                {{body}}
                </main></body>
                </html>
                """,
        };
    }

    /// <summary>Every string the page and the emails show, in one place per language. None of
    /// them holds user input: that is escaped where it is written into HTML.</summary>
    private sealed record Texts(
        string ErrorTitle, string ErrorIntro, string NameError, string AccountError, string EmailError,
        string KindError, string ReasonError, string ReasonTooLong, string DateError, string Back,
        string FailedTitle, string FailedBody, string ReceivedTitle, string ReceivedBody, string ReceivedNoEmail,
        string Home, string ConfirmationSubject, string ConfirmationIntro, string ConfirmationOutro,
        string ReceivedAt, string BerlinTime, string Contract, string ContractName, string Kind, string Ordinary,
        string Extraordinary, string Reason, string Effective, string Earliest, string Name, string Account,
        string ConfirmTo, string DateFormat)
    {
        public static readonly Texts De = new(
            ErrorTitle: "Bitte prüfe deine Angaben",
            ErrorIntro: "Die Kündigung wurde noch nicht abgeschickt:",
            NameError: "Bitte gib deinen Namen an.",
            AccountError: "Bitte gib die E-Mail-Adresse oder den Benutzernamen deines ForgeForm-Kontos an.",
            EmailError: "Bitte gib eine gültige E-Mail-Adresse für die Bestätigung an.",
            KindError: "Bitte wähle, ob du ordentlich oder außerordentlich kündigst.",
            ReasonError: "Bei einer außerordentlichen Kündigung gib bitte den Grund an.",
            ReasonTooLong: "Der Grund darf höchstens 2.000 Zeichen lang sein.",
            DateError: "Bitte gib das Datum als Kalenderdatum an oder lass das Feld leer.",
            Back: "Zurück zur Kündigung",
            FailedTitle: "Kündigung nicht eingegangen",
            FailedBody: "Wir konnten deine Kündigung gerade nicht entgegennehmen. Bitte versuche es gleich noch einmal oder kündige per E-Mail an die Adresse im Impressum.",
            ReceivedTitle: "Kündigung eingegangen",
            ReceivedBody: "Wir haben deine Kündigung erhalten. Eine Bestätigung mit diesen Angaben haben wir an deine E-Mail-Adresse geschickt.",
            ReceivedNoEmail: "Wir haben deine Kündigung erhalten. Die Bestätigung per E-Mail konnten wir nicht senden; bitte speichere oder drucke diese Seite. Wir melden uns per E-Mail.",
            Home: "Zurück zu ForgeForm",
            ConfirmationSubject: "Deine Kündigung bei ForgeForm ist eingegangen",
            ConfirmationIntro: "Hallo,\n\nwir haben deine Kündigung erhalten:",
            ConfirmationOutro: "Wir bestätigen dir das Vertragsende in einer weiteren E-Mail.\n\nDiese E-Mail wiederholt, was im Kündigungsformular auf forgeform.de eingegeben wurde. ForgeForm fragt per E-Mail nie nach Zahlungsdaten oder Passwörtern. Hast du nicht gekündigt, kannst du diese E-Mail ignorieren.\n\nForgeForm",
            ReceivedAt: "Eingegangen am",
            BerlinTime: "Uhr (deutsche Zeit)",
            Contract: "Vertrag",
            ContractName: "ForgeForm Pro, im Web gekauft",
            Kind: "Art der Kündigung",
            Ordinary: "ordentliche Kündigung",
            Extraordinary: "außerordentliche Kündigung",
            Reason: "Grund",
            Effective: "Beenden zum",
            Earliest: "nächstmöglichen Zeitpunkt",
            Name: "Name",
            Account: "ForgeForm-Konto",
            ConfirmTo: "Bestätigung an",
            DateFormat: "dd.MM.yyyy");

        public static readonly Texts En = new(
            ErrorTitle: "Please check your details",
            ErrorIntro: "The cancellation was not sent yet:",
            NameError: "Please enter your name.",
            AccountError: "Please enter the email address or username of your ForgeForm account.",
            EmailError: "Please enter a valid email address for the confirmation.",
            KindError: "Please choose an ordinary or an extraordinary cancellation.",
            ReasonError: "For an extraordinary cancellation, please give the reason.",
            ReasonTooLong: "The reason can be at most 2,000 characters long.",
            DateError: "Please enter the date as a calendar date, or leave the field empty.",
            Back: "Back to the cancellation",
            FailedTitle: "Cancellation not received",
            FailedBody: "We couldn't receive your cancellation just now. Please try again in a moment, or cancel by email to the address in the legal notice.",
            ReceivedTitle: "Cancellation received",
            ReceivedBody: "We have received your cancellation. We sent a confirmation with these details to your email address.",
            ReceivedNoEmail: "We have received your cancellation. We couldn't send the confirmation email, so please save or print this page. We will get back to you by email.",
            Home: "Back to ForgeForm",
            ConfirmationSubject: "We received your ForgeForm cancellation",
            ConfirmationIntro: "Hello,\n\nwe have received your cancellation:",
            ConfirmationOutro: "We will confirm when the contract ends in a separate email.\n\nThis email repeats what was typed into the cancellation form on forgeform.de. ForgeForm never asks for payment details or passwords by email. If you didn't cancel, you can ignore this email.\n\nForgeForm",
            ReceivedAt: "Received",
            BerlinTime: "German time",
            Contract: "Contract",
            ContractName: "ForgeForm Pro, bought on the web",
            Kind: "Type",
            Ordinary: "ordinary cancellation",
            Extraordinary: "extraordinary cancellation",
            Reason: "Reason",
            Effective: "End on",
            Earliest: "the earliest possible date",
            Name: "Name",
            Account: "ForgeForm account",
            ConfirmTo: "Confirmation to",
            DateFormat: "dd.MM.yyyy");
    }
}
