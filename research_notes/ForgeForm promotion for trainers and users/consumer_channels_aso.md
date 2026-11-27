# Consumer acquisition channels and Google Play ASO for ForgeForm's trainee app (DE primary, EN secondary, 2025–2026)

Research note, 27 Nov 2026. Scope: non-video channels for getting gym-goers onto a free workout + nutrition tracker with a Pro subscription. Android on Google Play plus a web app; iPhone users reach it only through the browser.

**Limits of this research, which the report writer should know.** This session's network refused direct fetches of support.google.com, play.google.com, apptweak.com, respectaso.com, adapty.io and reddit.com. So the Play Console Help pages, AppTweak's checklist and every subreddit's rules page were seen only as **search-result summaries**, not read in full. RevenueCat's 2026 report and RevenueCat's Hevy podcast page *were* fetched and read directly. Where a claim rests on a search summary of a page, it is cited to that page, but it should be re-checked before anyone quotes it as exact.

---

## 1. Google Play ASO in 2025–2026: what matters, German keywords, competition

### Takeaway
On Google Play every visible text field is a search field: the 30-character title, the 80-character short description and the 4,000-character full description. There is no hidden keyword field. Google ranks on those fields plus ratings, reviews, downloads and other signals whose weights it does not publish. Up to 50 custom store listings, targetable by country and (since mid-2024) by search keyword, let a solo founder show a German-first page to German searchers at no cost. German users search with German compound words ("Kalorienzähler", "Trainingsplan") and with English loan words ("Tracker", "Fitness", "App"). Both groups of terms are rated moderate-to-hard in difficulty, and the category leaders are YAZIO, MyFitnessPal, Fitbit and Foodvisor.

### Cited Findings
**Fields and limits**
- Google's Play Console Help ("Best practices for your store listing") says the short description should get the app's message across in 80 characters or fewer. The full description allows 4,000 characters, and the title limit is 30 characters. The 80 characters include spaces and symbols. — [Play Console Help: Best practices for your store listing](https://support.google.com/googleplay/android-developer/answer/13393723?hl=en) (search summary); [DEV Community: Google Play short description rules](https://dev.to/extensionbooster/google-play-short-description-rules-and-a-ci-linter-9df)
- Google's guidance says a listing must not contain text about store performance or ranking, such as "#1" or "Popular". Guides also warn against calls to action, promotional offers and keyword lists in the short description. — [Play Console Help](https://support.google.com/googleplay/android-developer/answer/13393723?hl=en) (search summary); [SplitMetrics](https://splitmetrics.com/blog/google-play-app-description/)
- The developer name is indexed for search, and Google forbids keywords in it that imply store performance or promotion. AppTweak advises putting high-volume, relevant keywords in the 30-character title. — [AppTweak Google Play ASO checklist](https://www.apptweak.com/en/aso-resources/google-play-store-aso-checklist) (search summary)
- Google Play has no hidden keyword field. Third-party guides say Play indexes the title, short description and full description. Google's own help says search uses metadata (title, description, category) plus other signals. One third-party guide says the three text fields are weighted title > short description > full description, but no Google source confirms that order. — [Admiral Media: Google Play ASO 2026](https://admiral.media/google-play-aso/); [Gummicube](https://www.gummicube.com/blog/mastering-the-google-play-store-algorithm/); [ASO World: Google Play ranking factors 2026](https://asoworld.com/blog/google-play-ranking-factors-in-2026-what-actually-moves-your-app-up-and-down/)
- Ranking factors: Google's search guidance reportedly ranks apps on a combination of ratings, reviews, downloads and other factors. Agency blogs add retention, uninstalls and crash/ANR rates, but Google does not publish the weights. — [Admiral Media](https://admiral.media/google-play-aso/); [ASO World](https://asoworld.com/blog/google-play-ranking-factors-in-2026-what-actually-moves-your-app-up-and-down/) (industry observation, not Google documentation)

**Custom store listings and localisation**
- Play Console allows up to **50 custom store listings** per app, targeted by country, user or buyer state, or search keyword. The Console also suggests keywords and offers Gemini-generated listing variants for them. — [Google Play Console: Store listings](https://play.google.com/console/about/storelistings/) (search summary)
- Since mid-2024, a custom listing can target the search terms users type. One country can map to only one custom listing at a time, because Google blocks overlapping targets. Custom listings bring **no ranking boost**; they help conversion by showing more relevant content. — [MobileAction: Custom store listings on Google Play](https://www.mobileaction.co/blog/custom-store-listings-on-google-play/)
- What can differ per custom listing: MobileAction lists the title, short and long description, feature graphic, screenshots and promo video, and says the **icon, category and in-app purchases stay global**. AppTweak's checklist says the icon can differ too. **The two sources conflict on the icon**, so check the live Console. — [MobileAction](https://www.mobileaction.co/?p=2156); [AppTweak checklist](https://www.apptweak.com/en/aso-resources/google-play-store-aso-checklist) (search summaries)

**German keywords**
- RespectASO measured the **German App Store (iOS, not Play)** on 6 Oct 2026. Difficulty scores: "fitness app" 63 (Hard), "trainingsplan" 58 (Hard), "kalorienzähler app kostenlos" 47 (Moderate). The popularity column was missing from the excerpt seen. — [RespectASO: Germany](https://respectaso.com/aso/germany/) (search summary; iOS data, a proxy for Play at best)
- "Kalorienzähler" is a search of its own, distinct from "Kalorien" or "Zähler" alone. Note both the compound and its parts. German users also often search with English words such as "Tracker", "Planner" and "Fitness". — [RespectASO: Germany](https://respectaso.com/aso/germany/); [RespectASO: Health & Fitness](https://respectaso.com/aso/category/health-fitness/) (search summaries)
- A German ASO guide names "Workout", "Trainingsplan", "Schrittzähler" and "Kalorien" as typical keywords for a fitness app. — [Johnnybytes: App-Store-Optimierung 2026](https://www.johnnybytes.com/blog/leitfaden-so-wird-deine-app-durch-app-store-optimierung-aso-gefunden/)
- For comparison, "calorie counter" in the **US** store scored popularity 68 and difficulty 80. — [RespectASO](https://respectaso.com/aso/germany/) (US data; does not transfer to DE)
- An existing German listing shows the term's use as a title: fatsecret's iOS app is called "Kalorienzähler von fatsecret". — [App Store DE: Kalorienzähler von fatsecret](https://apps.apple.com/DE/app/id347184248)

**Competitors in DE Health & Fitness**
- Sensor Tower's Q1 2025 Android report for Germany names YAZIO ("AI Calorie Tracker") as a notable revenue performer. Sensor Tower publishes Germany top-5 reports for Health & Fitness units and revenue through Q4 2025, but the snippets seen gave no names or counts beyond YAZIO. — [Sensor Tower: 2025 Q1 Android top 5 H&F DE](https://sensortower.com/blog/2025-q1-android-top-5-health%20and%20fitness-units-de-600af518241bc16eb8dce802); [Sensor Tower: 2025 Q4 unified top 5 H&F units DE](https://sensortower.com/blog/2025-q4-unified-top-5-health-and-fitness-units-de-600af518241bc16eb8dce802)
- AppBrain's Germany Health & Fitness ranking lists MyFitnessPal, Fitbit and Foodvisor near the top. The snippet seen carries no date. — [AppBrain: top grossing H&F DE](https://www.appbrain.com/stats/google-play-rankings/top_grossing/health_fitness/de)
- Statista has a ranking of the top-grossing Google Play fitness apps in Germany for June 2025, behind a login. — [Statista](https://de.statista.com/statistik/daten/studie/689223/umfrage/gesundheits-und-fitness-apps-im-google-play-store-nach-umsatz-in-deutschland)
- Feature graphic: **1024 × 500 px**, required to be considered for feature placement. Google Play takes a separate feature graphic, screenshots and promo video **per language**. Google's advice: limit the text to the app name and a few words, avoid black or white backgrounds, and don't put in-app screenshots in the graphic. — [Android Developers Blog (2011)](https://android-developers.googleblog.com/2011/10/android-market-featured-image.html) (**2011 data**; the size is believed to still apply but should be checked against current Play Console Help)
- An agency playbook advises starting New Year fitness ASO in November, ahead of the January resolution peak. — [ASO Agency: Fitness App ASO New Year playbook](https://asoagency.io/blogs/fitness-app-aso-new-year)
- Hevy, now one of the largest lifting trackers, did "very little ASO" early on, and organic store traffic still brought most of its first users after a friends-and-family MVP. — [RevenueCat: Guillem Ros (Hevy) podcast](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast) (read directly)

### Inferences
- Because the full description is indexed, the cheapest step is a properly written **native de-DE listing**, not a machine translation. It should use the compounds "Trainingsplan", "Kalorienzähler" and "Trainingstagebuch" *and* the English "Gym Tracker" / "Workout", since German users search both ways.
- Head terms ("fitness app", "trainingsplan", "kalorienzähler") are hard or held by YAZIO and MyFitnessPal. A new app with no ratings will rank sooner on **long-tail combinations** that match what ForgeForm actually does differently: workout *and* nutrition in one app, coach/trainer, "mit Trainer", "Trainingsplan und Kalorienzähler", "Krafttraining Tagebuch". This follows from the difficulty scores; no source measured these long-tail terms.
- A custom store listing for **German keyword searches** and another for **visitors coming from trainer invite links** cost nothing and need no ranking. Their gain is conversion only, which matters most when traffic is small.
- Since ratings and retention signals feed the ranking, the first ratings from invited clients and community users are worth more than any keyword change. Ask for an in-app rating after a positive moment (a finished workout, a PR), not at first launch. This is an inference; no source quantified it.
- Start the de-DE listing now, in late November, so it is indexed before the January peak.

### Gaps
- Google Play–specific German search volumes and difficulty: the only DE numbers found are RespectASO's **iOS** figures. AppTweak, Sensor Tower, AppFollow and Appfigures DE keyword data were not reachable here (domains blocked, or reports paywalled). The founder can check Play's own search autocomplete and the Console's keyword suggestions for free.
- No source quantified the effect on Play conversion of screenshots, the feature graphic or the promo video in 2025–2026. The Play Console Help page on graphic assets could not be fetched, so asset sizes are not given here.
- No figure was found for how many ratings it takes to move a new Play app's ranking.
- Gymondo's and Freeletics' DE positions were not checked.

---

## 2. Community channels: Reddit, German communities, Discord, Product Hunt, Show HN

### Takeaway
For indie lifting apps, the documented early channel is Reddit, used through genuine participation and the occasional subtle mention, not launch posts. Liftosaur's founder says most of his users probably came from Reddit. For Hevy, the documented early channel was the app stores, not Reddit. Product Hunt and Show HN are allowed but strictly anti-vote-solicitation, and Show HN needs something people can try right away (the web app qualifies). No German-language fitness subreddit could be verified, and German forums (Team-Andro and similar) could not be checked for their advertising rules, so these remain to be checked by hand.

### Cited Findings
- **Liftosaur** (solo founder Anton Astashov, built alongside a full-time job): Reddit is wary of promotion, so he recommends engaging with the communities, answering in comments and *sometimes* mentioning the app subtly. He says most of his users probably came from Reddit. — [Indie Hackers: Liftosaur post](https://www.indiehackers.com/post/liftosaur-weightlifting-tracker-app-for-coders-5ad632fddf)
- Liftosaur took part in r/fitness and r/gzcl, ran its own subreddit and Discord for user support, found pitching at local meetups "surprisingly effective", and reached about $36K ARR. — [Starter Story: Liftosaur breakdown](https://www.starterstory.com/liftosaur-breakdown) (secondary)
- Liftosaur launched on Product Hunt on 8 Nov 2020, with a second listing on 30 Sep 2023. — [Product Hunt: Liftosaur](https://www.producthunt.com/products/liftosaur-weightlifting-workout-planner/launches)
- **Hevy**: after a friends-and-family MVP, "most importantly" it began gaining organic traffic from the App Store and Google Play. It grew from single-digit downloads to more than 2 million in about four years, half of that in the last five months, on about **$15k total paid ad spend**, bootstrapped and profitable. — [RevenueCat: Hevy podcast](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast) (read directly)
- A Starter Story breakdown says Hevy got an Apple "Apps We Love" feature in March 2020. — [Starter Story: Hevy breakdown](https://www.starterstory.com/hevy-breakdown) (secondary; iOS, so not open to ForgeForm)
- No source was found describing how **Strong** acquired users.
- Other indie founders on Reddit: one reports 300 users from two Reddit posts. Another (Hardy app) credits Reddit *comments* with a fivefold rise in daily signups on the way to 5,000 users. — [Product Hunt forum: 300 users from two Reddit posts](https://www.producthunt.com/p/self-promotion/i-got-300-users-from-two-reddit-posts-here-s-what-worked); [Indie Hackers: Hardy app](https://www.indiehackers.com/product/hardy-app/weve-reached-5000-users-and-increased-our-daily-signups-by-5x-probably-due-to-me-posting-comments-on-reddit--NQFF6tCN0lpAyuH80ps) (self-reported anecdotes)
- r/Fitness has about 12.6M members, and its wiki lives at thefitness.wiki. — [Hive Index: r/Fitness](https://thehiveindex.com/communities/r-fitness/)
- **Reddit rules**: each subreddit sets its own, and many restrict self-promotion. Read the sidebar, and post only where you already take part. No source confirmed a standard "10% rule". — [DEV: Product Hunt and Show HN launch rules](https://dev.to/markfulton/product-hunt-and-show-hn-launch-rules-what-the-pages-say-and-a-4-week-prep-plan-5f35); [DEV: Self-promotion rules on six free launch channels](https://dev.to/launchsignalai/where-my-agent-stops-the-self-promotion-rules-on-six-free-launch-channels-dpk)
- **Show HN**: the submission must be something people can actually try. Blog posts, sign-up pages and newsletters don't qualify, and landing pages are discouraged. Asking friends to upvote or comment is not allowed. Self-promotion shouldn't be the main way someone uses HN, but posting your own work part of the time is fine. Generated post text and automated posting are ruled out. — [DEV: PH and Show HN rules](https://dev.to/markfulton/product-hunt-and-show-hn-launch-rules-what-the-pages-say-and-a-4-week-prep-plan-5f35); [HN comment on self-promotion norms](https://news.ycombinator.com/item?id=41967875); [Welaunch: HN launch guide 2026](https://www.welaunch.sh/blog/hacker-news-launch-guide-2026-how-to-post-on-show-hn-without-getting-flagged-or-2)
- A recent Show HN for an indie workout tracker (Axletic, a local-first iPhone tracker) had 1 point when found. Workout trackers are a crowded genre on HN. — [Show HN: Axletic](https://hn.svelte.dev/item/48871138)
- **Product Hunt**: asking for upvotes, bots and vote incentives are forbidden, self-promotion in comments is removed, and profiles must be individuals, not companies. Product Hunt does run a Self-Promotion forum. Launch-day guidance warns against spamming Reddit or Indie Hackers where you haven't been active. — [Product Hunt Community Guidelines](https://help.producthunt.com/en/articles/3615694-community-guidelines); [Product Hunt Forum Guidelines](https://help.producthunt.com/en/articles/10478791-product-hunt-forum-guidelines); [PublishPort](https://www.publishport.app/blog/product-hunt-launch-day-social-posts/)
- **German communities**: searches turned up no verifiable German fitness subreddit (r/Fitness_de, r/FitnessDE, r/Kraftsport, r/de_fitness, r/Bodybuilding_de and r/Fitnessstudio were all unconfirmed). A mirror of r/german's wiki directory of German-language subreddits lists cooking, gaming and sports communities but **no fitness or bodybuilding entry**. Its closest general help community is r/ratschlag. — [r/german wiki: subreddits (mirror)](https://lr.in.psf.lt/r/german/wiki/subreddits)
- No published Team-Andro forum rules on self-promotion were found. Other German forums follow a common pattern: advertising only in a designated vendor area, never by private message, plain product advertising unwelcome, product support welcome (Akkudoktor). Links to your own site or sales are forbidden (Vodafone community). — [Akkudoktor: information for vendors](https://akkudoktor.net/t/general-informations-for-vendors/11917); [Vodafone forum rules](https://forum.vodafone.de/t5/Willkommen-in-der-Community/Forenregeln/td-p/1242871) (analogues, not Team-Andro)
- r/de is the central German subreddit. German-language fitness forums that do exist include barsch-alarm.de's Kraftsport/Bodybuilding/CrossFit board and the German MyFitnessPal community forum, which has threads on strength training and on finding a "weight-loss buddy". mydealz has a fitness group. — [Goodreads blog on German subreddits](https://www.goodreads.com/author_blog_posts/10222437-learn-german-on-reddit-with-these-22-german-subreddits); [barsch-alarm.de](https://www.barsch-alarm.de/community/threads/dicke-muckis-f%C3%BCr-dicke-muttis-kraftsport-bodybuilding-crossfit.68710/post-1058022); [MyFitnessPal Community DE](https://community.myfitnesspal.com/de/discussion/1379643/kraftraining-was-tun); [mydealz fitness group](https://www.mydealz.de/gruppe/fitness-discussed)

### Inferences
- The documented pattern for a solo founder is **months of genuine answers in lifting communities with the occasional relevant mention**, plus a support subreddit or Discord. A one-off launch post is not that pattern. Liftosaur is the closest analogue: solo, side project, lifting-focused.
- Show HN fits better than Product Hunt for ForgeForm's technical story (end-to-end-encrypted trainer chat, local-first sync, one Flutter codebase for web, Android and desktop). It must link to the try-able web app, not a landing page. Expect a lukewarm reaction if it is pitched as "another workout tracker".
- German reach probably runs through r/de only on topic-fit threads, German forums (Team-Andro was not verified), the MyFitnessPal DE community (sensitive: it is a competitor's forum) and local gyms and meetups. That last one is the in-person version of Liftosaur's meetup finding.
- Hevy's success rested on store organic traffic and social loops, and it had an iOS app plus an Apple feature. ForgeForm can't copy the iOS half, so Play ASO and the web app have to carry it.

### Gaps
- No subreddit rules page could be read (reddit.com was blocked here). The rules of r/Fitness, r/weightroom, r/bodybuilding, r/naturalbodybuilding, r/loseit, r/de and any German fitness subreddit must be checked by hand. The same goes for whether a German lifting subreddit exists, and what size it is.
- Team-Andro's forum rules on app promotion could not be found.
- No data was found on how Strong grew, and nothing beyond the meetups and Reddit on Liftosaur.
- German Discord servers for lifting were not researched.
- No launch-outcome data (signups per Product Hunt or Show HN launch) was found for any fitness tracker.

---

## 3. Referral loops: trainer-invites-client, shareable workouts and PR cards, streaks

### Takeaway
The best-documented loop in this genre is social. Hevy says it "doubled down on virality" because its low price meant low lifetime value, and its follow graph keeps bringing users back. Vendor benchmarks put fitness referral K-factors at 0.2–0.4, so sharing amplifies other channels but won't carry growth alone. No source measured a trainer-invites-client loop. For ForgeForm that loop has a structural edge: every trainer seat is a client install that comes with a reason to open the app daily.

### Cited Findings
- Hevy priced below competitors, so lifetime value was low and the team "doubled down on virality". Users follow new users, who follow each other, and that social network effect is called one of the biggest reasons people return. Hevy kept acquisition costs below competitors'. — [RevenueCat: Hevy podcast](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast) (read directly); same theme in [Sub Club episode: Cultivating organic growth with viral loops](https://chartable.com/podcasts/sub-club-1538057974/episodes/144872056-cultivating-organic-growth-with-viral-loops-guillem-ros-salvador-hevy)
- Hevy asks for feedback inside the app all the time and keeps in contact with users by email. — [Hevy](https://www.hevyapp.com/?p=714) (search summary)
- One vendor benchmark gives health & fitness a **K-factor of 0.2–0.4** and a referral share rate of 4–8%, noting that fitness sharing carries more social friction than other categories. — [GrowSurf: Fitness app referral programs (2026)](https://growsurf.com/examples/fitness-app-referral-programs/) (vendor; directional)
- General referral guides: a K-factor above 1.0 is exponential, and most successful programmes reach 0.5–0.8. A healthy share rate is 5–15% of active users. — [Adapty: Mobile app referral program](https://adapty.io/blog/mobile-app-referral-program/); [Linktrace](https://linktrace.in/blog/grow-installs-with-referrals) (vendor; directional)
- Challenge-based referrals ("invite a friend to a 30-day challenge") reportedly beat simple share-for-a-bonus by 2–3×, but the source cites no underlying data. — [Passion.io](https://passion.io/blog/referral-program-design-drive-30-of-downloads-from-users) (unsupported claim; treat as opinion)
- **Coach-led distribution (Trainerize)**: clients can use its client app only after a trainer, coach, gym or studio invites them, so every client install comes from a coach's own acquisition. The coach side is the funnel: 30 days free with unlimited clients, no card required. Trainerize claims 400K+ trainers and coaches and 45K+ businesses (self-reported). No invite-to-active-client conversion data is published. — [App Store: ABC Trainerize client app](https://apps.apple.com/app/id516851502); [Trainerize sign-up](https://www.trainerize.com/sign-up/); [ABC Fitness: personal trainers](https://abcfitness.com/personal-trainers-and-coaches/)
- Strava's growth is commonly put down to leaderboards and challenges that prompt users to share, but no K-factor or growth data for Strava was found. — [GrowSurf](https://growsurf.com/examples/fitness-app-referral-programs/) (secondary)

### Inferences
- **Trainer invites client** is ForgeForm's strongest built-in loop, because a trainer's invite is an instruction ("track here so I can see your sessions and meals"), not a recommendation. It should convert far better than a consumer share. No source measured this, so it is an inference, but it follows from the low 0.2–0.4 K-factor of voluntary fitness sharing. It also makes trainer acquisition (covered in another research note) partly a *consumer* acquisition channel.
- The invite link's landing should be a dedicated Play custom store listing (§1) and, for iPhone owners, the web app. Repo context, not external research: the invite page already sends non-Android visitors to the web app.
- Shareable **PR / workout summary cards** suit Instagram Stories and WhatsApp status in Germany, and each one carries the app's name. Expect them to amplify, not to drive growth on their own (K 0.2–0.4).
- A **paid referral programme** ("give a month of Pro, get a month of Pro") is cheap to test but low-yield at K 0.2–0.4. It matters less than the trainer loop and the social follow graph Hevy used.
- Streaks retain users; no source found treats them as an acquisition channel.

### Gaps
- No measured data on coach-to-client referral loops was found: no invite-to-active-client rates, and no client-app installs per coach, for Trainerize, TrueCoach, Everfit or others. Only Trainerize's invite-only model is documented.
- No first-party Hevy, Strong or Strava referral or K-factor data was found.
- No data found on how much sharing to WhatsApp or Instagram drives installs in Germany.

---

## 4. Paid channels at small budgets: Google App Campaigns, Meta, TikTok

### Takeaway
No clean 2025–2026 CPI figure for Android Health & Fitness in Germany was found. The available numbers are older, regional or not about apps. Android CPI is low overall ($0.76 in Q2 2026, all categories, all countries), but what counts is the cost per *paying* user. Hevy, a category winner, spent only about $15k on paid ads in four years and more than 2M downloads. For a near-zero budget, paid acquisition is a later-stage experiment for measuring conversion, not a growth engine.

### Cited Findings
- **AppsFlyer**: the only Android Fitness benchmark page found is from **2023**. It shows Western Europe data (Germany's sample was below the threshold), with an average CPI of about **$1.35**. — [AppsFlyer benchmarks: Android Fitness, Germany (2023)](https://www.appsflyer.com/benchmarks/health-and-fitness/fitness/fitness---overall/android/germany/2023-05-01/overall) (older data)
- **Singular**: Android CPI was **$0.76 in Q2 2026**, up 15.1%, not split by country or category. — [Singular quarterly report 2026 Q2](https://www.singular.net/quarterly-report-2026-q2/)
- **Business of Apps**: health & fitness **cost per paying user** in North America is $5.50 on Android versus $20.00 on iOS. That is not CPI and not Europe. The same source says Western European CPIs fall between North America's and Latin America's. — [Business of Apps: user acquisition costs](https://www.businessofapps.com/marketplace/user-acquisition/research/user-acquisition-costs/)
- **Meta (Facebook) ads**: Superads gives a Germany cost-per-app-install figure of 17.71 (currency not stated) for "fitness & training centers", Nov 2024–Apr 2025, about 80% above its global baseline of 9.82. Its Germany figure for all industries is about €8.45 for Nov 2025–Sep 2026. **That date range runs into the future relative to the data's apparent collection, so treat it with caution.** These are a vendor's aggregates, not app-category CPIs. — [Superads: Facebook CPI, fitness training centers, Germany](https://www.superads.ai/facebook-ads-costs/cost-per-app-install/fitness-training-centers/germany); [Superads: Facebook CPI Germany](https://www.superads.ai/facebook-ads-costs/cost-per-app-install/germany)
- Hevy: total paid ad spend of about **$15k** on the way to more than 2M downloads. — [RevenueCat: Hevy podcast](https://www.revenuecat.com/blog/growth/guillem-ros-hevy-podcast)
- RevenueCat 2026: Health & Fitness median **revenue per install** is $0.48 at D14 and $0.66 at D60 (2025 data). — [RevenueCat State of Subscription Apps 2026](https://www.revenuecat.com/state-of-subscription-apps-2026/) (read directly)
- Apple Search Ads doesn't apply (no iOS app). No source was found on TikTok Spark Ads costs for fitness apps in Germany.

### Inferences
- With a median D60 revenue per install of about $0.66 (H&F, global, RevenueCat), even a $1–1.35 Android CPI loses money for an unproven app. That ratio is illustrative: global RPI set against older Western Europe CPI, not a matched dataset. Paid spend would be justified only to *measure* listing conversion and the Pro funnel, in small, capped tests (Google App Campaigns can run off the store listing, with no creative production needed). It would not be justified as a growth channel.
- Meta and TikTok would need creative, which the video exclusion in this brief largely rules out. Meta static/carousel ads remain possible but bring GDPR and consent questions for the web build (the repo's legal doc forbids third-party contact before consent; the ad *landing* would need care).
- Ranked by cost against what they return: Play ASO > trainer-invite loop > community participation > PR-card sharing > Show HN / Product Hunt > paid tests.

### Gaps
- No 2025–2026 Android Health & Fitness CPI for Germany or the EU from AppsFlyer, Adjust, Liftoff or Singular. Liftoff's 2025 H&F report could not be found. A current AppsFlyer benchmark page (if one is public) or Liftoff's H&F report is the place to check.
- No data on Google App Campaign minimum workable budgets or cost per install for fitness in DE.
- No TikTok Spark Ads benchmark for fitness apps in Germany.

---

## 5. Retention and monetisation benchmarks for Health & Fitness that should shape what to promote

### Takeaway
Health & Fitness is the best-converting subscription category. RevenueCat's 2026 report (2025 data) gives a median 2.9% download-to-paid by D35, the highest of any category, and a 37.7% median trial-to-paid. Annual plans dominate, and the yearly renewal rate (86.4%) is the category high. 82% of trials start on day 0, so the first session decides conversion. Hard paywalls convert about five times better than freemium overall (10.7% vs 2.1% D35), which matters for a free-plus-Pro app: what Pro offers has to be visible from the first session.

### Cited Findings
From the **RevenueCat State of Subscription Apps 2026** (115,000+ apps, $16B+ revenue, 2025 data), read directly — [RevenueCat SOSA 2026](https://www.revenuecat.com/state-of-subscription-apps-2026/):
- 82.1% of H&F trial starts happen on **day 0**.
- Download-to-trial (D30): **6.9%** median; top performers above 23%.
- Trial-to-paid: **37.7%** median; top quartile above 51.4%.
- Download-to-paid (D35): **2.9%** median, the highest of any category; top quartile above 6.2%. On iOS, D35 download-to-paid is 3.5%, also the highest of any category.
- Revenue per install: **$0.48 at D14** (highest of any category) and **$0.66 at D60**.
- Realised lifetime value per payer: $24.23 after 1 month (top quartile above $39); **$35.64 after 1 year**.
- Median prices: monthly **$9.99**, weekly $4.99, yearly about **$39.94**.
- Annual plans account for about 59% of H&F revenue in one section, but the page also says 68% in another place. **The source contradicts itself**, so check the PDF.
- 59% of H&F apps mix trial and no-trial offers (the highest of any category). No-trial is 18.3% (the lowest). 54% of trials run 5–9 days.
- H&F **yearly active renewal rate: 86.4%**, the category high.
- Median intro discount −47%. Promotional-offer usage 14.0%, the highest of any category. 60% of H&F paywalls show two plans (the category high). 70% are scrolling paywalls.
- Across all categories: **hard paywall 10.7% vs freemium 2.1%** download-to-paid at D35. Year-one retention is similar, freemium 28% vs hard paywall 27%.

From the **2025 edition** (2024 data), via secondary coverage:
- H&F median trial-to-paid **39.9%**, top 10% **68.3%**. Trials of 17–32 days had the highest median conversion (45.7%) versus 26.8% for trials of four days or less (all categories). H&F had the highest median 60-day revenue per install at $0.63. Refund rates were unusually high for the category. — [Athletech News on RevenueCat SOSA 2025](https://athletechnews.com/fitness-apps-monetizable-winner-take-all-or-most/); [RevenueCat SOSA 2025](https://www.revenuecat.com/state-of-subscription-apps-2025)
- Cheap annual plans keep up to 36.0% of subscribers after a year, versus 6.7% for high-priced monthly plans (all categories). — [RevenueCat SOSA 2025](https://revenuecat.com/state-of-subscription-apps-2025) (preview page)
- "Most H&F apps don't hit it big": the category tends to be winner-take-most. — [Athletech News](https://athletechnews.com/fitness-apps-monetizable-winner-take-all-or-most/)

### Inferences
- Since 82% of trials start on day 0 and freemium converts about a fifth as well as a hard paywall, ForgeForm's free plan should **show Pro in context during the first session**: a soft paywall moment after onboarding, with a trial on an **annual** plan as the default. The 2025 trial-length data favours longer trials, while H&F practice clusters at 5–9 days; this is worth an experiment, not a guess.
- What to *promote*: the H&F annual price cluster (~$39.94) and the 86.4% yearly renewal rate point to leading with the annual plan. In German copy, the paywall rules in `docs/legal-compliance-eu-de.md` and `docs/web-pro-billing.md` apply: every price shows its period, no "free" claims without the conditions (repo context, not external research).
- In acquisition messaging, promote the **habit features** that drive retention (workout logging + nutrition together, trainer connection, progress). The 2025 report ties high H&F conversion to habitual use cases.
- The founder's realistic goal for the first 1,000 installs, at median rates: about 29 payers by D35, and about $660 of revenue by D60 at the median RPI. This is illustrative arithmetic on global medians; it is not a forecast.

### Gaps
- No **Europe or Germany split** of these H&F benchmarks was found (the RevenueCat page as read had none).
- No H&F-specific D30 *user* retention figure (as opposed to subscription renewal) was found. Adjust and AppsFlyer retention benchmarks could not be reached.
- Web-billing vs store conversion for H&F was not found, though it matters for ForgeForm's iPhone-via-browser users.
- No H&F refund-rate figure (the 2025 report says "unusually high" without a number in the coverage seen).
