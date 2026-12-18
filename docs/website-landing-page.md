# The trainer landing page

> **Note (2026-11-16):** `contrast_test` is named below but no longer exists. It was removed when the test suites were cut down to feature tests; `docs/testing-guidelines.md` says why. The rule it checked still stands; no test enforces it any more.

ForgeForm had a product and no front door. A trainer who heard about the Trainer
Console had nowhere to read what it does before signing up, and the app's own
screens cannot do that job: the console opens on a login form. This document
explains the page that now lives in `website/`, what it had to get right that no
compiler or test in this repository would have caught, and the rules it leaves
for whoever edits it next.

It is not part of the Flutter app or the API. It is a folder of static files,
written by hand, deployed on its own (as an nginx image on Dokploy at `forgeform.de`, see `docs/web-hosting-dokploy.md`). Nothing in `fittnes_tracker/`
or `FitTracker.Api/` imports it, and nothing in it imports them.

## 1. What the page is for

One visitor, one action. The visitor is a personal trainer or online coach
weighing whether to move their roster onto ForgeForm; the action is "Invite
your first client", which opens the console at `https://app.forgeform.com/`.
Every other element earns its place by making that click more likely or by
answering a question that would stop it (price, privacy, what happens when a
plan lapses).

The copy came first (`founder/landing-page.md`) and the page was designed
around it. Where the page forced the copy to change, the copy file was changed
too, so the two never disagree: the hero's sub-line was cut to 19 words because
a hero that runs past one screen hides its own button, and the proof line was
dropped from the hero because there is no real number to put in it yet.

## 2. The idea: show the check-in, then show where it came from

The category default for a coaching tool's landing page is a headline, a
laptop mockup and three equal feature cards. It says "we have features" and
proves nothing, because every competitor can write the same three cards.

ForgeForm has one thing a competitor cannot copy-paste: the trainer's weekly
check-in arrives already filled in, because every figure on it is read from
what the client logged in their own app. So the first screen *is* that
check-in, captured from the real console: sessions, average calories against
the target, protein days on target, the weight change, then the client's three
answers. The section after it, "Where every number on it comes from", takes the
same card, pins it to the side of the screen, and walks through each figure's
source as the console shows it: Session Review, the Nutrition pane, the
client's own app showing the trainer's targets, the weight trend, and the chat
the answers lead to. As each source scrolls into the middle of the screen, the
figure it feeds is ringed on the pinned card.

That structure was chosen by the owner from four in a decision round; the
direction contract is in `.impeccable/surfaces/website-index-html.md`.

## 3. Why the page shows screenshots, and how they are made

### The first build rebuilt the console in HTML, and it did not look like the app

The page was first built somewhere the Flutter app had not been compiled, so
the product views were rebuilt as HTML: a check-in card, a logged session, a
food diary, a targets panel, a programme board, all in the app's colours, fonts
and labels. Every label was copied from `intl_en.arb` / `intl_de.arb`, the
example numbers agreed with each other, and the owner's verdict was still that
they did not resemble the app. The verdict was right, and nothing on the page
could have said so. A lookalike is checked against tokens; a reader checks it against the
product. Spacing, icon tiles, card borders, the density of a Flutter
`ListTile`, the way the console's sidebar sits beside its content: none of that
is in a token file, and all of it is what makes a trainer who has used the
console recognise it. The page now uses real screenshots of the real console
and the real trainee app, and the HTML previews are gone.

### A screenshot is only honest if the data behind it is a real state

The screenshots come from the Flutter web build running against a local API
and a fresh Postgres database, seeded by `website/tools/demo-seed.mjs`. The
seed goes through the app's own endpoints, never straight into tables, so what
the console shows is a state the product can really be in: a trainer, Nina
Brandt, five clients, and Lena Hoffmann's last two weeks logged set by set and
meal by meal, with a check-in she submitted. The people are invented and the
hero's caption says so.

Seeding through the API found four mistakes that a direct database insert would
have hidden, each of them a rule the app's own docs already record:

| What the console showed | Why | The rule it is |
|---|---|---|
| Every session one day late | Seed dates were noon UTC; the app stores a day as the client's local midnight in UTC, and `ClientDayWindow.DayOf` rounds to the nearest midnight | `docs/trainer-console-session-dates.md`. The seed now writes Berlin midnight, and weigh-ins at a Berlin wall-clock time |
| Sets under the wrong exercises | Sets were paired with workout exercises by position | A position is not an identity (`docs/sync-architecture.md`). They are paired by exercise id |
| Meals with no foods | A meal create does not take its foods | Foods are attached one by one (`POST api/Meal/{id}/foods/{foodId}`) |
| The fourth client refused | The free plan has three seats, and only Stripe grants a paid one | The seed sets the local licence to Solo with `psql`, the one write that bypasses the API, and says so |

The seed's dates are relative to the day it runs, so a recapture shows the
week of the recapture. The figures stay the same; the dates in the alt text
("on Saturday", "since late September") should be reread after one.

### Chat is end-to-end encrypted, so a screenshot of it needs the same device twice

A message is encrypted to the devices that had published a key when it was
sent (`docs/chat-encryption.md`), and a fresh browser is a new device. The
first chat capture showed "Message can't be decrypted on this device" on every
bubble, which is the product working. So every account has a persistent
browser profile (`website/tools/.profiles/<user>`, git-ignored),
`website/tools/chat.mjs` signs both people in before either writes, Lena sends
her message from the trainee app and Nina replies from the console, and
`capture.mjs` opens the same profiles again.

### The console's theme is the device's, not the browser's

The first capture set each account's synced `themeMode` to `dark` through
`PUT api/UserSettings` and expected the apps to follow. The trainee app pulled
it and turned dark; the console stayed light. The app takes its theme from the
settings row on the device, never from the browser's `prefers-color-scheme`,
and a trainer on the web lands in the console, which never pulls settings.
Stepping into "My training", where the trainee side syncs, brought the theme
across once and then failed to on the next pass, because the pull runs on its
own schedule. So the capture no longer waits for sync: `setDeviceTheme` in
`console.mjs` flips the app's own Dark Mode switch (Profile → Appearance) on
each device, Nina's through "My training", and reads the switch back before it
goes on. The general point is the one `docs/sync-architecture.md` keeps
making: a script that waits for a background sync is a race with a timeout,
and it is better to set the state where the app reads it.

The console's half of this is a real gap in the product, not a quirk of the
script: a trainer who chose dark on their phone gets a light console in the
browser until a pull on the trainee side happens to bring it.

### What the capture does, and the crops

`website/tools/capture.mjs` takes eight views in each of English and German,
light and dark (32 files): the check-in and the trends below it at 720 px
wide (the width at which Client Detail reads as a card), the dashboard,
Session Review, Nutrition, Messages and Programmes at 1280 × 800, and Lena's
app at 390 × 844, all at 2× and in the `Europe/Berlin` time zone. German is
the browser's `de-DE` locale, which is what the app follows. Each capture is
cropped to the part the page shows (the sidebar is dropped everywhere but the
dashboard, where it is what says "this is the console") and written as WebP.
`website/tools/README.md` lists the steps, and `website/assets/shots/README.md`
records where each image came from.

A crop ends in the gap between two cards, never through one. The first set cut
Session Review in the middle of the bench press table and the programme editor
through its exercise list, and both looked unfinished, as a screenshot of a
screen does when it stops at the viewport's edge. Session Review now ends after
its first exercise, the editor after the day's details, the chat at the thread
and its composer (the first crop was two thirds empty pane), and Lena's app at
the card that carries her trainer's target. German labels make the editor's
card taller, so that one crop is set per language. A capture narrower than its
column is shown at its own size and never stretched: every image is taken at
2x, so a 390 px phone is 780 pixels, and scaling it to a 680 px column made it
the largest thing in the section and blurred it. `.shot--phone` and
`.shot--chat` cap those two at their real width.

The rings on the check-in are positioned in percentages of the cropped
720 × 720 card. They hold in both languages and both themes because the card's
layout does not change with either; if the console's check-in card changes,
recapture and re-measure the five `.ring[data-ring]` boxes in `site.css`.

### What the finish review changed

An independent review of the built page against its direction contract found
three things a screenshot pipeline gets wrong by default. The cuts and the
stretched phone are above. The third was truth: the trace section says each
figure on the check-in can be found on the screens below it, and three could
not, as captured. The check-in averages the calories of the days logged, while
the Nutrition pane shows one day. It compares this week's average weigh-in
with last week's (−0.5 kg), while Client Detail shows the change since the
programme began (−1.4 kg) and Lena's app the change since her starting weight
(−2.2 kg). All three numbers are right, each for its own window, and a trainer
who reads all three without being told which window is which would conclude
the product disagrees with itself. The copy under those two sources now says
which window each one is. The review also asked for a headline that states the
thesis, German example data in the German screenshots, and tighter crops for
phones; those are open, and §6 lists them.

## 4. What the compiler and the tests had nothing to say about

### Contrast is a property of a pair, and the brand orange fails most pairs

Forge Orange `#FF6B3E` against white is 2.83:1. It fails body text (4.5:1),
large text (3:1) and even icons (3:1). The app learned this the hard way
(`docs/test-phone-findings-2026-10.md` §3) and the page inherits the answer:
white text and icons only ever sit on `#B24B2B` (5.32:1), orange as text on a
light ground is `#B24B2B`, and the raw brand orange appears only on dark
grounds, where it measures 4.94:1 or better.

Three pairs failed on the first build and nothing reported them: white on the
protein-red day chips of the HTML check-in (4.23:1), the outline of a missed
day (1.45:1) and a progress fill against its track (2.39:1). Those previews are
gone, but the lesson moved with the page: what the page draws itself is
measured with the WCAG formula, pair by pair, in both themes. That is now the
buttons, links, captions, the plan cards and the ring drawn over the check-in,
which is `#B24B2B` (5.32:1 on the white card) and needs 3:1 as a non-text
indicator. The screenshots carry the app's own contrast, which
`contrast_test.dart` already checks. A screenshot of the page would not have
shown any of these as wrong.

### A Content-Security-Policy silently removes inline styles

The page ships a strict CSP (`style-src 'self'`), because the legal review
(`docs/legal-compliance-eu-de.md`) requires that the site contact no third
party before consent, and a CSP is the only thing that makes that a property of
the page rather than a promise. The first draft set bar widths and macro colours
with `style="--w:94%"` attributes, which that policy refuses: the browser drops
them without an error the page can see, so the bar would have shipped empty.
Nothing on the page uses a `style` attribute now; the rings are placed by
classes in `site.css`. A script may still set custom properties, because CSSOM
writes from an allowed script are not inline styles.

`frame-ancestors` is the other half of that lesson: browsers ignore it in a
`<meta>` policy, so it is sent as a real header: first from `website/_headers`
on Netlify, now from `website/nginx.conf` on Dokploy
(`docs/web-hosting-dokploy.md`).

### "No third-party requests" has to be tested, not assumed

Every font, icon and image is in the folder: Montserrat and Exo 2 are the app's
own files converted to WOFF2 and subset to Latin, Latin-1 and the few symbols
the page uses (about 20 KB each instead of 150 to 330 KB); the icons are a
sprite of Material Symbols Rounded paths from the Apache-licensed npm package;
the icon is the app's. The capture script that took the review screenshots also
recorded every request each page made and failed on any host but its own.
It reported none, in both themes and both languages.

The subset has an edge: a character outside it (a new currency sign, a
typographic arrow) falls back to a system font in the middle of a Montserrat
headline. `website/assets/fonts/README.md` records the exact ranges; widen the
subset before using a character outside them.

### German is longer, and the page was measured in it

The German page is generated from the English one by
`website/tools/make-de.py`, a replacement table, so the two keep one structure,
and it takes its screenshots from `assets/shots/de/`, where the console is in
German. The table once missed "Carbs" and "Fat", and a word scan of the visible
German text only caught them on the second pass, because they are not words a
German scan looks for. So the script now exits with an error when a string in
its table is no longer on the English page: rewording a sentence in English
without translating it fails loudly instead of leaving English on the German
page. Run it after every edit to `index.html`, then scan the German page's
visible text and attributes for English once more, since a new sentence is not
in the table at all.

Every German label was checked at 360 px: the headline holds at three lines,
the buttons fit on one line, and nothing was made to fit with a smaller font
(`docs/text-wrap-check.md`). Numbers follow the language: 2,136 and 78.2 kg in
English, 2.136 and 78,2 kg in German, in the alt text as in the screenshots.

## 5. Motion

There is one authored moment. When the hero's check-in is half on screen, a
ring lands on each figure in the order a trainer reads them (sessions,
calories, protein, weight, answers), 700 ms apart, and then the card is left
alone. It points, it does not perform: the screenshot is complete from the
first frame, so a reader without JavaScript or with reduced motion sees the
same check-in, without the rings.

The second moment is the same idea at reading speed: the pinned card in "Where
every number on it comes from" rings the figure whose source is in the middle of
the screen. Both honour `prefers-reduced-motion`, and the rings animate only
`opacity` and `transform`, so they never re-lay-out the page.

The first build's animation filled an HTML card row by row with counting
numbers. That only worked because the card was HTML; on a screenshot, the
honest version of "this fills itself in" is to point at what filled in.

## 6. Decisions you will want to revisit

| Decision | Why | What changes it |
|---|---|---|
| Prices shown as € per month, as final prices with no VAT | The owner gave 59, 119 and 239 without a currency or period; the repo prices in euros. On 2026-12-17 the owner said the operator is a Kleinunternehmer (§ 19 UStG), so the table says no VAT is charged, as every Stripe invoice already does | The operator losing Kleinunternehmer status (over €25,000 the year before, or over €100,000 in the current year): then `STRIPE_COLLECT_TAX` goes on, the invoice note goes away by itself, and this sentence must go the same day (`docs/legal-compliance-eu-de.md` §4 item 2). Decide then whether the prices stay as they are: the three live Stripe prices are `tax_behavior: inclusive` (checked 2026-12-17), so once tax is collected, €59 would include the VAT and ForgeForm would keep €49.58. B2B prices are usually quoted net |
| Studio shown as 100 clients | The owner's decision, 2026-12-17: at 200 clients the price per client fell far below Pro's own price. `LicencePlanCatalog`, the console's plan screen and the Stripe product say 100 | The owner changing it, in the catalogue, the plan screen, Stripe and this page together |
| No testimonials, no usage numbers | None exist; inventing them is false advertising | A beta with real trainers and their permission |
| Impressum and privacy pages are drafts | The operator's legal identity is not in the repo | The owner's details; then remove the draft banners |
| `hreflang` links are relative | The website's domain is not decided | The domain; make them absolute then |
| Screenshots, not live HTML | The owner judged the HTML previews unlike the app | A console redesign: recapture (`website/tools/README.md`) |
| H1 says "one screen", not "already filled in" | It is the headline from the copy round; the review asked for one that states the thesis | The owner choosing between the two |
| German screenshots show English example data | The seed writes one set of data; a German note and chat need a second seed and capture | A German seed run (`website/tools/README.md`) |
| Desktop console captures shown at about 65 % | A 1280 px screen in a 680 px column | Tighter crops per source, at the cost of the context around each figure |
| Button goes to `app.forgeform.com` | The owner's choice; `docs/cors-and-signalr.md` lists it as the planned origin | That domain going live; until then the button leads nowhere |

## 7. The general lesson

A marketing page fails in the same quiet ways the app does. A colour pair that
reads fine on the designer's screen fails a reader with low vision, a security
header deletes styling without an error, a translation table misses the words
it was not looking for, and a promise in the privacy policy is only true if a
test proves the page keeps it. None of these break a build. The page is
checked the way the app learned to check itself: contrast measured per pair,
requests recorded per load, labels measured in German at phone width, and
every claim on it traced to something the product really does.

The screenshots add one more. A picture of the product is judged against the
product, by people who know it, and no amount of fidelity to its tokens
substitutes for the thing itself. When the real thing can be run, run it, and
make the data behind the picture a state the product can really reach; the
seed found four bugs in itself that way, and the capture found one in the
console.

## 8. The app pages, for people who train on their own (December 2026)

Two Rampify runs (`founder/market-research.md` §5 and §6) asked AI assistants the questions a trainer and a solo lifter ask. ForgeForm was named in none of the eight answers. The small apps that were named each had a public page that plainly listed what they do. `/de/app` already existed, but it was an install guide with three lines of features, so it gave a search engine little to match "Trainingsplan, Kalorienzähler und Gewicht in einer App". It is now the solo page, and `/app` is its English twin with the same sections. A second page would have split one search between two URLs, so the existing pages were extended instead.

**Every claim was checked against the code.** These are the places where the obvious sentence would have been false:

| Claim one would write | What the code says | What the page says |
|---|---|---|
| "Export is a Pro feature" (`paywallFeatureExport` was in both `.arb` files) | The string was a leftover. `_features()` didn't list it, and `settings_screen.dart` marks export "free for everyone". It was deleted on 2026-12-17, along with `paywallFeatureCustomFoods` ("free: up to 10"), a custom-food limit the code never had. The feature inventory had copied that limit from the string | Export, "Kostenlos"; custom foods not presented as a Pro feature |
| "A smoothed weight trend shows whether the diet works" | The free weight chart plots the raw weigh-ins. Only `AdaptiveTdeeService` (an exponentially weighted moving average) and the Pro correlation chart use a trend | Free: the weight history next to the calorie figures. Pro: the smoothed trend, in the adaptive target and the chart |
| "Progress graphs for every exercise" (Pro) and "873 exercises with pictures" | Neither was true. The exercise chart (weight and reps) is free over 7, 30 and 90 days; `progress_dashboard_view.dart` checks `hasPremiumAccess` only for the all-time best and the long ranges. The pictures exist in code (`docs/built-in-exercise-images.md`), but no release build sets `FORGE_MEDIA_URL`, so installed apps show none. Both came from the feature inventory, and the Play listing had the graph claim too; all three were corrected on 2026-12-17 | The exercise chart under the free Training card, "with instructions" without pictures, and Pro's Training line keeps personal bests only |
| "Your data stays in Frankfurt" | Cloud Run and Neon are in Frankfurt; photos, avatars and attachments are in Cloudflare R2, "EU" in the privacy policy | "Server und Datenbank stehen in Frankfurt" |

**Pro's price, and how it is worded.** The first version showed no price, because the €4.89 in the repo came from `docs/trainer-licensing.md` and not from the store. The owner then confirmed the store prices (2026-12-17): 4,89 € a month and 34,99 € a year. Under PAngV, a price shown to consumers must be the total including VAT and must state its period. So both pages give each price with its period and say "inklusive MwSt." / "VAT included". They also say "in Deutschland" / "in Germany", because Google Play sets each country's price (Austria's VAT is 20%, not 19%). The prices are now a second copy of what Play Console holds, and nothing compares the two, so **a change in Play Console must be made on both pages the same day.** The JSON-LD still lists only the free offer, as §13 of `docs/web-hosting-dokploy.md` explains: a third copy, in a block nobody reads, would be the one that drifts unnoticed.

The Pro price says "inklusive MwSt.", while the trainer price table says no VAT is charged. Both are correct. Pro is sold through Google Play, and for app sales to EU consumers the EU treats the store as the supplier for VAT (Art. 9a of Implementing Regulation 282/2011): Google charges and remits the VAT, whatever the developer's own status. The trainer plans are sold by ForgeForm itself through Stripe, so the operator's § 19 status applies. If Pro is ever sold on the web through Stripe (`docs/web-pro-billing.md`), ForgeForm is the seller there too, and the app pages must say so before that link goes live. A tax adviser should confirm both points when the business is registered.

**The H1 changed, so the share card did too.** `website/tools/og-image.mjs` holds each hero headline word for word. Its `app-de` and `app-en` lines were updated and both cards re-rendered. The two console cards came out byte for byte the same.

**Checked:** both pages, in both themes at 360 px and 1280 px in Chromium, with no horizontal overflow, no element wider than its box, and no console message or failed request (so the CSP allows everything the page loads). **Not checked:** how Google reads the page, which only Search Console can show, and nginx's `try_files` routing. The page was served statically, and nginx's routing isn't affected by an edit to the page itself. The cards' screenshot still shows "Set by your trainer" ("Von deinem Trainer festgelegt"), which is coach data on a card about the solo app. Fixing that means recapturing the screenshots (`website/tools/README.md`).

The lesson is the same one as §7, seen from the copy side. A feature list written from memory, or from an inventory of the code, is a set of claims, and each claim has a line of code that proves it or proves it wrong. The three rows above were each one plausible sentence away from false advertising. Nothing reports that, because a page renders the same whether its claims are true or not.
