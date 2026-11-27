using FitTracker.Api.DTOs;
using FitTracker.Api.Models;
using FitTracker.Api.Repositories.Interfaces;
using FitTracker.Api.Services.Interfaces;
using Microsoft.Extensions.Caching.Memory;
using Stripe;
using Stripe.Checkout;

namespace FitTracker.Api.Services;

public class TrainerLicenceService(
    ITrainerLicenceRepository licences,
    ITrainerClientRepository clients,
    LicencePlanCatalog catalog,
    LicenceStateMachine stateMachine,
    IConfiguration configuration,
    IMemoryCache cache,
    ILogger<TrainerLicenceService> logger) : ITrainerLicenceService
{
    private readonly ITrainerLicenceRepository _licences = licences;
    private readonly ITrainerClientRepository _clients = clients;
    private readonly LicencePlanCatalog _catalog = catalog;
    private readonly LicenceStateMachine _stateMachine = stateMachine;
    private readonly IConfiguration _configuration = configuration;
    private readonly IMemoryCache _cache = cache;
    private readonly ILogger<TrainerLicenceService> _logger = logger;

    public async Task<TrainerLicenceDto?> GetMineAsync(Guid trainerId)
    {
        var licence = await _licences.GetByTrainerAsync(trainerId);
        if (licence == null) return null;

        var seatsUsed = await _clients.CountSeatsUsedAsync(trainerId);
        return TrainerLicenceDto.From(licence, seatsUsed);
    }

    public async Task<bool> IsTrainerAsync(Guid userId) =>
        await _licences.GetByTrainerAsync(userId) != null;

    public async Task<string?> CreateCheckoutSessionAsync(Guid trainerId, LicenceTier tier)
    {
        if (!LicencePlanCatalog.PurchasableTiers.Contains(tier)) return null;

        var priceId = _catalog.PriceFor(tier);
        if (string.IsNullOrWhiteSpace(priceId)) return null;

        // Only an existing trainer can buy an upgrade. This used to be a
        // get-or-create, which meant starting checkout would mint a licence for
        // anyone who asked — the same provisioning-on-read hole by another route.
        var licence = await _licences.GetByTrainerAsync(trainerId);
        if (licence == null) return null;

        var customerId = licence.StripeCustomerId ?? await CreateCustomerAsync(licence, trainerId);
        var collectTax = _configuration.GetValue("Stripe:CollectTax", false);

        // On every checkout, not only at creation, so a customer made earlier, or before the
        // tax setting changed, gets the footer that is true now.
        await new CustomerService().UpdateAsync(customerId, InvoiceFooter(collectTax));

        var options = CheckoutOptions(customerId, trainerId, priceId, WebOrigin(),
            collectTax, offerTrial: !licence.HasUsedTrial);

        var session = await new SessionService().CreateAsync(options);
        return session.Url;
    }

    public async Task<IReadOnlyList<PlanPriceDto>> GetPricesAsync()
    {
        // Prices live in Stripe so they can be retuned without a deploy; an hour's cache keeps
        // the plan screen off Stripe's API without making a retune wait for a restart.
        if (_cache.TryGetValue(PricesCacheKey, out IReadOnlyList<PlanPriceDto>? cached)) return cached!;

        var prices = new List<PlanPriceDto>();
        var complete = true;
        foreach (var tier in LicencePlanCatalog.PurchasableTiers)
        {
            var priceId = _catalog.PriceFor(tier);
            if (string.IsNullOrWhiteSpace(priceId)) continue;
            try
            {
                var price = await new PriceService().GetAsync(priceId);
                if (price.UnitAmount is { } amount && price.Recurring is { } recurring)
                {
                    prices.Add(new PlanPriceDto(
                        tier.ToString(), amount, price.Currency, recurring.Interval, recurring.IntervalCount));
                }
            }
            catch (StripeException ex)
            {
                complete = false;
                _logger.LogWarning(ex, "Could not read the Stripe price for {Tier}.", tier);
            }
        }

        // A failed read is asked again on the next load rather than hidden for the hour.
        if (complete) _cache.Set(PricesCacheKey, (IReadOnlyList<PlanPriceDto>)prices, TimeSpan.FromHours(1));
        return prices;
    }

    private const string PricesCacheKey = "stripe-plan-prices";

    public async Task<string?> CreatePortalSessionAsync(Guid trainerId)
    {
        var licence = await _licences.GetByTrainerAsync(trainerId);
        if (licence?.StripeCustomerId == null) return null;

        var session = await new Stripe.BillingPortal.SessionService().CreateAsync(
            new Stripe.BillingPortal.SessionCreateOptions
            {
                Customer = licence.StripeCustomerId,
                ReturnUrl = $"{WebOrigin()}/#/trainer/licence",
            });
        return session.Url;
    }

    public async Task HandleWebhookAsync(string payload, string signatureHeader)
    {
        var secret = _configuration["Stripe:WebhookSecret"];
        if (string.IsNullOrWhiteSpace(secret))
        {
            throw new InvalidOperationException("Stripe:WebhookSecret is not configured.");
        }

        // Throws StripeException on a bad signature. Anyone can POST to this
        // endpoint, so the signature is the only thing establishing that a
        // payload actually came from Stripe.
        var stripeEvent = EventUtility.ConstructEvent(payload, signatureHeader, secret);

        var snapshot = await ToSnapshotAsync(stripeEvent);
        if (snapshot == null)
        {
            _logger.LogDebug("Ignoring unhandled Stripe event {Type}", stripeEvent.Type);
            return;
        }

        var licence = await _licences.GetBySubscriptionAsync(snapshot.SubscriptionId)
                   ?? await _licences.GetByCustomerAsync(snapshot.CustomerId);

        if (licence == null)
        {
            // A subscription we can't attribute. Worth shouting about: it means
            // a trainer has paid and isn't getting what they bought.
            _logger.LogWarning(
                "Stripe subscription {Subscription} (customer {Customer}) matched no licence",
                snapshot.SubscriptionId, snapshot.CustomerId);
            return;
        }

        if (_stateMachine.Apply(licence, snapshot))
        {
            await _licences.SaveAsync(licence);
        }
    }

    /// <summary>Extracts the fields we act on from the events we handle, or null
    /// for an event type we don't care about.</summary>
    private async Task<SubscriptionSnapshot?> ToSnapshotAsync(Event stripeEvent)
    {
        var subscription = stripeEvent.Data.Object as Subscription;

        if (subscription == null && stripeEvent.Data.Object is Session session)
        {
            // checkout.session.completed carries the subscription by id only.
            if (string.IsNullOrWhiteSpace(session.SubscriptionId)) return null;
            subscription = await new SubscriptionService().GetAsync(session.SubscriptionId);
        }

        if (subscription == null && stripeEvent.Data.Object is Invoice invoice)
        {
            var subscriptionId = invoice.Parent?.SubscriptionDetails?.SubscriptionId;
            if (string.IsNullOrWhiteSpace(subscriptionId)) return null;
            subscription = await new SubscriptionService().GetAsync(subscriptionId);
        }

        if (subscription == null) return null;

        var item = subscription.Items?.Data?.FirstOrDefault();

        return new SubscriptionSnapshot(
            SubscriptionId: subscription.Id,
            CustomerId: subscription.CustomerId,
            PriceId: item?.Price?.Id,
            StripeStatus: subscription.Status,
            // current_period_end moved onto the subscription *item* in recent
            // Stripe API versions; read it from there.
            CurrentPeriodEnd: item?.CurrentPeriodEnd,
            EventTime: stripeEvent.Created);
    }

    private async Task<string> CreateCustomerAsync(TrainerLicence licence, Guid trainerId)
    {
        var customer = await new CustomerService().CreateAsync(new CustomerCreateOptions
        {
            Metadata = new Dictionary<string, string> { ["trainerId"] = trainerId.ToString() },
        });
        licence.StripeCustomerId = customer.Id;
        await _licences.SaveAsync(licence);
        return customer.Id;
    }

    /// <summary>Where to send the trainer back to after Checkout. Reuses the
    /// configured web origin so there's one place that knows the console's URL.</summary>
    /// <summary>The note a Kleinunternehmer's invoice must carry (§19 UStG): why it shows no VAT.</summary>
    public const string SmallBusinessNote = "Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.";

    /// <summary>The customer's invoice footer, which Stripe prints on every invoice of their
    /// subscription. The §19 note exactly while no VAT is collected; cleared ("") once it is,
    /// because a VAT invoice carrying it would be wrong (docs/legal-compliance-eu-de.md §8c).</summary>
    public static CustomerUpdateOptions InvoiceFooter(bool collectTax) => new()
    {
        InvoiceSettings = new CustomerInvoiceSettingsOptions { Footer = collectTax ? "" : SmallBusinessNote },
    };

    /// <summary>The Checkout request for one trainer's purchase. Separate so a test can read
    /// what is sent: who sells, how tax is handled and whether a card is taken are legal and
    /// billing decisions that no Stripe call in the test suite would otherwise show.</summary>
    public static SessionCreateOptions CheckoutOptions(
        string customerId, Guid trainerId, string priceId, string webOrigin, bool collectTax, bool offerTrial)
    {
        var options = new SessionCreateOptions
        {
            Mode = "subscription",
            Customer = customerId,
            // Correlates the completed session back to our trainer even if the
            // customer record is somehow out of step.
            ClientReferenceId = trainerId.ToString(),
            LineItems = [new SessionLineItemOptions { Price = priceId, Quantity = 1 }],
            SuccessUrl = $"{webOrigin}/#/trainer/licence?checkout=success",
            CancelUrl = $"{webOrigin}/#/trainer/licence?checkout=cancelled",
            // The address decides which VAT applies, and a business's VAT id turns an EU sale
            // abroad into reverse charge (docs/legal-compliance-eu-de.md §8c). Both are saved to
            // the existing customer, which Stripe requires before it collects either.
            BillingAddressCollection = "required",
            TaxIdCollection = new SessionTaxIdCollectionOptions { Enabled = true },
            CustomerUpdate = new SessionCustomerUpdateOptions { Address = "auto", Name = "auto" },
            // Off until Stripe Tax is set up in the dashboard (and never for a §19 UStG small
            // business): with it on and no tax registration, Stripe refuses every checkout.
            AutomaticTax = new SessionAutomaticTaxOptions
            {
                Enabled = collectTax,
            },
            // ForgeForm is the seller of trainer plans (docs/legal-compliance-eu-de.md §8c), so
            // Stripe's Managed Payments, where Stripe sells and handles the tax, is refused per
            // request. An account that has it on by default otherwise refuses every checkout
            // ("automatic_tax[enabled] must be true when Managed Payments is enabled").
            ManagedPayments = new SessionManagedPaymentsOptions { Enabled = false },
        };

        if (offerTrial)
        {
            options.SubscriptionData = new SessionSubscriptionDataOptions
            {
                TrialPeriodDays = TrialDays,
            };
            // A card is required for the trial. A cardless trial would just be
            // the free-Pro loophole again on a 14-day reset: make an account,
            // start a trial, take the Pro, walk away, repeat.
            options.PaymentMethodCollection = "always";
        }

        return options;
    }

    private string WebOrigin() =>
        _configuration.GetSection("Cors:AllowedOrigins").Get<string[]>()?.FirstOrDefault()?.TrimEnd('/')
        ?? "http://localhost:5000";

    private const int TrialDays = 14;
}
