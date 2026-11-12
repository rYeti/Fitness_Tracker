using FitTracker.Api.Services;
using Newtonsoft.Json;
using Xunit;

namespace FitTracker.Api.Tests;

/// <summary>
/// What the trainer-plan Checkout request says, by the field names Stripe receives. Who sells and how tax is handled are legal decisions (docs/legal-compliance-eu-de.md
/// §8c), and no test here talks to Stripe, so this is the only place they can fail.
/// </summary>
public class TrainerCheckoutOptionsTests
{
    // Stripe.net names each field for the wire with the same JsonProperty attributes it encodes
    // the form from, so this reads the names Stripe receives, not the C# property names.
    private static string Sent(bool collectTax = false, bool offerTrial = true) =>
        JsonConvert.SerializeObject(TrainerLicenceService.CheckoutOptions(
            "cus_123", Guid.NewGuid(), "price_solo", "https://app.forgeform.de", collectTax, offerTrial),
            new JsonSerializerSettings { NullValueHandling = NullValueHandling.Ignore });

    [Fact]
    public void ForgeForm_sells_so_managed_payments_is_refused_on_every_checkout()
    {
        // An account with Managed Payments on by default refused every checkout while this was
        // left to the dashboard: it requires automatic tax, which stays off until Stripe Tax is set up.
        Assert.Contains("\"managed_payments\":{\"enabled\":false}", Sent());
        Assert.Contains("\"managed_payments\":{\"enabled\":false}", Sent(collectTax: true));
    }

    [Fact]
    public void Tax_is_collected_only_when_configured()
    {
        Assert.Contains("\"automatic_tax\":{\"enabled\":false}", Sent(collectTax: false));
        Assert.Contains("\"automatic_tax\":{\"enabled\":true}", Sent(collectTax: true));
    }

    [Fact]
    public void A_trial_always_takes_a_card()
    {
        Assert.Contains("\"payment_method_collection\":\"always\"", Sent(offerTrial: true));
        Assert.DoesNotContain("trial_period_days", Sent(offerTrial: false));
    }

    [Fact]
    public void A_small_business_invoice_says_why_it_shows_no_VAT_and_a_VAT_invoice_does_not()
    {
        string Footer(bool collectTax) =>
            JsonConvert.SerializeObject(TrainerLicenceService.InvoiceFooter(collectTax),
                new JsonSerializerSettings { NullValueHandling = NullValueHandling.Ignore });

        Assert.Contains("\"invoice_settings\":{\"footer\":\"Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.\"}", Footer(collectTax: false));
        Assert.Contains("\"invoice_settings\":{\"footer\":\"\"}", Footer(collectTax: true));
    }
}
