# ForgeForm launch roadmap

Trainer Console for German personal trainers and online coaches, then the trainee app. 6 October 2026 to 1 February 2027. The PDF version is `founder/roadmap.pdf`; both are built from the same data.

## Prices to set this week

| Plan | Clients | Per month, net | Pro for clients |
|---|---|---|---|
| Free | 3 | €0 | No |
| Solo | 10 | €49 | Yes |
| Pro | 30 | €99 | Yes |
| Studio | 100 | €199 | Yes |

Founding coaches: 40% off for 12 months, first 25. Trainee Pro: €4.99 a month, €34.99 a year.

## Milestones

- **Launch:** 3 November 2026
- **Day 30:** 3 December 2026
- **Day 60:** 2 January 2027
- **Day 90:** 1 February 2027

## Timeline

| Lane | Work | From | To |
|---|---|---|---|
| Product | Client flow in Safari on iPhone: test and fix | 06 Oct | 30 Oct |
| Product | "Leave trainer" button in the client app | 12 Oct | 26 Oct |
| Product | Discount codes at checkout (founding offer) | 12 Oct | 23 Oct |
| Product | Price on each plan card (_TierRow) | 19 Oct | 30 Oct |
| Product | Stripe Tax at checkout (if you charge VAT) | 19 Oct | 02 Nov |
| Product | Trainer sets calorie and macro targets | 12 Oct | 30 Oct |
| Product | "Are you a trainer?" link in trainee Settings | 09 Nov | 13 Nov |
| Product | Programme library: save once, assign to many | 09 Nov | 27 Nov |
| Product | Annual plans: a second price per tier | 30 Nov | 11 Dec |
| Product | Weekly check-in forms | 07 Dec | 23 Dec |
| Product | Progress photos and body measurements | 04 Jan | 29 Jan |
| Product | iPhone app: decide from clients per trainer | 11 Jan | 29 Jan |
| Billing & legal | Stripe prices, test then live; trainee Play prices | 06 Oct | 16 Oct |
| Billing & legal | Data processing agreement (AVV) and privacy page | 12 Oct | 30 Oct |
| Billing & legal | Play production release; one real Stripe checkout | 19 Oct | 02 Nov |
| Marketing | List 50 German coaches; engage before messaging | 06 Oct | 02 Nov |
| Marketing | Pre-launch posts: LinkedIn, Reel, Reddit | 06 Oct | 30 Oct |
| Marketing | German landing page, demo video, application form | 12 Oct | 30 Oct |
| Marketing | Outreach and onboarding calls | 03 Nov | 01 Feb |
| Marketing | LinkedIn, 2 posts a week | 03 Nov | 01 Feb |
| Marketing | German search articles, one every 2 to 3 weeks | 09 Nov | 01 Feb |
| Marketing | Paid ads (Meta and Google), once a message converts | 07 Dec | 01 Feb |
| Partnerships | BSA-Akademie / DHfPG student offer | 09 Nov | 29 Jan |
| Partnerships | Bundesverband Personal Training cooperation | 09 Nov | 15 Jan |

## This week (6 to 12 October 2026)

Decisions and dashboard work that everything else waits on.

- [ ] Create Solo, Pro and Studio monthly prices in Stripe test mode: €49, €99, €199 net. *Stripe dashboard*: Checkout can't open without a price id per tier.
- [ ] Set trainee Pro to €4.99 monthly and €34.99 annual, and move existing subscribers to it. *Play Console*: €6.99 and €49.99 matched the market leader's list price.
- [ ] Change the €4.89 per-seat rule to a €1.50 floor. *docs/trainer-licensing.md*: The old rule would price the console out of the market.
- [ ] Start the list of 50 German online coaches with 1k to 20k followers. *Instagram*: Outreach is the first channel and takes weeks of engaging first.
- [ ] LinkedIn post: why you're building it, with one console screenshot. *LinkedIn*: Starts the audience four weeks before launch.

## Before launch (13 October to 2 November)

The launch blockers, client targets, and the assets launch day needs.

- [ ] Let the trainer set a client's calorie and macro targets. *TrainerConsoleController + console Nutrition*: Nutrition coaching needs targets; the goal already syncs in the client's settings.
- [ ] Test the whole client flow in Safari on an iPhone and fix what breaks. *Client app (web)*: About a third of clients are on iPhone; there's no iPhone app yet.
- [ ] Add a "Leave trainer" button (the API already has DELETE api/TrainerClient/{id}). *Client app*: Today a client can only leave by deleting their account.
- [ ] Allow discount codes at checkout and create the founding coupon: 40% off, 12 months, 25 uses. *TrainerLicenceService + Stripe*: Checkout has no discount option today.
- [ ] Show the price on each plan card, read from Stripe. *licence_screen.dart*: Trainers first see a price at Stripe Checkout today.
- [ ] Data processing agreement template, and a privacy page that covers trainer access. *Legal*: German trainers hold health data and will ask for one.
- [ ] Confirm the database region before the page says "servers in Frankfurt". *Hosting*: Only the API's region is in the repo.
- [ ] Release to Play's production track; go live in Stripe and prove it with one real checkout. *Play Console, Stripe*: Clients can't install an internal build.
- [ ] German landing page, 90-second demo video, founding-coach application form. *founder/landing-page.md*: What every launch post links to.
- [ ] Posts: LinkedIn price carousel (13 Oct), Instagram Reel and Reddit feedback post (20 Oct), founding-coach call (27 Oct). *LinkedIn, Instagram, r/personaltraining*: Builds the list launch day sends to.

## Launch day (Tuesday 3 November)

Three platforms. Product Hunt, Hacker News and X don't reach German trainers.

- [ ] LinkedIn post at 08:00 in German with the demo video; link in the first comment. *LinkedIn*: Main channel for German trainers and studio owners.
- [ ] Demo Reel and a Story linking to the application form. *Instagram*: Where online coaches spend their day.
- [ ] 20 personal messages to coaches you've already engaged with. *Instagram*: The highest-converting thing you can do on day one.
- [ ] Follow-up on r/personaltraining, only if its rules allow it. *Reddit*: "You told me X, here's what I changed".

## Days 1 to 30 (3 November to 3 December)

Get the first coaches working, by hand.

- [ ] Five paid 45-minute onboarding sessions, €30 each; set up their first client with them. *Calls*: Best spend under €200: activation, insight, later a quote.
- [ ] Programme library: save a plan once, assign a copy to many clients. *Workout Builder, new trainer-owned table*: Nobody rebuilds "Upper/Lower 4x" for 20 clients.
- [ ] Add "Are you a trainer?" to trainee Settings, linking to the coach page. *Trainee app*: Every coached client is a possible referral.
- [ ] Email BSA-Akademie / DHfPG and the Bundesverband Personal Training. *Email*: Partnerships take 1 to 4 months to land.
- [ ] Publish the pricing calculator article. *Website*: Trainers search for how to price their coaching.
- [ ] If RevenueCat Experiments is on your plan: trainee annual €34.99 against €39.99 for 4 weeks. *RevenueCat*: Settles the trainee price with data.

## Days 31 to 60 (4 December to 2 January)

Add what the first 30 days showed is worth adding.

- [ ] Weekly check-in form: a few questions the client answers every week, shown in the console. *Client app + console*: The core ritual of online coaching; ready before the January rush.
- [ ] Annual plans: a second Stripe price per tier, "2 months free". *LicencePlanCatalog, checkout*: One price per tier today, so annual can't be sold.
- [ ] Start Meta ads (€200) and Google Ads (€150) once one outreach message clearly converts. *Meta, Google*: Before that, ads only test the ad.
- [ ] Ask the first coaches for a quote with a number, after 30 days of use. *Calls*: Social proof for the page, never paid for.
- [ ] Software comparison and training-plan template articles. *Website*: Search traffic arrives in 3 to 6 months.

## Days 61 to 90 (3 January to 1 February 2027)

January rush. Then decide what the numbers say.

- [ ] Progress photos and body measurements (waist, hips, body fat). *Client app + console*: For weight-loss clients, photos are the progress; reuse the encrypted chat storage.
- [ ] Run the decision triggers on the metrics page. *Metrics*: Prices and tiers move on evidence, not hunches.
- [ ] Decide on an iPhone app, from clients per active trainer. *Product*: If iPhone clients aren't joining, this is the bottleneck.
- [ ] Data protection and macros articles. *Website*: Data protection is the trust question German trainers ask.
- [ ] Register on FIBO's matchmaking platform for 8 to 11 April 2027, Cologne. *fibo.com*: Book meetings before the fair fills up.

## After day 90 (February 2027 onwards)

In order. Re-rank with what trainers asked for in onboarding calls.

- [ ] Exercise videos the trainer records and attaches to an exercise. *Exercise library + attachment store*: Competitors ship 400 to 3,000 videos; coaches prefer their own cues.
- [ ] Trainer pushes one of the client app's meal templates to a client. *Meal templates*: A cheap first step towards meal plans.
- [ ] Habits and daily tasks: water, steps, sleep. *Client app + console*: Everfit and Trainerize have them; there's no water tracking today.
- [ ] Steps and sleep from Health Connect and Apple Health. *Client app*: Trainerize also syncs Garmin, Fitbit and Withings.
- [ ] Automatic weekly check-in reminder. *Notifications*: Saves the trainer sending it by hand.
- [ ] Taking payments for the trainer, only when Solo moves towards €79. *Stripe*: Real work and regulated; German trainers often invoice by bank transfer.

## What's missing to compete

Full write-up: `founder/competitor-gaps.md`. Size: S about a week, M two to three weeks, L a month or more (estimates).

| # | Missing | Today | Competitors with it | Size | When |
|---|---|---|---|---|---|
| 1 | Trainer sets calorie and macro targets | Nutrition is read-only for the trainer | Nutrilize, Everfit, Trainerize | S | Before launch |
| 2 | Programme library: save once, assign to many | Built-in templates only; every plan built per client | Hevy Coach, Everfit, Nutrilize | M | Days 1 to 30 |
| 3 | Weekly check-in forms | None | Everfit, Trainerize, Nutrilize | M | Days 31 to 60 |
| 4 | Progress photos and body measurements | Weight only | Trainerize, Everfit, Hevy Coach | L | Days 61 to 90 |
| 5 | Exercise demonstrations | Text descriptions only | Hevy Coach (400+), Nutrilize (1,000+), TrueCoach (3,000+) | M | After day 90 |
| 6 | iPhone app | Browser only | All of them | L | Decide in January |

## What to measure

| Metric | Day 30 | Day 60 | Day 90 | If below target |
|---|---|---|---|---|
| Trainer signups (free) | 15 | 40 | 80 | More outreach; test a second post angle |
| Trainers with a client joined within 7 days | 40% | 45% | 50% | Join the setup call; find the step that stops them |
| Clients per active trainer | 2 | 3 | 4 | Ask why the rest didn't move (likely iPhone) |
| Paying trainers | 3 | 10 | 25 | Phone the trial users who didn't pay |
| Clients logging something each week | 60% | 60% | 65% | Look at what the app asks of them on day 1 |

## Decision triggers

| When | Then |
|---|---|
| Trial-to-paid above 40% across 30 trials | Raise Solo from €49 to €59 |
| More than 30% of free trainers stall at 3 clients | Add a 5-seat tier at €25 (a new tier in code) |
| Studio converts under half as often as Pro | Drop Studio from €199 to €179 |
| Few trial starts | Extend the trial to 30 days, still with a card |
| Client billing or a branded app ships | Move Solo towards €79 |
