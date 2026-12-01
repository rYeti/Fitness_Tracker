# Selling Pro in the web app

> **Note (2026-11-16):** `web_checkout_dialog_test` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

Until this change ForgeForm Pro could be bought in one place: Google Play,
inside the Android app. The web app, which is all an iPhone owner has
(`docs/iphone-web-app.md`), could *show* Pro but not *sell* it: "Upgrade" opened
a dialog saying Pro is sold in the Android app. This document explains how the
web app learns that someone has Pro, how it now sells it, what account deletion
has to do differently once something is billed outside a store, and what has to
happen outside the code before the first euro is taken.

## 1. How the web knows someone has Pro

`AccessProvider.hasPremiumAccess` is the OR of three flags, and only one of them
can be read in a browser:

| Flag | Comes from | In a browser |
|---|---|---|
| `isPremium` | the store SDK (`purchases_flutter`) on the device | never: the SDK's script is refused by the CSP and its calls never complete (CLAUDE.md, "Web support") |
| `proFromLicence` | the server: the user's trainer holds a paid licence | yes |
| `proFromStore` | the server: a RevenueCat entitlement the API recorded from RevenueCat's webhook (`RevenueCatService`, `RevenueCatSubscription`) | yes |

The third flag is what makes this change small. The webhook handler doesn't ask
*which store* a purchase came from; it acts on any event carrying the
`ForgeForm Pro` entitlement (`RevenueCatService.ParseAsync`). So a purchase
RevenueCat records from anywhere, Google Play or its own web checkout, lands in
the same table and turns `proFromStore` on for that account on every device. The
web app needed no new way of *knowing*; it needed a way of *buying*.

## 2. Which route, and what it makes ForgeForm

RevenueCat offers three billing engines for the web: its own (RevenueCat
Billing, with Stripe as the payment gateway), Stripe Billing, and Paddle as
merchant of record. The choice made here is **RevenueCat Billing with Stripe**,
at the same price as Google Play.

That choice decides who the seller is. Paddle would have been the seller of
record and carried VAT and the consumer-contract duties itself. With RevenueCat
Billing, **ForgeForm is the seller**, exactly as for trainer plans through Stripe,
and every duty `docs/legal-compliance-eu-de.md` §8b lists for a consumer sale
applies, without the B2B escape that section recommends for trainers, because a
solo Pro buyer is a consumer by definition. §6 below is that list, as launch
blockers. The cost per sale is lower than Paddle's; the price is the legal work.

## 3. The purchase link

RevenueCat's **Web Purchase Links** are a hosted checkout: a page on
`pay.rev.cat` that lists the offering's packages, takes the payment through
ForgeForm's Stripe account, and records the purchase in RevenueCat. Nothing of
RevenueCat's runs inside the web app, so the CSP and the "no third party before
consent" rule are untouched: the user leaves for RevenueCat's page by pressing a
button.

A link for an identified customer is the dashboard's URL template with the
customer's **app user id** appended, URL-encoded; without one, RevenueCat answers
404. That id is the whole correctness of the feature. The Android app logs in to
RevenueCat with the account's id (`Purchases.logIn(userId)` in
`AccessProvider`), the webhook resolves events by it, and account deletion finds
the customer by it. A web purchase made under any other id would be a paying
customer RevenueCat can't connect to an account.

So the link is built on the server, from the caller's token:
`GET api/revenuecat/web-purchase-link` (`RevenueCatEntitlementController`)
returns `{ url }` with `RevenueCat:WebPurchaseLink` plus `/` plus the caller's id.
Two things follow from building it there:

- The app never chooses the id, so it can't get it wrong (a username, a cached
  id from another account).
- **404 means the web sells nothing.** With `RevenueCat:WebPurchaseLink` unset,
  which is the state of every deployment until §5 is done, the app falls back
  to the old "buy it in the Android app" dialog. Nothing is sold by accident
  because code shipped before the paperwork.

In the app, `openPaywall` asks for the link wherever the store can't sell
(`!AccessProvider.canPurchaseHere`: the web and desktop). With a link it opens
`showWebCheckout`, a dialog saying the next page is the payment provider's and
shows the price with its period before ordering, naming ForgeForm as the seller
("RevenueCat and Stripe handle the payment"), and carrying `LegalLinksRow(sale:
true)`: terms, withdrawal, privacy, imprint. Its button says "Continue to
checkout" / "Weiter zur Kasse", because the order is placed on the next page, not
here (§312j BGB, the same reasoning as the store paywall's "Continue to
purchase"). In a browser the checkout opens in the same tab; after paying,
RevenueCat redirects back to the success URL configured in its dashboard.

`test/premium/web_checkout_dialog_test.dart` fails if the seller line, the terms
link or the withdrawal link leaves the dialog, in English or German. That is the
part of the legal duty a build can check.

Back in the app, `AccessProvider.refresh` reads the server's status as it always
does, and `proFromStore` is on as soon as RevenueCat's webhook has arrived. If the
user is quicker than the webhook, **Restore purchases** already asks the server
to read RevenueCat directly (`POST api/revenuecat/refresh`), which heals it. A
dedicated "just paid" check on return was left out: the webhook usually arrives
before the app has finished loading, and the Restore path exists.

## 4. Deleting an account that pays on the web

`AuthService.DeleteAccountAsync` calls `ISubscriptionCanceller.CancelAllAsync`
first and keeps the account (503 `subscription_not_cancelled`) if it throws,
because a subscription that outlives its account bills someone who can no longer
sign in to stop it (`docs/legal-compliance-eu-de.md` §8d). Until now the
canceller cancelled only Stripe (a trainer's licence) and then *deleted* the
user's RevenueCat customer, with a comment that this never fails the deletion
because "nothing is billed through it". With RevenueCat Billing that stopped
being true, and the order matters: forget the customer first and the
subscription keeps charging a card nobody can trace back to an account.

`SubscriptionCanceller.CancelWebSubscriptionsAsync` now runs before the customer
is forgotten:

1. If `RevenueCat:WebPurchaseLink` is unset, nothing was ever sold on the web:
   return.
2. Otherwise `RevenueCat:V2SecretApiKey` and `RevenueCat:ProjectId` must be set;
   if not, throw. Selling on the web without the means to cancel would make the
   deletion promise false, so the configuration error surfaces as a 503 on the
   first deletion, and `deploy.yml` warns about it on every deploy.
3. `GET /v2/projects/{project}/customers/{userId}/subscriptions` lists the
   customer's subscriptions, following `next_page`.
4. Each one with `store: "rc_billing"` that isn't already ending
   (`auto_renewal_status: will_not_renew`) or over (`status: expired`) is
   cancelled with `POST /v2/projects/{project}/subscriptions/{id}/actions/cancel`.
   A Google Play subscription is left alone: only the user can cancel it, in
   Play. RevenueCat's cancel ends renewal; access lasts to the period's end, which
   no longer matters once the account is gone.
5. Any failure throws `SubscriptionNotCancelledException`, which `AuthController`
   now treats like a `StripeException`: 503, nothing deleted.

One case needed care. A customer RevenueCat has never seen answers **404** with
RevenueCat's error body, `"type": "resource_missing"`: nothing to cancel. But a
wrong address answers 404 too, and reading *that* as "never bought" would let a
subscription keep billing a deleted account. So only a 404 whose JSON body says
`resource_missing` counts as "no customer"; any other 404 throws. What this can't
catch is a wrong `ProjectId`, which RevenueCat also answers with
`resource_missing`; the setup checklist ends with a sandbox deletion for exactly
that reason.

`WebProBillingTests` covers the link (the caller's own id, 404 when unset, 401
without an id) and the deletion (only a renewing `rc_billing` subscription is
cancelled; an unknown customer is fine; a foreign 404, a failed cancel and
missing keys each stop the deletion; nothing is asked while the web sells
nothing). `LegalComplianceTests` now runs its "keeps the account and answers 503"
case for both the Stripe and the RevenueCat failure.

## 5. Setting it up

In RevenueCat (all in the project that already holds the Android app):

1. **Web → RevenueCat Billing config**, with ForgeForm's Stripe account attached.
   Turn on tax collection there (Stripe Tax), unless the operator is a §19 UStG
   small business, which the legal review has to answer first (§8c).
2. **Products**: a monthly and a yearly RevenueCat Billing product at the Play
   prices, both attached to the **`ForgeForm Pro`** entitlement, the exact id the
   webhook handler matches. A product on another entitlement would be paid for
   and never unlock anything.
3. **An offering** with those two packages.
4. **Funnels → Purchase Links**: a Web Purchase Link for that offering. Set the
   terms URL (`https://forgeform.de/terms`), and the success behaviour to
   *redirect* to `https://app.forgeform.de/`. Copy the **production** template;
   the sandbox one lets anyone subscribe with Stripe's test cards.
5. **API keys**: a **v2** secret key with `customer_information:subscriptions:read_write`,
   and note the project id (`proj…`).

In GitHub: variables `REVENUECAT_WEB_PURCHASE_LINK` (the production template)
and `REVENUECAT_PROJECT_ID`, secret `REVENUECAT_V2_SECRET_API_KEY`; then run
`deploy.yml`.

**Never put the sandbox template in the production variable.** The webhook
handler doesn't read RevenueCat's `environment` field, so a sandbox purchase
grants real Pro, and with the sandbox link live every visitor could subscribe
with Stripe's test card. Test the sandbox link against an API running on your own
machine instead (`dotnet run` with `RevenueCat__WebPurchaseLink` set to the
sandbox template, and the web app built with `--dart-define=FORGE_API_URL=` pointing
at it, as `docs/e2e-playwright.md` describes): buy with a Stripe test card, check
that Pro unlocks, delete that test account and check in RevenueCat's dashboard
that its subscription shows as cancelled. The project id and the v2 key can go
into GitHub before that: without the link they change nothing.

## 6. Before the first real sale (launch blockers)

None of these is code in this change, and each is a legal duty, not a nicety:

| Duty | Rule | State |
|---|---|---|
| Terms (AGB) and withdrawal notice with model form, published at the `LegalLinks` addresses | §305, §312g, §355 BGB, Art. 246a EGBGB | drafted: `website/de/agb.html` (binding) and `website/terms.html` (`/terms#withdrawal` is the notice the app links to). The withdrawal notice and form are the statutory model texts word for word, which keeps their legal presumption of correctness. Not in force: the provider's name and address, the VAT sentence and the cancellation page's address are placeholders, and a lawyer has to review them |
| A withdrawal function in the checkout | Directive (EU) 2023/2673, applying since 19 June 2026 (from memory: verify, and check the German provision) | for contracts concluded online the consumer must be able to withdraw through a function in the same interface, not only by letter or email; check whether RevenueCat's checkout or customer portal provides one |
| Consent to start at once and acknowledgment that the withdrawal right then lapses | §356(5) BGB | check whether RevenueCat's checkout can carry it; if not, the 14-day withdrawal right stays open for every web purchase |
| Order button reading "zahlungspflichtig bestellen" or equal, in German | §312j(3) BGB | the button is on RevenueCat's checkout: check its German wording before launch |
| "Verträge hier kündigen" cancellation button, reachable without signing in | §312k BGB | built: footer button, `/de/kuendigen` and `/cancel`, `POST api/cancellation` (`docs/legal-compliance-eu-de.md` §20); the operator cancels in RevenueCat after reading the recorded email |
| VAT for each EU consumer's country (OSS) and invoices | UStG, §8c | Stripe Tax on the RevenueCat Billing config |
| Privacy policy names RevenueCat and Stripe as processors of payment data | Art. 13 GDPR | drafted: `website/de/datenschutz.html` §5 (`docs/legal-compliance-eu-de.md` §21); in force once a lawyer has read it |
| No link to the EU online dispute resolution platform | Regulation (EU) 2024/3228 closed it on 20 July 2025 (from memory: verify) | the terms carry only the consumer-arbitration statement; don't add the old ODR link |
| The website's `/app` page and the "buy it in the Android app" text stop saying Pro can't be bought in a browser | §5 UWG | change both when the link goes live |

## 7. The lesson

Two assumptions held this code together without being written down where the
code could see them: "nothing is billed through RevenueCat" in the account
deletion, and "Pro is bought in a store" in the paywall. Both were true when they
were written, and both would have stayed silently in place after the first web
sale: the deletion would still have passed every test, and accounts would have
been deleted with their web subscriptions still charging. When a change adds a
new way to take money, search for every place that ends, lists or refunds a
subscription, and ask of each whether it knew about the new one. The compiler
only checks that the old way still compiles.
